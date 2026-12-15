#!/bin/bash
# Capture one game with a list of shader options and build a local HTML page to compare them.
#   scripts/shader-compare.sh <options.tsv> <out dir>
# options.tsv (TAB-separated, see tools/shader-compare/):
#   game <TAB> <system folder in ~/ROMs> <TAB> <zip or file name> <TAB> <core>
#   frames <TAB> <full-image frame> <TAB> <crop frame>
#   crop <TAB> <x> <TAB> <y> <TAB> <size>      (fractions of the screenshot height)
#   option <TAB> none|<preset, relative to the installed retroarch-macos-setup shaders> <TAB> <label>
# Run it inside scripts/with-1to1-display.sh to capture in the 1:1 display mode.
set -euo pipefail
REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
OPTS=$1; OUT=$2
SH="$HOME/Library/Application Support/RetroArch/shaders/retroarch-macos-setup"
CORES="$HOME/Library/Application Support/RetroArch/cores"
field() { awk -F'\t' -v k="$1" -v n="$2" '$1 == k { print $n; exit }' "$OPTS"; }
CONTENT="$HOME/ROMs/$(field game 2)/$(field game 3)"; CORE="$CORES/$(field game 4)_libretro.dylib"
F_FULL=$(field frames 2); F_CROP=$(field frames 3)
mkdir -p "$OUT/img" "$OUT/raw"
i=0
while IFS=$'\t' read -r kind preset label; do
  [[ "$kind" == option ]] || continue
  n=$(printf '%02d' $i); arg=none; [[ "$preset" != none ]] && arg="$SH/$preset"
  "$REPO/scripts/capture-frame.sh" "$CORE" "$CONTENT" "$F_FULL" "$OUT/raw/$n-full.png" "$arg"
  "$REPO/scripts/capture-frame.sh" "$CORE" "$CONTENT" "$F_CROP" "$OUT/raw/$n-cropsrc.png" "$arg"
  cp "$OUT/raw/$n-full.png" "$OUT/img/$n-full.png"
  h=$(sips -g pixelHeight "$OUT/raw/$n-cropsrc.png" | awk '/pixelHeight/{print $2}')
  read -r cx cy cs <<< "$(awk -F'\t' -v h="$h" '$1 == "crop" { printf "%d %d %d", $2*h, $3*h, $4*h }' "$OPTS")"
  sips -c "$cs" "$cs" --cropOffset "$cy" "$cx" "$OUT/raw/$n-cropsrc.png" --out "$OUT/img/$n-crop.png" >/dev/null
  i=$((i + 1))
done < "$OPTS"
python3 -I "$REPO/tools/shader-compare/page.py" "$OPTS" "$OUT"
echo "page: $OUT/index.html"
