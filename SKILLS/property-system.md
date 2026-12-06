# Android property system (what stardust parses)

Read this before touching `astremap.zig`, `pulsar.zig`, `astsoc.zig`, or debugging any "property not found" problem.

Contents: 1 Concept, 2 `property_info`, 3 `prop_area`, 4 Full read algorithm, 5 Test vectors, 6 Triage, 7 Limits.

Labels: **[confirmed]** = verified on the user's device. **[from memory]** = recalled from AOSP, not checked.

---

## 1. Concept

Android properties (`ro.soc.model`, `ro.build.version.release`, ...) live in shared memory. Files in `/dev/__properties__/` are mapped read-only into every process, which is how `getprop` works. The files are world-readable (mode `0444`) [confirmed], so an unprivileged Termux process can parse them directly with no libc and no `getprop`.

There are two kinds of file:

1. `property_info`: an index. Given a property name, it tells you which context file holds it.
2. One file per SELinux context (named like `u:object_r:soc_prop:s0`): the actual values, in a `prop_area` structure.

All integers are little-endian `u32` unless stated. Read them with `std.mem.readInt(u32, slice[0..4], .little)` on a byte slice, never with pointer casts (alignment). Bounds-check every offset before reading.

---

## 2. `property_info` (on the user's device: 201,684 bytes) [confirmed]

### Header, six `u32` at offset 0

| Offset | Field | Value on device |
|---|---|---|
| 0x00 | current version | 1 |
| 0x04 | minimum supported version | 1 |
| 0x08 | size, equals the file size | 201684 (0x313d4) |
| 0x0c | contexts array offset | 0x18 |
| 0x10 | types array offset | 0x6028 |
| 0x14 | trie root node offset | 0x6354 |

Reject the file (return `null`) if `minVersion > 1` or `size != file length`. The format is undocumented and has changed before, so unknown versions must fail cleanly, not misparse.

### Contexts array

At `contextsOff`: a `u32` count (590 = 0x24e on the device), then `count` `u32` offsets to NUL-terminated strings (for example `u:object_r:soc_prop:s0`). The string is also the file name inside `/dev/__properties__/`.

### Trie node: seven `u32`

| Index | Field |
|---|---|
| 0 | offset of this node's own `PropertyEntry` |
| 1 | number of child nodes |
| 2 | offset of the children array (each element: `u32` offset of a child node) |
| 3 | number of prefix entries |
| 4 | offset of the prefix array (each element: offset of a `PropertyEntry`) |
| 5 | number of exact-match entries |
| 6 | offset of the exact-match array (each element: offset of a `PropertyEntry`) |

### `PropertyEntry`: four `u32`

name offset, name length, context index, type index. The value `0xFFFFFFFF` means "none".

### Lookup algorithm

1. Start at the root node. Set `result = none` for both context and type.
2. At each node, read its own entry. If its context or type is not `none`, overwrite `result` with it.
3. Check the node's prefix entries. If the remaining name starts with a prefix entry's name, apply that entry (overwrite) and stop checking further prefixes. This assumes the prefix array is ordered longest first [from memory].
4. Split the remaining name at the first `.`. Find the child node whose entry name equals the segment (linear scan is fine). If none, stop descending. Otherwise move to that child with the rest of the name.
5. When no `.` is left, check the final node's exact-match entries for the remaining name and apply a match.
6. The result's context index points into the contexts array.

Later (more specific) matches override earlier ones.

---

## 3. `prop_area` context files (262,144 bytes each) [confirmed]

### Header (first 128 bytes)

| Offset | Field | Value on device |
|---|---|---|
| 0x00 | bytes used | 0x1c4 (452) for `soc_prop` |
| 0x04 | serial | 0 |
| 0x08 | magic, bytes spell `PROP` | `0x504f5250` as a LE `u32` |
| 0x0c | version | `0xfc6ed0ab` |
| 0x10..0x7f | reserved | zeros |

Data starts at offset **128**. Every offset inside the area is **relative to 128**.

### `prop_bt` node (binary-tree node for one name segment)

Five `u32`: `namelen`, `prop`, `left`, `right`, `children`. Then the name bytes (NUL-terminated, padded to 4 bytes).

- `prop`: offset of this segment's `prop_info`, or 0 if there is none.
- `left` / `right`: siblings in the same tree.
- `children`: head of the tree of next-segment nodes, or 0.

### Sibling ordering

Siblings are ordered by name length first, then bytewise. To find a segment, compare lengths; if equal, compare bytes (`std.mem.order`); go `left` if smaller, `right` if larger, stop on equal. Use a step limit (4096) so corrupt data cannot loop forever.

### `prop_info`

`serial` (`u32`), then a 92-byte value field, then the name. The value is NUL-terminated inside the 92 bytes.

[from memory] The top byte of `serial` holds the value length, and bit 16 (`1 << 16`) marks a **long property** whose value is stored out of line. stardust does not support long properties: if bit 16 is set, return "not found". Values over 91 characters need this.

---

## 4. Full read algorithm (`astsoc.readProp`)

1. Open and `stat` `/dev/__properties__/property_info`, `mmap` it read-only shared.
2. `parseHeader`, `lookup` the name, `contextName` for the context string.
3. Build the path `/dev/__properties__/` + context. Reject names that do not fit the path buffer.
4. Open, `stat`, `mmap` that file. `openArea` checks magic and version and that `bytesUsed` fits.
5. `getProp` walks the tree: split name on `.`; for each segment find the node in the current `children` tree; at the last node read `prop_info`.
6. Copy the value into the caller's 92-byte buffer **before** unmapping. Return the slice of that buffer.

`defer` the `munmap` and `close` calls. Return an error value for each distinct failure so the caller can print `@errorName(err)`.

---

## 5. Test vectors [confirmed from the user's hexdumps]

`property_info` first 24 bytes:

```
01 00 00 00  01 00 00 00  d4 13 03 00  18 00 00 00  28 60 00 00  54 63 00 00
```
gives version 1, minVersion 1, size 201684, contextsOff 0x18, typesOff 0x6028, rootOff 0x6354.

Root node at 0x6354:

```
70 63 00 00  7a 00 00 00  64 64 00 00  01 00 00 00  88 63 00 00  05 00 00 00  a0 63 00 00
```
gives entryOff 0x6370, 122 children at 0x6464, 1 prefix at 0x6388, 5 exact matches at 0x63a0.

Entry at 0x6370: `80 63 00 00  04 00 00 00  6a 00 00 00  19 00 00 00` gives name offset 0x6380 (the string `root`), length 4, context 106, type 25.

`soc_prop` context file first 16 bytes: `c4 01 00 00  00 00 00 00  50 52 4f 50  ab d0 6e fc` gives bytesUsed 452, serial 0, magic `PROP`, version `0xfc6ed0ab`.

End-to-end: `ro.soc.model` resolves to context index 324 (`u:object_r:soc_prop:s0`), type index 25, value `SM8850P`.

---

## 6. Triage when a property read fails

Do the steps in order and stop at the first one that explains it.

1. **Is the name right?** It must be the complete name, with `ro.` or `persist.` prefix, exactly as `getprop` prints it. Ask the user: `getprop NAME`. If `getprop` prints nothing, the property does not exist on this device.
2. **Trace it.** Ask for `strace ./zig-out/bin/astrelis 2>&1 | head -80` (strace works in Termux). A healthy read looks like this:
   - `openat(... "/dev/__properties__/property_info" ...)` then `statx` showing `stx_size=201684`, then `mmap(... 201684, PROT_READ, MAP_SHARED ...)`
   - `openat(... "/dev/__properties__/u:object_r:CONTEXT:s0" ...)`, `statx` with `stx_size=262144`, `mmap(... 262144 ...)`
   - then `munmap` and `close` calls, with **no syscalls in between**, because reading mapped memory is invisible to strace.
3. **Where did it stop?**
   - Fails before the first `mmap`: file access problem (path, permissions).
   - Fails after the `property_info` mmap but the context file is never opened: the lookup (`astremap`) returned no context.
   - The context file is opened and mapped, then the error appears: the bug is in the pure-memory walk (`pulsar.zig`, `astsoc.zig`) or in the name passed in.
4. **Which context file was opened?** Compare with where the property should live. A catch-all such as `default_prop` for a name that should be elsewhere usually means a wrong or truncated name.
5. **Compare with the golden files.** Replace `astremap.zig` and `pulsar.zig` with `references/golden/` versions. Those exact files printed `SM8850P` on the device.
6. **Check for a long property.** Values over 91 characters are not supported and read as "not found".
7. **Last resort:** ask for `xxd -l 96` of the context file and `xxd -s 128 -l 64` of the same file, and decode the root node against section 3.

If the golden files work and the project's files do not, the project's files were changed. Give the user the golden files.

---

## 7. Known limits

- Long properties are not supported.
- No handling for a value being updated during a read (bit 0 of `serial`). Irrelevant for `ro.*` properties.
- The prefix-ordering assumption in the lookup and the exact precedence rules are verified on one property only (`ro.soc.model`). If another property resolves to a surprising context, suspect this first.
- Only the property names listed in `device-facts.md` have been seen on a real device.
