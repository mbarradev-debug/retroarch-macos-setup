#!/bin/bash
# Base configuration: library folders, ROM folders and RetroArch settings.
#
#   configure.sh                         apply settings, create missing folders, report extra ROM folders
#   configure.sh --prune-empty-rom-folders
#                                        also delete ROM folders that are not in config/systems.conf
#                                        and are completely empty (hidden files included)
#
# Safe to run more than once. Never changes the content of an existing folder in ~/ROMs.
set -euo pipefail

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SYSTEMS_FILE="$REPO/config/systems.conf"
BASE_CFG="$REPO/config/retroarch.base.cfg"
ROMS="$HOME/ROMs"
LIBRARY="$HOME/RetroArch-Library"
RA_CFG="$HOME/Library/Application Support/RetroArch/config/retroarch.cfg"
LIBRARY_DIRS=(system saves states screenshots playlists playlists/builtin thumbnails config config/remaps logs recordings recordings/config)

prune=0
case "${1:-}" in
  "") ;;
  --prune-empty-rom-folders) prune=1 ;;
  *) sed -n '2,8p' "$0" | sed 's/^# \{0,1\}//'; exit 2 ;;
esac

say() { printf '%s\n' "$*"; }
die() { printf 'error: %s\n' "$*" >&2; exit 1; }

systems() { grep -v -E '^[[:space:]]*(#|$)' "$SYSTEMS_FILE" | tr -d '\r' | awk 'NF { print $1 }'; }
is_system() { systems | grep -qx -- "$1"; }

# --- library ---------------------------------------------------------------------------
say "Library: $LIBRARY"
for d in "${LIBRARY_DIRS[@]}"; do
  if [[ ! -d "$LIBRARY/$d" ]]; then mkdir -p "$LIBRARY/$d"; say "  created $d"; fi
done

# --- ROM folders -----------------------------------------------------------------------
say "ROM folders: $ROMS"
mkdir -p "$ROMS"
while IFS= read -r s; do
  if [[ ! -d "$ROMS/$s" ]]; then mkdir "$ROMS/$s"; say "  created $s"; fi
done < <(systems)

empty=() nonempty=()
for path in "$ROMS"/*/; do
  name="$(basename "$path")"
  is_system "$name" && continue
  if [[ -z "$(find "$path" -mindepth 1 -print -quit)" ]]; then empty+=("$name"); else nonempty+=("$name"); fi
done
if [[ ${#nonempty[@]} -gt 0 ]]; then
  say "  NOT a system and NOT empty (left untouched, check them): ${nonempty[*]}"
fi
if [[ ${#empty[@]} -gt 0 ]]; then
  if [[ $prune == 1 ]]; then
    for name in "${empty[@]}"; do
      # rmdir only removes empty folders: a last safety net if something appeared meanwhile
      rmdir "$ROMS/$name" && say "  removed empty $name" || say "  kept $name (no longer empty)"
    done
  else
    say "  empty non-system folders (${#empty[@]}), remove with --prune-empty-rom-folders:"
    say "    ${empty[*]}"
  fi
fi

# --- retroarch.cfg ---------------------------------------------------------------------
if pgrep -x RetroArch >/dev/null; then
  die "RetroArch is running: it rewrites retroarch.cfg on exit. Quit it and run this script again."
fi
mkdir -p "$(dirname "$RA_CFG")"
touch "$RA_CFG"
# portable.txt: RetroArch for macOS then puts every default path (saves, logs, history,
# recordings) in Application Support instead of ~/Documents/RetroArch, which iCloud syncs.
# Must exist before RetroArch's first launch (frontend/drivers/platform_darwin.m).
PORTABLE="$(dirname "$(dirname "$RA_CFG")")/portable.txt"
if [[ ! -f "$PORTABLE" ]]; then
  printf 'retroarch-macos-setup: keep RetroArch data out of ~/Documents (iCloud)\n' > "$PORTABLE"
  say "created $PORTABLE"
fi

# Set every key of the base file; keep all other lines; append keys that are missing.
tmp="$(mktemp)"
awk '
  FNR == NR {
    if ($0 ~ /^[[:space:]]*#/ || $0 !~ /=/) next
    key = $0; sub(/[[:space:]]*=.*/, "", key); gsub(/^[[:space:]]+/, "", key)
    want[key] = $0; order[++n] = key; next
  }
  {
    key = $0; sub(/[[:space:]]*=.*/, "", key)
    if (key in want) { if (!(key in done)) print want[key]; done[key] = 1; next }
    print
  }
  END { for (i = 1; i <= n; i++) if (!(order[i] in done)) print want[order[i]] }
' "$BASE_CFG" "$RA_CFG" > "$tmp"

if cmp -s "$tmp" "$RA_CFG"; then
  rm -f "$tmp"; say "retroarch.cfg: already up to date"
else
  mv "$tmp" "$RA_CFG"; say "retroarch.cfg: updated ($RA_CFG)"
fi

# Per-folder overrides (config/overrides/<core name>/<SYSTEM>.cfg), applied by RetroArch only to games
# in ~/ROMs/<SYSTEM> run with that core.
OVERRIDES_SRC="$REPO/config/overrides"
OVERRIDES_DEST="$HOME/RetroArch-Library/config"
if [[ -d "$OVERRIDES_SRC" ]]; then
  while IFS= read -r -d '' src; do
    rel="${src#"$OVERRIDES_SRC"/}"
    mkdir -p "$OVERRIDES_DEST/$(dirname "$rel")"
    if cmp -s "$src" "$OVERRIDES_DEST/$rel"; then say "override $rel: already up to date"
    else cp "$src" "$OVERRIDES_DEST/$rel"; say "override $rel: installed"; fi
  done < <(find "$OVERRIDES_SRC" -name '*.cfg' -print0)
fi
