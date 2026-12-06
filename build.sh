#!/data/data/com.termux/files/usr/bin/bash
zig build
mv ./zig-out/bin/* .
rm -r ./zig-out
