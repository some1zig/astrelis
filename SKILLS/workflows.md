# Workflows and tools

Read the section that matches the request.

Contents: 1 Reverse engineering, 2 Fish and Termux toolbox, 3 sed and awk, 4 Shell sysfetch, 5 Catalyst language, 6 Fastfetch notes.

All commands are fish syntax. The user's shell is fish; bash-only syntax fails.

---

## 1. Reverse engineering

### 1.1 Unknown binary format (how the property parser was built)

1. Ask for a hexdump of the start of the file: `xxd -l 96 FILE` (fish). Never decode from memory alone.
2. Decode the first fields against the layout you remember. A good decode shows small version numbers, a size equal to the file length, and offsets inside the file.
3. State what matches and what does not. Use that to correct the layout before writing code.
4. Ask for the next hexdump at an offset the first one revealed: `xxd -s OFFSET -l 64 FILE`.
5. Write a parser with bounds checks on every offset and a clean failure for unknown versions.
6. Have the user run it and compare against a trusted tool (`getprop` for properties).

Useful tools in Termux: `xxd`, `strace`, `strings`, `unzip`, `grep`, `getprop`.

### 1.2 Find how an Android app gets a value (done for the Settings app)

1. Find the APK:
   ```fish
   find /system /system_ext /product /my_product /my_stock /my_region -name '*.apk' 2>/dev/null | grep -i settings
   ```
   The About screen lives in `/system_ext/priv-app/Settings/Settings.apk`.
2. List its contents: `unzip -l $apk | grep -E 'dex|arsc'`. If `classes*.dex` files exist, code is searchable. If not, look at the `oat` folder next to the APK.
3. Search resource strings without extracting:
   ```fish
   set apk /system_ext/priv-app/Settings/Settings.apk
   unzip -p $apk resources.arsc | grep -aoE 'Snapdragon.{0,4}[^.]{1,40}Platform' | sort -u
   ```
   Termux's `strings` is LLVM's and has **no `-e` flag**. A non-ASCII character such as the registered mark splits a string, so use `grep -aoE` on raw bytes with a wildcard around such characters.
4. Pitfalls found so far: a bare lowercase `elite` matches accent-stripped words in other languages; `head -40` can cut the real matches off; anchor patterns on capitalised or longer text.
5. Find which property names the code mentions, and in which dex file:
   ```fish
   for f in (unzip -Z1 $apk | grep -E '^classes[0-9]*\.dex$')
       echo $f (unzip -p $apk $f | strings | grep -cF 'ro.product.oplus.cpuinfo')
   end
   ```
6. List interesting property names across all code (slow; save once):
   ```fish
   unzip -p $apk 'classes*.dex' | strings > ~/settings-dex-strings.txt
   grep -oE 'ro\.[A-Za-z0-9_.]+' ~/settings-dex-strings.txt | sort -u | grep -iE 'cpu|memory|ram|display|camera|battery|market|chip|soc|nandswap' | head -80
   ```
7. Decompile only the dex file that mentions the property (do not decompile the whole APK):
   ```fish
   pkg install openjdk-21 jadx
   mkdir -p ~/dex
   unzip -o $apk classes7.dex -d ~/dex
   set -x JAVA_OPTS -Xmx4g
   termux-wake-lock
   jadx --no-res --no-debug-info -j 2 -d ~/settings-src ~/dex/classes7.dex
   grep -rn 'ro.product.oplus.cpuinfo' ~/settings-src | head
   ```
   Replace `classes7.dex` with the file the loop in step 5 reported. `jadx` availability in `pkg` depends on the repo; the jadx release zip is plain Java and runs anywhere with a JDK. Lower `-Xmx` if Android kills the process.
8. Vendor apps are usually obfuscated, so class names look like `a.b.c`. Search by string constants such as property names.
9. Use what you learn to see **which properties feed each row**, then write your own code. Do not copy vendor code or tables into the project.

### 1.3 Ask for a ROM dump (for adding a ROM rule)

```fish
getprop | grep -iE 'rom|ui\.version|oneui|emui|miui|hyperos|oplus|oppo|vivo|realme|display\.id|ro\.build\.version\.(release|sdk)|ro\.product\.(brand|manufacturer|model|device)'
```

Then ask the user what the **Settings > About** screen calls the OS and version, so the property can be matched by value.

---

## 2. Fish and Termux toolbox

### Fish syntax (what to use, what not to)

| Task | Fish | Not fish |
|---|---|---|
| loop | `for x in a b c; echo $x; end` | `for x in a b c; do ...; done` |
| set variable | `set name value` | `name=value` |
| export | `set -x NAME value` | `export NAME=value` |
| command substitution | `(cmd)` | `$(cmd)` |
| last exit status | `$status` | `$?` |
| condition | `if test -f file; ...; end` | `if [ -f file ]; then ...; fi` |
| multi-line text to file | `printf '%s\n' "line1" "line2" > file` | `cat > file <<EOF` |
| time a command | `time cmd` | |
| repeat 100 times | `for i in (seq 100); cmd; end` | `for i in {1..100}` |

Quote regexes and sed/awk programs in **single quotes** so fish leaves `$`, `*`, and backslashes alone.

### Everyday commands

```fish
getprop | grep -iE 'oplus|marketname|display\.id'              # property dump, filtered
getprop ro.soc.model                                           # one property
xxd -l 96 /dev/__properties__/property_info                    # hexdump the index
xxd -s 0x6354 -l 64 /dev/__properties__/property_info          # a node at an offset
for p in /sys/devices/system/cpu/cpufreq/policy*; echo "== $p"; cat $p/affected_cpus $p/cpuinfo_max_freq; end
grep -E 'MemTotal|MemAvailable|SwapTotal|SwapFree' /proc/meminfo
strace ./zig-out/bin/astrelis 2>&1 | head -80
zig build test
zig build --release=small
zig build run
ls -l zig-out/bin/astrelis                                     # binary size
hyperfine --warmup 5 './zig-out/bin/astrelis' 'sh astfetch.sh' # needs: pkg install hyperfine
git add -A; git commit -m "message"
git diff --stat
git checkout .                                                 # undo all uncommitted edits
```

Termux packages used: `unzip`, `binutils` (for `strings`), `openjdk-21`, `jadx`, `strace`, `hyperfine`, `git`.

---

## 3. sed and awk

### sed (edit text)

```fish
sed 's/old/new/g' file                  # preview: prints the result, file unchanged
sed -i 's/old/new/g' file               # edit in place, NO undo (commit first)
sed -i 's/old/new/g' lib/stardust/*.zig src/main.zig
sed -n '105,135p' file                  # print lines 105 to 135
sed -i '5d' file                        # delete line 5
sed -i '/TODO/d' file                   # delete lines containing TODO
sed -i 's|/a/b|/c/d|g' file             # another delimiter when text has slashes
sed -i 's/\bCpu\b/Cores/g' file         # whole-word replace
```

Rename across the project:

```fish
grep -rn 'oldName' lib src
sed -i 's/oldName/newName/g' (grep -rl 'oldName' lib src)
grep -rn 'oldName' lib src              # must print nothing
```

Gotchas: `.` matches any character (write `\.` for a literal dot); `&` in the replacement means the whole match; `-i` has no undo.

### awk (columns and math)

Shape: `pattern { action }` per line; fields are `$1 ... $NF`; `-F` sets the separator; `END { }` runs after the last line.

```fish
awk '/MemTotal/ {print $2}' /proc/meminfo
awk '/MemTotal/ {t=$2} /MemAvailable/ {a=$2} END {printf "used %.2f GiB (%d%%)\n", (t-a)/1048576, (t-a)*100/t}' /proc/meminfo
getprop | awk -F'[][]' '{print $2 " = " $4}'                  # split getprop's [key]: [value] lines
getprop | awk -F'[][]' '$2 ~ /oplusrom/ {print $2, $4}'
cat /sys/devices/system/cpu/cpufreq/policy*/cpuinfo_max_freq | awk '{printf "%.2f GHz\n", $1/1000000}'
```

---

## 4. Shell sysfetch (side project)

Goal: the fastest possible shell-script fetch. Honest expectation: a compiled no-libc binary (Astrelis) beats any shell script, because shell startup and parsing cost more than the binary's whole run. Use the script as a portable fallback and as a baseline to benchmark against.

Principles:

1. Only shell builtins plus **one** external command (`getprop`).
2. Read files with `while read -r k v _; do case $k in ... esac; done < file`, and `break` as soon as all wanted keys are found.
3. Arithmetic with `$(( ))`. No floats: compute hundredths and format by hand.
4. No subshells: `$(...)` forks. Use helper functions that set a global (`R`) instead.
5. One dump: `props=$(getprop)`, then extract with parameter expansion:
   ```sh
   prop() {
       R=${props#*"[$1]: ["}
       if [ "$R" = "$props" ]; then R=; return 1; fi
       R=${R%%]*}
   }
   ```
6. Strip a trailing letter suffix: `tail=${soc##*[0-9]}; base=${soc%"$tail"}`.
7. Hundredths to `W.FF` without forking: `f=$(( $1 % 100 )); [ "$f" -lt 10 ] && f=0$f; R=$(( $1 / 100 )).$f`.
8. Build the whole output as one string and call `printf '%s' "$out"` once (one write).
9. Failed redirections print before `2>/dev/null` applies if it comes after `<`; write `read -r x 2>/dev/null < file`.
10. Measure with `time` or `hyperfine`. One `getprop` dump versus several `getprop name` calls depends on how many values are read, so test both.

The shebang for Termux is `#!/data/data/com.termux/files/usr/bin/sh`. Check which shell `sh` is with `readlink -f (which sh)`.

---

## 5. Catalyst language (context)

The user designs **Catalyst**, a low-level language compiled in a **single pass** straight to AArch64 machine code in an ELF file. Its source is emitted by a separate very-high-level language the user made. A different syntax variant emits C or Zig.

Catalyst (low level, emitted by the high-level compiler):

```
catalyze ARCH_target = AArch64;
catalyze ELF_header = magicBytes["0x7F", "0x45", "0x4C", "0x46"];
constant std = %import("std");

constant AGE = assembleTime: lambda => [10 + 3];
universal main;
catalyze main[writer: std.Writer] > !void {
    constant name: Array = "Someone";
    variable buffer: [1024]u8 = undefined;
    attempt writer.writeFormatLine[&buffer, "Hello {str}\n", {name}];
    attempt writer.flush[stdout];
}
```

High-level language:

```
const std = import("std")
pub define main() void {
    std.println("hiii >.<")
}
```

C/Zig-emitting variant:

```
let age = 10 + 3
fun main() {
    let name = "Someone"
    echo("hai {name} >.< ")
}
```

Guidance given so far:
- Because a compiler writes Catalyst, explicit syntax (`attempt`, `assembleTime`, a leading keyword on every declaration) is a feature, not a flaw.
- Single-pass needs: declare before use or backpatching for forward references; an interpreter or constant folding for compile-time evaluation; basically unoptimized code unless a peephole pass is added; the compiler owns the whole backend (encoding, calling convention, ELF writer, each new target).
- The high-level stage should do the multi-pass work (dependency ordering, type checks, compile-time evaluation, string interpolation lowering into plain write calls) so the single-pass backend stays simple.
- Square brackets are overloaded in Catalyst (calls, arrays, compile-time blocks); `(...)` for calls would not cost anything in a single pass.
- Open question: how `!void` / `attempt` appear at the high level (does `std.println` imply an `attempt`?).

Do not "improve" the syntax unprompted; discuss it only when the user asks.

---

## 6. Fastfetch notes (for comparison and data)

- Fastfetch's Android SoC naming lives in `cpu_linux.c`: switch tables keyed by the number after `SM` / `MT` / `S5E`. Its comments cite Wikipedia lists. It is believed MIT-licensed but this was never checked; read its `LICENSE` and credit it before importing many entries.
- Its detection flow reads `ro.soc.model`, then `ro.soc.manufacturer` (fallbacks `ro.product.product.manufacturer`, `ro.product.vendor.manufacturer`, `ro.mediatek.platform`), normalises the vendor, and names the chip by number.
- Linux ARM laptops are identified through `/sys/devices/soc0/soc_id` (numeric ids such as 555, 615, 662), a separate key space from model strings.
- It groups CPU cores by `cpufreq/policy*` max frequency, the same approach as `astcores`.
- To read it on the device: `git clone --depth 1 https://github.com/fastfetch-cli/fastfetch`, then `grep -rl 'Dimensity' src`.
