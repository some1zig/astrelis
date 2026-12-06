# Astrelis

A fast, minimal system fetch tool written in Zig for Android/Termux.

Astrelis is the frontend binary that ties together:
- **Stardust** (`VXCorp/stardust`): Hardware and OS detection engine (CPU/SoC, memory, kernel, ROM, device model/marketing name, uptime, shell, packages).
- **Caelum** (`VXCorp/caelum`): Terminal rendering engine for side-by-side ASCII/Unicode logos and formatted system info.
- **Nyx** (`VXCorp/nyx`, via Stardust): Native Zig reader for Android's Bionic `/dev/__properties__/` binary property area (no `getprop` subprocesses).

## Requirements

- Zig `0.17.0`+
- Android / Termux (Linux `/proc`, `/sys`, `/dev/__properties__/`)

## Building & Running

```bash
zig build run
```

Or build the binary directly:

```bash
zig build
./zig-out/bin/astrelis
```

## Testing

```bash
zig build test
```
