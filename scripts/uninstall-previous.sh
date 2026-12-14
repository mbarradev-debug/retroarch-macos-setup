#!/bin/bash
# Back up and remove the previous RetroArch setup ("RetroArch CRT.app" launcher era).
#
#   uninstall-previous.sh backup   copy personal data to ~/RetroArch-Backup-<date> and verify it
#   uninstall-previous.sh list     print what "remove" would delete (no changes)
#   uninstall-previous.sh remove   delete the items from "list"; needs a verified backup
#
# Never touches ~/ROMs. Saves, states and screenshots in ~/RetroArch-Library are kept in place.
# Safe to run more than once: missing items are skipped.
set -euo pipefail

LIBRARY="$HOME/RetroArch-Library"
SUPPORT="$HOME/Library/Application Support/RetroArch"
BACKUP="${RA_BACKUP_DIR:-$HOME/RetroArch-Backup-$(date +%Y-%m-%d)}"

# Personal data copied by "backup" (source → folder name inside the backup)
BACKUP_ITEMS=(
  "$LIBRARY/saves|library/saves"
  "$LIBRARY/states|library/states"
  "$LIBRARY/system|library/system"
  "$LIBRARY/screenshots|library/screenshots"
  "$LIBRARY/config|library/config"
  "$LIBRARY/playlists|library/playlists"
  "$SUPPORT/config|application-support/config"
)

# Everything "remove" deletes
REMOVE_ITEMS=(
  "/Applications/RetroArch CRT.app"
  "/Applications/RetroArch%20CRT.app"
  "/Applications/RetroArch.app"
  "$SUPPORT"
  "$LIBRARY/config"
  "$LIBRARY/cache"
  "$LIBRARY/playlists"
  "$LIBRARY/system"
)

# Leftovers outside the folders above, searched by name
LEFTOVER_DIRS=(
  "$HOME/Library/Preferences"
  "$HOME/Library/Caches"
  "$HOME/Library/Saved Application State"
  "$HOME/Library/HTTPStorages"
  "$HOME/Library/WebKit"
  "$HOME/Library/LaunchAgents"
)
LEFTOVER_PATTERN='libretro|retroarch|ra-display|crt-launcher'

count_files() { find "$1" \( -type f -o -type l \) 2>/dev/null | wc -l | tr -d ' '; }

leftovers() {
  local d
  for d in "${LEFTOVER_DIRS[@]}"; do
    [[ -d "$d" ]] || continue
    find "$d" -maxdepth 1 2>/dev/null | grep -i -E "$LEFTOVER_PATTERN" || true
  done
}

do_backup() {
  local entry src dst ok=1
  mkdir -p "$BACKUP"
  echo "Backup folder: $BACKUP"
  for entry in "${BACKUP_ITEMS[@]}"; do
    src="${entry%%|*}"; dst="$BACKUP/${entry#*|}"
    if [[ ! -e "$src" ]]; then echo "  skip (missing): $src"; continue; fi
    mkdir -p "$(dirname "$dst")"
    # -a keeps timestamps; symlinks are copied as links (nothing outside the source is pulled in)
    rsync -a "$src/" "$dst/"
    local a b
    a=$(count_files "$src"); b=$(count_files "$dst")
    if [[ "$a" == "$b" ]]; then echo "  ok   $a files  ${entry#*|}"
    else echo "  FAIL source=$a backup=$b  ${entry#*|}"; ok=0; fi
  done
  [[ $ok == 1 ]] && touch "$BACKUP/.verified" && echo "Backup verified." || { echo "Backup NOT verified." >&2; exit 1; }
}

do_list() {
  local p
  echo "Would delete:"
  for p in "${REMOVE_ITEMS[@]}"; do
    [[ -e "$p" || -L "$p" ]] || continue
    printf "  %8s  %s\n" "$(du -sh "$p" 2>/dev/null | cut -f1)" "$p"
  done
  while IFS= read -r p; do
    [[ -n "$p" ]] && printf "  %8s  %s\n" "$(du -sh "$p" 2>/dev/null | cut -f1)" "$p"
  done < <(leftovers)
  echo
  echo "Kept: ~/ROMs, $LIBRARY/saves, $LIBRARY/states, $LIBRARY/screenshots"
}

do_remove() {
  [[ -f "$BACKUP/.verified" ]] || { echo "No verified backup at $BACKUP. Run: $0 backup" >&2; exit 1; }
  local p items=()
  for p in "${REMOVE_ITEMS[@]}"; do [[ -e "$p" || -L "$p" ]] && items+=("$p"); done
  while IFS= read -r p; do [[ -n "$p" ]] && items+=("$p"); done < <(leftovers)
  if [[ ${#items[@]} -eq 0 ]]; then echo "Nothing to remove."; return; fi
  for p in "${items[@]}"; do
    case "$p" in "$HOME/ROMs"*) echo "refusing to touch $p" >&2; exit 1;; esac
    rm -rf -- "$p"
    echo "  removed $p"
  done
}

case "${1:-}" in
  backup) do_backup ;;
  list)   do_list ;;
  remove) do_remove ;;
  *) sed -n '2,9p' "$0" | sed 's/^# \{0,1\}//'; exit 2 ;;
esac
