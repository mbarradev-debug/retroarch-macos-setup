#!/bin/bash
# Install the controller remaps: remaps/<core name>/<SYSTEM>.rmp as content-directory remaps, and the
# 4-button arcade layout as a game remap for each game in config/arcade-4button.txt.
# Safe to run more than once; removes game remaps it wrote earlier that are no longer listed.
set -euo pipefail
REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
DEST="$HOME/RetroArch-Library/config/remaps"   # input_remapping_directory in config/retroarch.base.cfg
MARK="# Managed by retroarch-macos-setup (scripts/install-remaps.sh)."
CORE="MAME 2010"

while IFS= read -r -d '' src; do
  rel="${src#"$REPO/remaps/"}"; dir="$(dirname "$rel")"
  mkdir -p "$DEST/$dir"
  { echo "$MARK"; cat "$src"; } > "$DEST/$rel.tmp"
  if cmp -s "$DEST/$rel.tmp" "$DEST/$rel"; then rm "$DEST/$rel.tmp"; echo "remap $rel: already up to date"
  else mv "$DEST/$rel.tmp" "$DEST/$rel"; echo "remap $rel: installed"; fi
done < <(find "$REPO/remaps" -mindepth 2 -maxdepth 2 -name '*.rmp' -print0)

# Per-game 4-button layout
mkdir -p "$DEST/$CORE"
find "$DEST/$CORE" -maxdepth 1 -name '*.rmp' ! -name 'ARCADE.rmp' -print0 |
  while IFS= read -r -d '' f; do if [[ "$(head -1 "$f")" == "$MARK" ]]; then rm -f "$f"; fi; done
{ grep -v -E '^[[:space:]]*(#|$)' "$REPO/config/arcade-4button.txt" || true; } | tr -d '\r' | while read -r game; do
  { echo "$MARK"; cat "$REPO/remaps/$CORE/layouts/4-button.rmp"; } > "$DEST/$CORE/$game.rmp"
  echo "remap $CORE/$game.rmp: 4-button layout"
done
