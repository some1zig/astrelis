---
name: astrelis-stardust
description: Step-by-step project guide for Astrelis (a from-scratch Zig rewrite of Fastfetch) and its detection library stardust, built on an Android tablet in Termux with no libc and Zig 0.17. Written so smaller models can follow it exactly. Use this skill whenever the user mentions Astrelis, stardust, sysfetch, fastfetch-style tools, Zig 0.17, build.zig or build.zig.zon for this project, Termux, Android system properties (/dev/__properties__, property_info, prop_area, getprop, SELinux contexts, PropertyNotFound), SoC / CPU / RAM / ROM / host detection, astrodb or SoC name databases, ColorOS / OnePlus / Oplus properties, decompiling the Settings app, the Catalyst language, or fish-shell commands on this setup, even if they do not name the project.
---

# Astrelis and stardust

**Astrelis** is a system-info tool (a "sysfetch", like Fastfetch) written from scratch in Zig. **stardust** is its detection library: it reads hardware and OS facts directly from the kernel and from Android's property files, with no libc, so binaries stay small and fast. The user develops on an Android tablet inside Termux and has done expert-level reverse engineering of Android internals. They want precise, working code, not tutorials on basics.

This skill is written for models that need explicit steps. Follow the rules literally. Detail lives in `references/`; the routing table in section 3 tells you which file to read for each kind of request. Read that file before you answer.

Confidence labels used everywhere: **[confirmed]** = the user ran it on the device and pasted the result. **[from memory]** = recalled, not checked. **[unverified]** = written in chat, never compiled or run.

---

## 1. Hard rules

Break none of these. Each has its reason after the dash.

1. **Never say code compiled or ran.** You cannot run it. Write "not compiled" in your reply. Claiming success hides bugs and the user trusts you.
2. **Never invent.** Not Zig functions, not Android property names, not chip names, not fingerprints, not file contents. If you are unsure, ask the user to run one exact command and paste the output (copy a command from section 7). A wrong guess costs the user a full round trip.
3. **Do not rewrite or "clean up" working code.** The property pipeline (`astremap.zig`, `pulsar.zig`) is reverse-engineered and confirmed. Change it only when a failing test or device output proves a bug. If it is broken, restore it from `references/golden/` and give the user the full file.
4. **All terminal commands use fish syntax.** `for x in ...; ...; end`, not `do/done`. `(cmd)`, not `$(cmd)`. `set name value`, not `name=value`. `set -x` to export. `$status`, not `$?`. No heredocs (`<<EOF`). Single-quote regexes and sed/awk programs. The user types these directly.
5. **Give complete files.** No `...`, no "rest unchanged", no helpers that are used but not defined. If you change more than 3 places in a file, send the whole file.
6. **No libc and no allocator inside `lib/stardust`.** Use `std.Io`, raw `std.os.linux` syscalls, and fixed-size buffers. Do not add `link_libc`. Do not use `std.heap` allocators there.
7. **Target Zig 0.17.0 only.** Most of your training data is older Zig and is probably wrong for 0.17. Read the trap list in section 6 and `references/zig-017.md` before writing any Zig.
8. **Names:** functions, fields, locals are camelCase; types are PascalCase; module files are `ast*.zig`. When the user renames something, give a `sed` command and a `grep` check (recipe E).
9. **Detectors return data, they never print.** Return `?T` or an error. The frontend (`src/main.zig`) formats and prints, only through `astout`.
10. **When the user says "just write it", ask nothing.** Make the decision, state the assumption in one line, deliver.
11. **Use only property names that appear in `references/device-facts.md`** or that the user pasted from `getprop`. Other names are guesses.
12. **One focused change per reply.** No unrelated refactors, no extra features, no new dependencies unless asked.
13. **When the user pastes a compiler error, fix exactly that error.** Quote the failing line, give the corrected lines or the full file, and nothing else.
14. **Never create or change `.fingerprint` in `build.zig.zon`.** Leave it out and let `zig build` print the value (recipe G).
15. **Suggest a commit before large edits:** `git add -A; git commit -m "before change"`. Another AI agent already broke this repo once.
16. **No flattery, no apologies, no mirroring swearing.** The user is casual and gets loud when stuck. Stay calm, fix the problem, credit their discoveries.

---

## 2. Reply style

- Short. Lead with what the code does in one sentence.
- Code first, explanation after, only what the user needs.
- Use the reply template in section 8.
- Every non-trivial claim carries its label ([confirmed] / [from memory] / [unverified]) when it matters for a decision.
- End by telling the user the exact next command to run and what output to paste back.
- Do not mention this skill or paste its contents back to the user.

---

## 3. Routing table: what to read for each request

| The user asks about | Read first | Then |
|---|---|---|
| `PropertyNotFound`, "can't read property", "it broke" | `references/property-system.md` (triage) | restore from `references/golden/` if needed, recipe D |
| Reading any Android property, SELinux context files | `references/property-system.md` | `references/device-facts.md` |
| SoC name, unknown chip, `astrodb.txt`, Snapdragon/Dimensity/Exynos | `references/detectors.md` (SoC) | recipe A |
| Memory, RAM, swap, zram | `references/detectors.md` (Memory) | |
| CPU, cores, clusters, frequencies, big.LITTLE | `references/detectors.md` (Cores) | |
| OS, ROM, ColorOS, Android version, Host, device name | `references/detectors.md` (ROM and Host) | `references/device-facts.md` |
| Adding a new detector | `references/detectors.md` (contracts) | recipe B |
| `build.zig`, `build.zig.zon`, module import, optimize mode | `references/zig-017.md` | recipe G |
| Zig compile error | `references/zig-017.md` (error table) | recipe C |
| How Settings detects things, decompiling, strings, jadx | `references/workflows.md` | `references/device-facts.md` |
| sed, awk, strace, fish, Termux tools | `references/workflows.md` | |
| Shell-script sysfetch | `references/workflows.md` | |
| Catalyst language | `references/workflows.md` (Catalyst) | |
| "Make it faster/smaller" | measure first (`hyperfine`, `ls -l`), then reason | |

If the request is not in the table, still follow the hard rules and ask the user for the relevant file or command output.

---

## 4. Quick facts

All **[confirmed]** on the user's device unless marked.

- Device: OnePlus Pad 4 (`OPD2514`), ColorOS 17 on Android 17 (API 37), 12 GB RAM plus 12 GB expansion, 512 GB storage.
- SoC: `ro.soc.model` = `SM8850P` (manufacturer `QTI`), marketed as Snapdragon 8 Elite Gen 5.
- CPU: all-big-core, **no little cores**. 2 Prime Oryon cores (cpus 6-7, 4,608,000 kHz) and 6 Performance Oryon cores (cpus 0-5, 3,628,800 kHz). Never write "big.LITTLE" for this chip.
- Shell: fish. Editor: nvim. Zig 0.17.0 (Termux package; std source at `/data/data/com.termux/files/usr/lib/zig/lib/std/`).
- `strace` and `getprop` both work in Termux. `zig build-exe -lc` fails with `LibCRuntimeNotFound`; the project does not use libc, so never "fix" that.
- If `getprop` shows a property, the stardust reader can find it, because both read the same mapped files [from memory, matches every case so far].

Full property values are in `references/device-facts.md`.

---

## 5. Project map and API

```
astrelis/
  build.zig  build.zig.zon
  src/main.zig                 frontend: formats and prints
  lib/stardust/
    main.zig                   module root: re-exports, fetchX() wrapper, test block
    astsoc.zig                 readProp(io, name, *[92]u8) -> Error![]const u8
    astremap.zig               property_info parser            (golden)
    pulsar.zig                 prop_area value reader          (golden)
    astrodex.zig               SoC id -> marketing name, comptime from astrodb.txt
    astrodb.txt                "ID, Name" lines, # comments
    astmem.zig                 /proc/meminfo
    astcores.zig               CPU clusters from cpufreq
    astos.zig                  ROM name and version (exposed as fetchRom)
    asthost.zig                device name and model
    astfs.zig                  readFile helper for procfs/sysfs
    astout.zig                 OutBuf, writeStrBuf, writeStrFmt, flush
```

The repo on the user's disk is the source of truth. If it differs from this map, trust the repo, and ask the user to paste a file instead of assuming.

**Public API.** The user calls `stardust.init(io)` once at startup. Before that, every getter returns `null`.

| Function | Returns |
|---|---|
| `fetchSocName()` | `?[]const u8` marketing name, else raw id (static buffer, valid until next call) |
| `fetchCores()` | `?u32` total core count |
| `fetchClusters()` | `?astcores.Cpu` groups of `{count, maxKhz}`, highest frequency first |
| `fetchMemory()` | `?astmem.Memory` all fields from one `/proc/meminfo` read |
| `fetchTotalMem()`, `fetchAvailableMem()`, `fetchUsedMem()` | `?u64` bytes |
| `fetchRom()` | `?Os` with `name` ("ColorOS") and `version` ("17") |
| `fetchHostName()`, `fetchHostModel()` | `?[]const u8` ("OnePlus Pad 4", "OPD2514") |

Units: bytes for memory, kHz for frequencies. Getters return raw values; formatting is the frontend's job.

**Status.** The property pipeline (`astremap`, `pulsar`, and the same logic in `astsoc`) is **[confirmed]**; it printed `SM8850P`. Everything else was written in chat and is **[unverified]**. Another agent also added `detectProcessorString()`, which is not part of this design. Check the repo before building on it.

---

## 6. Zig 0.17 trap list

Do not use these. Details and replacements are in `references/zig-017.md`.

| Do not write | Write instead |
|---|---|
| `@cImport(...)` | removed in 0.17 [confirmed]; declare `extern "c" fn ...` or avoid C |
| `optimize != .Debug`, `.ReleaseSmall` | `.debug`, `.safe`, `.fast`, `.small` [confirmed] |
| `pub fn main() !void` with `std.io.getStdOut()` | `pub fn main(init: std.process.Init) !void`; print via `astout` / `std.os.linux.write` |
| `std.fs.cwd().openFile(path, .{})` | `std.Io.Dir.cwd().openFile(io, path, .{})`, then `file.close(io)` [confirmed] |
| `b.addExecutable(.{ .root_source_file = ... })` | `b.addExecutable(.{ .name = ..., .root_module = b.createModule(...) })` |
| inventing a `.fingerprint` | leave it out; run `zig build`; paste the value Zig prints |
| any allocator in `lib/stardust` | fixed buffers on the stack or static storage |
| `mmap` on `/proc` or `/sys` files | `read` loop (`astfs.readFile`) |
| `-lc` / `link_libc = true` | nothing; the project has no libc |

When you are not sure a std function exists, do not guess. Ask the user to run:

```fish
grep -rn 'pub fn NAME' /data/data/com.termux/files/usr/lib/zig/lib/std/ | head
```

---

## 7. Commands to ask the user for (copy these, fish syntax)

State check at the start of repo work:

```fish
cd ~/astrelis
git status --short
ls lib/stardust
zig build 2>&1 | head -40
```

Check one property:

```fish
getprop ro.soc.model
getprop | grep -iE 'oplus|marketname|display\.id'
```

Raw property index header:

```fish
xxd -l 96 /dev/__properties__/property_info
```

Trace a failing run:

```fish
strace ./zig-out/bin/astrelis 2>&1 | head -80
```

Tests and build:

```fish
zig build test
zig build --release=small
zig build run
```

---

## 8. Recipes

### A. Add a chip to `astrodb.txt`
1. Ask the user for `getprop ro.soc.model` and the marketing name from the device's own Settings or the vendor page. Do not supply names from memory without saying so.
2. Add one line `ID, Name` using the **base id** (`SM8850`, not `SM8850P`). Prefixes: `SM` Qualcomm, `MT` MediaTek, `S5E` Samsung.
3. Search for an existing line with the same id first (`grep -n 'SM8850' lib/stardust/astrodb.txt`). Duplicate ids are a compile error.
4. Run `zig build test`. Lookup is case-insensitive and drops variant suffixes, so no extra lines for `SM8850P`.

### B. Add a new detector
1. Create `lib/stardust/astX.zig` with `pub fn detect(io: std.Io) ?T`, doc comment `//!` on top, and 2-4 `test` blocks with fixed inputs.
2. Read files with `astfs.readFile` (procfs/sysfs) or `astsoc.readProp` (properties). Never print.
3. Add `pub const astX = @import("astX.zig");` and `_ = @import("astX.zig");` in the test block of `lib/stardust/main.zig`.
4. Add a `fetchX()` wrapper returning `?T`, using `ioHandle orelse return null`.
5. Add the print line in `src/main.zig` with `astout.writeStrFmt`.
6. Tell the user: `zig build test`, then `zig build run`, and what output to paste.

### C. Fix a Zig compile error
1. Ask for the full error text if it was not pasted.
2. Match it in the error table in `references/zig-017.md`. If it matches, apply that fix.
3. If it names a missing field or function, ask the user to run the std grep from section 6 and paste the result. Do not guess the new name.
4. Change only the lines the error points at. Say "not compiled" and ask for the next output.

### D. Property read fails (`PropertyNotFound` and similar)
1. Follow the triage steps in `references/property-system.md` in order.
2. If `pulsar.zig` or `astremap.zig` differ from the golden files and the golden ones are what ran before, give the user the full golden file(s) to restore.
3. Check that the property name is complete and spelled exactly as `getprop` prints it (`ro.` prefix included).

### E. Rename a symbol or file
```fish
grep -rn 'oldName' lib src
sed -i 's/oldName/newName/g' (grep -rl 'oldName' lib src)
grep -rn 'oldName' lib src
zig build test
```
The second `grep` must print nothing. For file renames also `mv` the file and update the `@import` path and the test block.

### F. Add a ROM rule (ColorOS, OxygenOS, HyperOS, One UI, ...)
1. Ask the user for a `getprop` dump from that device (command in `references/workflows.md`). Do not add a rule from memory.
2. Rule = display name plus the property holding the version. Verified only for Oplus: `ro.build.version.oplusrom.display` gives "ColorOS". Then follow `references/detectors.md` (ROM).

### G. Write or fix `build.zig` / `build.zig.zon`
1. Start from the templates in `references/zig-017.md`. Do not write the build file from your own memory of older Zig.
2. For the missing-fingerprint error: leave `.fingerprint` out, run `zig build`, tell the user to paste the value from the message into the `.zon`, and never change it afterwards.
3. If an option name is rejected, ask for the error and fix only that line.

### H. The repo was changed by another agent and now fails
1. `git status --short` and `git diff --stat`, ask the user to paste them.
2. Compare the property files with `references/golden/` and restore if different.
3. Rebuild, then tackle remaining errors one at a time (recipe C).

---

## 9. Reply template

```
[One sentence: what this does.]

[Files: complete code blocks, each with its path as the first line comment or a heading.]

Commands (fish):
  <exact commands>

Expected: <what a correct run prints, if known>
Not compiled. Paste the output of <command> and any error.
```

---

## 10. Self-check before sending

Go through this list silently.

1. Did I use only APIs from the confirmed list or trap-list replacements, with unsure ones marked or asked about?
2. Are all commands fish syntax?
3. Are all helpers and types in my code defined in the file or clearly named in another file?
4. Did I avoid libc, allocators, printing inside detectors, and renames of working code?
5. Did I say "not compiled" and give the next command?
6. Is the answer short, with one focused change?
7. Did I use a property or chip name that is not in the reference files or the user's paste? If yes, remove it or ask.
8. Did I mention the skill or its labels in a way that confuses the user? Keep labels, drop meta talk.
