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
systems="$(grep -v -E '^[[:space:]]*(#|$)' "$REPO/config/systems.conf" | tr -d '\r' | awk 'NF { print $1 }')"
while IFS= read -r s; do check "$s" test -d "$ROMS/$s"; done <<< "$systems"
for path in "$ROMS"/*/; do
  name="$(basename "$path")"
  grep -qx -- "$name" <<< "$systems" || bad "unexpected folder $name"
done

echo "Cores"
CORES_DIR="$SUPPORT/cores"
RECORD="$CORES_DIR/installed-cores.tsv"
while read -r system core; do
  f="$CORES_DIR/${core}_libretro.dylib"
  if [[ -f "$f" && "$(lipo -archs "$f" 2>/dev/null)" == *arm64* ]]; then ok "$system: $core (arm64)"; else bad "$system: $core missing or not arm64"; fi
done < <(grep -v -E '^[[:space:]]*(#|$)' "$REPO/config/systems.conf" | tr -d '\r' | awk 'NF { print $1, $2 }')
mame_rec="$(awk -F'\t' '$1 == "mame2010"' "$RECORD" 2>/dev/null)"
if [[ "$(cut -f5 <<< "$mame_rec")" == "local" && "$(cut -f6 <<< "$mame_rec")" == *0001-never-destroy-global-resource-pool.patch* \
   && "$(cut -f6 <<< "$mame_rec")" == *0002-cps-tilemap-null-destination.patch* ]]; then
  ok "mame2010 is the local build with the quit and CPS fixes"
else
  bad "mame2010 is not the patched local build (run scripts/build-mame2010.sh)"
fi
if [[ -f "$CORES_DIR/mame2010_libretro.dylib" ]] && \
   [[ "$(shasum -a 256 "$CORES_DIR/mame2010_libretro.dylib" | awk '{ print $1 }')" == "$(cut -f4 <<< "$mame_rec")" ]]; then
  ok "mame2010 matches its recorded SHA-256"
else
  bad "mame2010 does not match its recorded SHA-256"
fi
other_arcade="$(ls "$CORES_DIR" 2>/dev/null | grep -E '^(fbneo|fbalpha|fb_alpha|hbmame|mame)[^/]*_libretro\.dylib$' | grep -v '^mame2010_libretro.dylib$' || true)"
if [[ -z "$other_arcade" ]]; then ok "no arcade core other than mame2010"; else bad "other arcade cores installed: $other_arcade"; fi

# Per-system shader presets (scripts/install-shaders.sh)
while IFS=$'\t' read -r system core preset; do
  f="$HOME/RetroArch-Library/config/$core/$system.slangp"
  target="$(sed -n 's/^#reference "\(.*\)"$/\1/p' "$f" 2>/dev/null)"
  if [[ -n "$target" && -f "$target" ]] && cmp -s "$target" "$REPO/shaders/$preset"; then
    ok "$system shader: $preset"
  else
    bad "$system shader preset missing or outdated (run scripts/install-shaders.sh)"
  fi
done < <(grep -v -E '^[[:space:]]*(#|$)' "$REPO/config/shaders.conf" | tr -d '\r')

# Per-folder overrides (scripts/configure.sh)
while IFS= read -r -d '' src; do
  rel="${src#"$REPO/config/overrides/"}"
  if cmp -s "$src" "$HOME/RetroArch-Library/config/$rel"; then ok "override $rel"; else bad "override $rel missing or outdated (run scripts/configure.sh)"; fi
done < <(find "$REPO/config/overrides" -name '*.cfg' -print0 2>/dev/null)

# Controller remaps (scripts/install-remaps.sh)
while IFS= read -r -d '' src; do
  rel="${src#"$REPO/remaps/"}"
  if [[ -f "$HOME/RetroArch-Library/config/remaps/$rel" ]] && diff -q <(tail -n +2 "$HOME/RetroArch-Library/config/remaps/$rel") "$src" >/dev/null; then
    ok "remap $rel"
  else
    bad "remap $rel missing or outdated (run scripts/install-remaps.sh)"
  fi
done < <(find "$REPO/remaps" -mindepth 2 -maxdepth 2 -name '*.rmp' -print0)
for pair in "arcade-4button.txt:4-button.rmp" "arcade-neogeo.txt:neogeo.rmp"; do
  list_name="${pair%%:*}"; layout_name="${pair##*:}"
  if python3 - "$REPO/config/$list_name" "$REPO/remaps/MAME 2010/layouts/$layout_name" "$HOME/RetroArch-Library/config/remaps/MAME 2010" <<'PY'
import os, sys
list_path, layout_path, dest_dir = sys.argv[1:4]
games = [l.strip() for l in open(list_path, encoding="utf-8") if l.strip() and not l.lstrip().startswith("#")]
expected = open(layout_path, encoding="utf-8").read()
for g in games:
    p = os.path.join(dest_dir, f"{g}.rmp")
    if not os.path.isfile(p):
        sys.exit(1)
    lines = open(p, encoding="utf-8").readlines()
    if "".join(lines[1:]) != expected:
        sys.exit(1)
PY
  then
    ok "remaps from config/$list_name ($layout_name)"
  else
    bad "remaps from config/$list_name ($layout_name) missing or outdated (run scripts/install-remaps.sh)"
  fi
done

# Playlists and thumbnails (scripts/build-playlists.py, scripts/download-thumbnails.py)
check "playlists match ~/ROMs (scripts/build-playlists.py)" "$REPO/scripts/build-playlists.py" --check >/dev/null
missing=$("$REPO/scripts/download-thumbnails.py" --report 2>/dev/null | sed -n 's/^missing images: //p')
if [[ "$missing" == "0" ]]; then ok "thumbnails: none missing or unconverted"; else bad "thumbnails: ${missing:-?} missing or unconverted (run scripts/download-thumbnails.py)"; fi

# BIOS and arcade sets (scripts/check-bios.py)
echo "BIOS and arcade sets"
if bios_out="$("$REPO/scripts/check-bios.py" 2>&1)"; then
  ok "BIOS and arcade sets (scripts/check-bios.py)"
else
  bad "BIOS and arcade sets (run scripts/check-bios.py)"
  printf '%s\n' "$bios_out" | grep -E '^[[:space:]]*(FAIL|PENDING)' | sed 's/^/    /' || true
fi

# Arcade launcher (scripts/install-launcher.sh)
LAUNCHER="/Applications/RetroArch Arcade.app"
if [[ -x "$LAUNCHER/Contents/MacOS/RetroArch Arcade" ]] && codesign --verify "$LAUNCHER" 2>/dev/null; then
  ok "RetroArch Arcade.app installed"
else
  bad "RetroArch Arcade.app missing or not signed (run scripts/install-launcher.sh)"
fi

[[ $fail == 0 ]] && echo "All checks passed." || echo "Some checks failed."
exit $fail
