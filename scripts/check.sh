#!/bin/bash
# Read-only checks of the installed setup. Exit code 0 when every check passes.
# Extended issue by issue; see the milestone for what is covered so far.
set -uo pipefail

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SUPPORT="$HOME/Library/Application Support/RetroArch"
RA_CFG="$SUPPORT/config/retroarch.cfg"
ROMS="$HOME/ROMs"
fail=0

ok()  { printf '  ok    %s\n' "$*"; }
bad() { printf '  FAIL  %s\n' "$*"; fail=1; }
check() { local msg="$1"; shift; if "$@"; then ok "$msg"; else bad "$msg"; fi; }

echo "RetroArch"
check "app installed" test -d /Applications/RetroArch.app

echo "Paths"
check "~/Documents/RetroArch does not exist (iCloud)" test ! -e "$HOME/Documents/RetroArch"
check "portable.txt present" test -f "$SUPPORT/portable.txt"
check "retroarch.cfg present" test -f "$RA_CFG"
if [[ -f "$RA_CFG" ]]; then
  if grep -q 'Documents' "$RA_CFG"; then bad "retroarch.cfg has no path in ~/Documents"; else ok "retroarch.cfg has no path in ~/Documents"; fi
fi

echo "Base settings (config/retroarch.base.cfg)"
while IFS= read -r line; do
  [[ "$line" =~ ^[[:space:]]*(#|$) ]] && continue
  key="${line%% =*}"
  if grep -qxF -- "$line" "$RA_CFG" 2>/dev/null; then ok "$key"; else bad "$key: expected $line"; fi
done < "$REPO/config/retroarch.base.cfg"

echo "ROM folders"
systems="$(grep -v -E '^[[:space:]]*(#|$)' "$REPO/config/systems.conf" | tr -d ' \t\r')"
while IFS= read -r s; do check "$s" test -d "$ROMS/$s"; done <<< "$systems"
for path in "$ROMS"/*/; do
  name="$(basename "$path")"
  grep -qx -- "$name" <<< "$systems" || bad "unexpected folder $name"
done

[[ $fail == 0 ]] && echo "All checks passed." || echo "Some checks failed."
exit $fail
