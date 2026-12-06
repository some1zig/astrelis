# Detector contracts

Read the section for the detector you are touching. Each section gives the contract (inputs, outputs), the algorithm, edge cases, and test vectors you can put into `test` blocks.

Contents: 0 Principles, 1 SoC, 2 Memory, 3 Cores, 4 ROM, 5 Host, 6 Wrapper (`lib/stardust/main.zig`), 7 Adding a detector.

Everything here is **[unverified]** by a compiler unless marked; test vectors are computed by hand and the device values are **[confirmed]**.

---

## 0. Principles

1. **Read the real value, then map it.** Never detect by searching for one known string. An early draft searched for the literal `SM8850` and could only ever answer "Snapdragon 8 Elite Gen 5".
2. **Detectors return data or `null`/error.** They never print and never allocate.
3. **No topology assumptions.** The tablet's CPU has no little cores; group by what the hardware reports.
4. **Fail per detector.** One failing detector must not stop the others.
5. **Units:** memory in bytes, frequencies in kHz, as plain integers. Formatting belongs to the frontend.
6. **Bounds-check and saturate** everything that comes from a file.

---

## 1. SoC (`astsoc.zig` + `astrodex.zig` + `astrodb.txt`)

### Reading the id (`astsoc.readProp`)

```zig
pub const Error = error{
    CannotOpenPropertyInfo, CannotMapPropertyInfo, UnknownPropertyInfoFormat,
    PropertyNotInTrie, ContextOutOfRange, ContextNameTooLong,
    CannotOpenContextFile, CannotMapContextFile, NotAPropArea, PropertyNotFound,
};
pub fn readProp(io: std.Io, prop: []const u8, out: *[92]u8) Error![]const u8
```

The returned slice points into `out`, so it stays valid after the files are unmapped. The full body is in `references/golden/astsoc.zig`.

Where the SoC id comes from, in order:
1. `ro.soc.model` (Android 12 and later). On the device: `SM8850P`.
2. [confirmed present on Oplus devices] `ro.product.oplus.cpuinfo` = `SM8850`.
3. [from memory, Fastfetch] older devices: `ro.mediatek.platform`, or the `Hardware :` line of `/proc/cpuinfo`.

### Database file `astrodb.txt`

- One entry per line: `ID, Name`. Split on the **first comma**; trim spaces. `#` starts a comment line; blank lines are ignored.
- A line that is not blank, not a comment, and has no comma or has an empty side is a **compile error** (`@compileError`).
- Use the **base id** only: `SM8850`, `MT6989`, `S5E9945`. Variants (`SM8850P`, `SM8250-AB`) are handled by `baseId`. Add a suffixed line only when a variant needs its own name, because the exact match is tried first.
- Duplicate ids must not exist.
- Prefixes: `SM` = Qualcomm Snapdragon, `MT` = MediaTek, `S5E` = Samsung Exynos.
- Names carry no vendor word for Snapdragon/Dimensity/Exynos entries that already include it ("Snapdragon 8 Elite Gen 5", "Dimensity 9300", "Exynos 2400").

### `astrodex.zig` contract

```zig
pub fn baseId(id: []const u8) []const u8              // slice of id, no allocation
pub fn lookup(id: []const u8) ?[]const u8             // exact, then baseId; case-insensitive
pub fn marketingName(id: []const u8) []const u8       // lookup(id) orelse id
```

`baseId`: stop at the first `-`; then strip a trailing run of letters **only if** it follows a digit.
`lookup`: copy into a 32-byte stack buffer uppercased with `std.ascii.upperString`; return `null` if empty or longer than 32. Samsung reports lowercase ids such as `s5e9945`, so the uppercase step is required.

### Test vectors

```
baseId("SM8850P")   == "SM8850"
baseId("SM8250-AB") == "SM8250"
baseId("MT6877V")   == "MT6877"
baseId("S5E9945")   == "S5E9945"
lookup("SM8850P")   == "Snapdragon 8 Elite Gen 5"
lookup("s5e9945")   == "Exynos 2400"
lookup("XX0000")    == null
marketingName("XX0000") == "XX0000"
```

### Data sources and known conflicts

- The seed data came from Fastfetch's Android tables (`cpu_linux.c`), which cite Wikipedia's Qualcomm, MediaTek, and Exynos lists. They switch on the number after the prefix and print `Qualcomm Snapdragon X [SM####]`, keeping the raw code in brackets; copying that display idea is fine.
- Fastfetch's license was believed to be MIT but never checked. Check `LICENSE` and credit it in the README before importing many entries.
- Conflicts and ambiguities already seen:
  - `MT6895` is **Dimensity 8000** in Fastfetch and `MT8795` is 8100. An earlier guess of "8100" was wrong. MediaTek's code mapping is messy, so some chips have two codes (`MT6989`/`MT8796` = 9300, `MT6983`/`MT8798` = 9000, `MT6897`/`MT8792` = 8300).
  - Rebrands share a code: `SM6375` was Snapdragon 695 and is 6s Gen 3 on newer devices; `SM6115` and `SM6225` behave the same. The database holds one name per code.
  - Fastfetch has no `SM8350`/`SM8250`/`SM8150` and no `MT6878`/`MT6835`; those entries came from memory or from the user's own map.
- Do not copy a vendor's proprietary name table out of firmware. Use public lists and the user's real devices.
- Vendor name cleanup (from Fastfetch): `QTI` becomes `Qualcomm`; `Mediatek` becomes `MediaTek`; other vendors get a leading capital.
- If the id is unknown, show the raw id and suggest the user report `ro.soc.model`, `ro.soc.manufacturer`, `ro.product.model`.

---

## 2. Memory (`astmem.zig`)

### Contract

```zig
pub const Memory = struct {
    total: u64 = 0, free: u64 = 0, available: u64 = 0, buffers: u64 = 0, cached: u64 = 0,
    reclaimable: u64 = 0, swapTotal: u64 = 0, swapFree: u64 = 0, hasAvailable: bool = false,
    pub fn availableBytes(self: Memory) u64
    pub fn used(self: Memory) u64
    pub fn swapUsed(self: Memory) u64
    pub fn percentUsed(self: Memory) u64
};
pub fn parseMeminfo(text: []const u8) Memory
pub fn detect(io: std.Io) ?Memory                      // null if unreadable or total == 0
pub fn formatSize(out: *[32]u8, bytes: u64) []const u8 // "7.45 GiB" / "512.00 MiB"
```

### Algorithm

- Read `/proc/meminfo` with `astfs.readFile` into an 8192-byte stack buffer. **Never `stat` + `mmap` it**: procfs files report size 0 (the mmap attempt itself was never run on the device).
- Each line is `Key:   value kB`. "kB" means KiB, so bytes = value * 1024 (saturating). Keys used: `MemTotal`, `MemFree`, `MemAvailable`, `Buffers`, `Cached`, `SReclaimable`, `SwapTotal`, `SwapFree`.
- `availableBytes` = `MemAvailable` if the key was present; otherwise `min(total, free + buffers + cached + reclaimable)`.
- `used` = `total -| availableBytes()`. Same rule as modern `free`.
- `percentUsed` = `(used * 100 + total / 2) / total`, 0 when total is 0.
- `formatSize`: GiB with two decimals when `bytes >= 1 << 30`, else MiB; rounding half up with integer math: `scaled = (bytes * 100 + div / 2) / div`.
- MemTotal is what the kernel can use, not installed RAM (a 12 GB tablet shows about 11 GiB). Say so if asked; do not "round up" silently.
- Swap on Android is usually zram or storage-backed RAM expansion. Show swap only when `swapTotal > 0`.

### Test vectors

Sample text:

```
MemTotal:       11823884 kB
MemFree:         1234567 kB
MemAvailable:    5000000 kB
Buffers:            1000 kB
Cached:          2000000 kB
SwapTotal:       4194300 kB
SwapFree:        4000000 kB
SReclaimable:     100000 kB
```

Expected: `total == 11823884 * 1024`, `used() == (11823884 - 5000000) * 1024`, `swapUsed() == (4194300 - 4000000) * 1024`.

`formatSize`: `1 << 30` gives `"1.00 GiB"`, `8_000_000_000` gives `"7.45 GiB"`, `512 << 20` gives `"512.00 MiB"`, `0` gives `"0.00 MiB"`.

To check on the device (fish): `grep -E 'MemTotal|MemAvailable|SwapTotal|SwapFree' /proc/meminfo`.

### Oplus extras (not implemented)

`ro.oplus.memory.size` = 12 (installed GB) and `persist.sys.oplus.nandswap.swapsize` = 12 (RAM expansion GB). They match Settings showing "12.0 GB + 12.0 GB". Unchecked ideas: `/proc/swaps`, `/sys/block/zram0/mm_stat`, `/proc/pressure/memory`, the device-tree `memory` node (big-endian values, cell sizes from `#address-cells` / `#size-cells`).

---

## 3. Cores (`astcores.zig`, formerly `astcpu`)

### Contract

```zig
pub const Group = struct { count: u16 = 0, maxKhz: u32 = 0 };
pub const Cpu = struct {
    groups: [16]Group, nGroups: usize,
    pub fn slice(self: *const Cpu) []const Group      // highest frequency first
    pub fn totalCores(self: *const Cpu) u32
};
pub fn detect(io: std.Io) ?Cpu                        // null if no policy was readable
pub fn formatGhz(out: *[16]u8, khz: u32) []const u8   // 4608000 -> "4.61 GHz"
```

### Algorithm

1. Upper bound: read `/sys/devices/system/cpu/possible` (like `0-7`), take its last number + 1, cap at 256. If unreadable, use 256.
2. For `n` in `0..limit`: skip `n` if already marked seen. Read `/sys/devices/system/cpu/cpufreq/policy{n}/affected_cpus` (space-separated on the device: `0 1 2 3 4 5`). If it cannot be read, continue.
3. Count the CPU numbers in the list and mark each as seen.
4. Frequency: `policy{n}/cpuinfo_max_freq`; if missing or 0, `scaling_max_freq`; if neither, skip the policy.
5. `Cpu.add(count, khz)`: merge into an existing group with the same `khz`, else insert in descending order of `khz`.
6. Return `null` if no group was found.

### Device values [confirmed inputs]

policy0: cpus `0 1 2 3 4 5`, 3628800 kHz. policy6: cpus `6 7`, 4608000 kHz. Expected result: groups `[{2, 4608000}, {6, 3628800}]`, total 8, printed as `2 @ 4.61 GHz + 6 @ 3.63 GHz`.

### Test vectors

```
add(6, 3628800); add(2, 4608000)   -> nGroups 2, groups[0] == {2, 4608000}, totalCores 8
then add(2, 3628800)               -> still 2 groups, groups[1].count == 8
markCpus("0 1 2 3 4 5\n")          -> 6, seen[5] true, seen[6] false
lastNumber("0-7\n") == 7;  lastNumber("0,2-5") == 5;  parseUint("\n") == null
formatGhz(4608000) == "4.61 GHz";  formatGhz(3628800) == "3.63 GHz";  formatGhz(1800000) == "1.80 GHz"
```

### Not done

Core names (Oryon Prime / Performance) need `CPU implementer` and `CPU part` from `/proc/cpuinfo` plus a part-id table (Fastfetch's `cpu_arm.h` has known tables). The user has not pasted that output; ask for `grep -E "CPU (implementer|part)" /proc/cpuinfo | sort | uniq -c` before writing it. Do not label clusters "big" or "LITTLE".

---

## 4. ROM (`astos.zig`, exposed as `fetchRom`)

"ROM" means the vendor OS (ColorOS 17), **not** the Android version (17).

### Contract

```zig
pub const Os = struct { name: []const u8, version: []const u8 };
pub fn trimZeros(version: []const u8) []const u8
pub fn detect(io: std.Io, buf: *[92]u8) ?Os      // version points into buf
```

### Algorithm

- A rule table: `{ name, versionProp }`. Verified rule only: `.{ "ColorOS", "ro.build.version.oplusrom.display" }` (value `17.0` on the device).
- For each rule in order: read `versionProp` into `buf`; `trimZeros`; if non-empty return `{ name, version }`.
- Fallback: `{ "Android", ro.build.version.release }`.
- `trimZeros`: while the string is longer than 2 chars and ends with `.0`, drop that suffix.

### Test vectors

```
trimZeros("17.0") == "17"      trimZeros("17.0.0") == "17"     trimZeros("15.0.2") == "15.0.2"
trimZeros("16.1") == "16.1"    trimZeros("1.0") == "1"         trimZeros("17") == "17"
```

### Caveats

- No property on the device contains the words "ColorOS" or "OxygenOS". The name is a policy choice. OnePlus global builds have historically been branded OxygenOS [from memory], and the device is a OnePlus export build, so compare a dump from another OnePlus device before adding a brand rule.
- Candidate properties for other ROMs [from memory, unchecked]: Xiaomi `ro.miui.ui.version.name`, `ro.mi.os.version.name`; Samsung `ro.build.version.oneui` (an encoded number like 70000); Huawei `ro.build.version.emui`; Vivo `ro.vivo.os.version`. **Do not add any rule without a real `getprop` dump from that device.** A rule with a wrong meaning prints a wrong name.

---

## 5. Host (`asthost.zig`)

### Contract

```zig
pub fn detect(io: std.Io, out: *[192]u8) ?[]const u8    // slice of out
pub fn model(io: std.Io, out: *[92]u8) ?[]const u8      // ro.product.model
```

### Algorithm

Try these properties in order and return the first non-empty value:
1. `ro.product.marketname` (absent on the user's device).
2. `ro.vendor.oplus.market.name` (`OnePlus Pad 4` on the device).
3. Fallback `"<ro.product.brand> <ro.product.model>"` (for example `OnePlus OPD2514`); if the brand is empty, just the model.

Model code: `ro.product.model` = `OPD2514`.

---

## 6. Wrapper (`lib/stardust/main.zig`)

The user's chosen design: thin functions returning raw values.

```zig
pub fn init(io: std.Io) void                      // call once at startup
pub fn fetchSocName() ?[]const u8                 // astrodex.marketingName(raw ro.soc.model); static buf[92]
pub fn fetchCores() ?u32
pub fn fetchClusters() ?astcores.Cpu
pub fn fetchMemory() ?astmem.Memory
pub fn fetchTotalMem() ?u64
pub fn fetchAvailableMem() ?u64
pub fn fetchUsedMem() ?u64
pub fn fetchRom() ?astos.Os                       // static buf[92]; the user renames fetchOs to fetchRom
pub fn fetchHostName() ?[]const u8                // static buf[192]
pub fn fetchHostModel() ?[]const u8               // static buf[92]
```

- Every function begins `const io = ioHandle orelse return null;`.
- Functions that return strings keep a `const S = struct { var buf: [N]u8 = undefined; };` and return slices into it. Document: valid until the same function is called again, not thread-safe.
- Two memory getters mean two reads of `/proc/meminfo`; `fetchMemory()` returns everything in one read.
- Failures become `null`. For error details, call the lower-level modules directly (for example `astsoc.readProp` returns an error value whose name can be printed).

Frontend lines (`src/main.zig`):

```zig
if (stardust.fetchSocName()) |soc| astout.writeStrFmt(&out, "SoC: {s}\n", .{soc});
if (stardust.fetchRom()) |rom| astout.writeStrFmt(&out, "OS: {s} {s}\n", .{ rom.name, rom.version });
```

Expected device output: `SoC: Snapdragon 8 Elite Gen 5`, `OS: ColorOS 17`, `Host: OnePlus Pad 4`, `CPU: 8 cores (2 @ 4.61 GHz + 6 @ 3.63 GHz)`.

---

## 7. Adding a detector (checklist)

1. New file `lib/stardust/astX.zig` with `//!` doc comment and `pub fn detect(io: std.Io) ?T`.
2. Read via `astfs.readFile` (procfs/sysfs, text) or `astsoc.readProp` (properties). Parse with bounds checks and saturating math.
3. Put pure parsing in its own function so tests can feed fixed strings.
4. Write 2-4 `test` blocks using vectors you can compute by hand.
5. Wire it: `pub const astX`, test-block import, `fetchX()` wrapper, frontend print line.
6. Tell the user to run `zig build test` and `zig build run`, and what to paste back.
