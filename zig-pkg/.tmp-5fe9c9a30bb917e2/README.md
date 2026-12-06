# Stardust

Hardware and OS detection engine for **Astrelis**, written in Zig for Android/Termux.

Stardust reads system information directly from `/proc`, `/sys`, and Android's `/dev/__properties__/` (via **Pulsar**), returning raw optional values for frontends to format.

## Modules

- `core/astout.zig`: Buffered stdout writer.
- `sys/astcores.zig`: CPU core count and frequency cluster detection.
- `sys/astfs.zig`: Filesystem/file reading helpers.
- `sys/astmem.zig`: `/proc/meminfo` parser (total, available, used memory).
- `sys/astname.zig`: Username (`$USER`) and hostname (`gethostname`).
- `info/asthost.zig`: Device model and marketing name detection.
- `info/astkernel.zig`: Kernel release string (`uname`).
- `info/astpkg.zig`: Package count detection (`dpkg`, `pacman`).
- `info/astrom.zig`: Android ROM name and version detection.
- `info/astsoc.zig`: SoC / processor detection.
- `info/asttime.zig`: System uptime in seconds.
- `info/astxml.zig`: XML config helpers.

## Testing

```bash
zig build test
```
