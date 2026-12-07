#!/bin/bash
# On a Mac: puts Foxbat's logo in the programs that start it (mac/boot/m1n1.bin and mac/stage2.bin). Run this after getting newer ones from Gravity Linux.
set -euo pipefail
cd "$(dirname "$0")/.."
t=$(mktemp -d)
for s in 256 128; do swift scripts/draw-svg.swift brand/mark.svg $s "$t/$s.rgba" 0.08; done
python3 -I - "$t" mac/boot/m1n1.bin mac/stage2.bin <<'P'
import sys
t, *files = sys.argv[1:]
logo = b""
for s in (256, 128):
    p = bytearray(open(f"{t}/{s}.rgba", "rb").read()); assert len(p) == s * s * 4
    p[3::4] = b"\xff" * (s * s)             # on black
    logo += p
for f in files:
    b = open(f, "rb").read(); tag = b"STACKBOTm1n1_logo_256128"
    assert b.count(tag) == 1, f
    i = b.index(tag) + len(tag)
    new = b[:i] + logo + b[i + len(logo):]; assert len(new) == len(b)
    open(f, "wb").write(new)
P
cd mac/boot && shasum -a 256 m1n1.bin > m1n1.bin.sha256
