#!/bin/bash
# Copy the repository's shader presets into RetroArch's shader folder (under retroarch-macos-setup/)
# and apply the per-system presets from config/shaders.conf as RetroArch folder presets.
# The presets only reference RetroArch's own slang shaders (shaders_slang, shipped with RetroArch)
# and set parameters. Safe to run more than once.
set -euo pipefail

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SHADERS="$HOME/Library/Application Support/RetroArch/shaders"
DEST="$SHADERS/retroarch-macos-setup"
CONFIG_DIR="$HOME/RetroArch-Library/config"   # rgui_config_directory in config/retroarch.base.cfg
MARK="# Managed by retroarch-macos-setup (scripts/install-shaders.sh); edit config/shaders.conf instead."

[[ -d "$SHADERS/shaders_slang" ]] || { echo "error: $SHADERS/shaders_slang not found; open RetroArch once first" >&2; exit 1; }
mkdir -p "$DEST"
rsync -a --delete --exclude '.gitkeep' "$REPO/shaders/" "$DEST/"
echo "Shader presets in $DEST:"
(cd "$DEST" && find . -name '*.slangp' | sed 's|^\./|  |' | sort)

# Remove folder presets written by an earlier run, then write the current ones.
find "$CONFIG_DIR" -mindepth 2 -maxdepth 2 -name '*.slangp' -print0 2>/dev/null |
  while IFS= read -r -d '' f; do head -1 "$f" | grep -qxF "$MARK" && rm -f "$f"; done
echo "Per-system presets:"
grep -v -E '^[[:space:]]*(#|$)' "$REPO/config/shaders.conf" | tr -d '\r' |
  while IFS=$'\t' read -r system core preset; do
    [[ -f "$DEST/$preset" ]] || { echo "error: shaders/$preset not found" >&2; exit 1; }
    mkdir -p "$CONFIG_DIR/$core"
    printf '%s\n#reference "%s"\n' "$MARK" "$DEST/$preset" > "$CONFIG_DIR/$core/$system.slangp"
    echo "  $system ($core): $preset"
  done
