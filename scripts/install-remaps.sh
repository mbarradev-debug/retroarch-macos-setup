#!/bin/bash
# Install the controller remaps: remaps/<core name>/<SYSTEM>.rmp as content-directory remaps, and
# per-game layouts for config/arcade-4button.txt (layouts/4-button.rmp) and
# config/arcade-neogeo.txt (layouts/neogeo.rmp).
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

# Remove previously managed per-game remaps, then install each layout list.
mkdir -p "$DEST/$CORE"
find "$DEST/$CORE" -maxdepth 1 -name '*.rmp' ! -name 'ARCADE.rmp' -print0 |
  while IFS= read -r -d '' f; do if [[ "$(head -1 "$f")" == "$MARK" ]]; then rm -f "$f"; fi; done

install_layout() {
  local list_file="$1" layout_file="$2" label="$3" count=0
  [[ -f "$list_file" ]] || return 0
  local payload
  payload="$(printf '%s\n' "$MARK"; cat "$layout_file")"
  while IFS= read -r game; do
    printf '%s\n' "$payload" > "$DEST/$CORE/$game.rmp"
    count=$((count + 1))
  done < <({ grep -v -E '^[[:space:]]*(#|$)' "$list_file" || true; } | tr -d '\r')
  echo "remap $CORE ($label): $count games"
}

install_layout "$REPO/config/arcade-4button.txt" "$REPO/remaps/$CORE/layouts/4-button.rmp" "4-button"
install_layout "$REPO/config/arcade-neogeo.txt" "$REPO/remaps/$CORE/layouts/neogeo.rmp" "neogeo"
