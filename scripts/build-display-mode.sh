#!/bin/bash
# Build tools/display-mode (Swift, macOS CoreGraphics only; needs the Xcode Command Line Tools)
# into build/display-mode/display-mode. Prints the binary's path.
set -euo pipefail
REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SRC="$REPO/tools/display-mode/main.swift"
OUT="$REPO/build/display-mode/display-mode"
mkdir -p "$(dirname "$OUT")"
if [[ ! -x "$OUT" || "$SRC" -nt "$OUT" ]]; then
  swiftc -O "$SRC" -o "$OUT" >&2
fi
echo "$OUT"
