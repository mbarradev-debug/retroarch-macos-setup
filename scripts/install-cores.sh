#!/bin/bash
# Install the libretro core of each system listed in config/systems.conf (column 2).
#
#   install-cores.sh            install missing cores; keep the ones already installed
#   install-cores.sh --update   replace every core with the buildbot's current build
#
# Source: libretro buildbot, nightly/apple/osx/arm64/latest. The buildbot keeps no older builds
# and publishes no checksums, so each install is recorded in cores/installed-cores.tsv (core,
# build date, commit, SHA-256, source, patches) and an installed core is never replaced without
# --update. Cores built locally (source "local", e.g. by build-mame2010.sh) are never replaced.
#
# Arcade rule: ARCADE must use mame2010, and no other arcade core may be listed.
set -euo pipefail

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SYSTEMS_FILE="$REPO/config/systems.conf"
CORES_DIR="$HOME/Library/Application Support/RetroArch/cores"
RECORD="$CORES_DIR/installed-cores.tsv"
BUILDBOT="https://buildbot.libretro.com/nightly/apple/osx/arm64/latest"
ARCADE_CORE="mame2010"
FORBIDDEN_ARCADE='^(fbneo|fbalpha.*|fb_alpha.*|mame|mame20[0-9][0-9].*|mame2003_plus|mame2003_midway|hbmame|mamearcade.*|fbalpha2012.*)$'

update=0
case "${1:-}" in
  "") ;;
  --update) update=1 ;;
  *) sed -n '2,5p' "$0" | sed 's/^# \{0,1\}//'; exit 2 ;;
esac

say() { printf '%s\n' "$*"; }
die() { printf 'error: %s\n' "$*" >&2; exit 1; }

entries() { grep -v -E '^[[:space:]]*(#|$)' "$SYSTEMS_FILE" | tr -d '\r' | awk 'NF { print $1, $2 }'; }

# --- arcade rule -----------------------------------------------------------------------
while read -r system core; do
  [[ -n "$core" ]] || die "no core for $system in config/systems.conf"
  if [[ "$system" == "ARCADE" && "$core" != "$ARCADE_CORE" ]]; then
    die "ARCADE must use $ARCADE_CORE (arcade rule), found $core"
  fi
  if [[ "$core" != "$ARCADE_CORE" && "$core" =~ $FORBIDDEN_ARCADE ]]; then
    die "$core is an arcade core other than $ARCADE_CORE (arcade rule)"
  fi
done < <(entries)

if pgrep -x RetroArch >/dev/null; then
  die "RetroArch is running. Quit it and run this script again."
fi

WORK="$(mktemp -d "${TMPDIR:-/tmp}/retroarch-cores.XXXXXX")"
trap 'rm -rf "$WORK"' EXIT
mkdir -p "$CORES_DIR"
HEADER=$'core\tbuild_date\tcommit\tsha256\tsource\tpatches'
if [[ ! -f "$RECORD" ]]; then
  printf '%s\n' "$HEADER" > "$RECORD"
elif [[ "$(head -1 "$RECORD")" != "$HEADER" ]]; then
  # older 4-column record: every core in it came from the buildbot
  awk -F'\t' -v h="$HEADER" 'NR == 1 { print h; next } { print $1"\t"$2"\t"$3"\t"$4"\tbuildbot\t-" }' \
    "$RECORD" > "$WORK/record" && cp "$WORK/record" "$RECORD"
fi
is_local() { awk -F'\t' -v c="$1" '$1 == c && $5 == "local" { f = 1 } END { exit !f }' "$RECORD"; }

curl -fsS --retry 3 -o "$WORK/index" "$BUILDBOT/.index-extended"

for core in $(entries | awk '{ print $2 }' | sort -u); do
  file="${core}_libretro.dylib"
  dest="$CORES_DIR/$file"
  if [[ -f "$dest" ]] && is_local "$core"; then
    say "  keep     $core (built locally; rebuild with its build script)"
    continue
  fi
  if [[ -f "$dest" && $update == 0 ]]; then
    say "  keep     $core (installed; use --update to replace)"
    continue
  fi

  line="$(grep -E " ${file}\.zip$" "$WORK/index" || true)"
  [[ -n "$line" ]] || die "$core is not on the arm64 macOS buildbot"
  build_date="${line%% *}"; rest="${line#* }"; commit="${rest%% *}"

  mkdir -p "$WORK/$core"
  curl -fsS --retry 3 -o "$WORK/$core.zip" "$BUILDBOT/$file.zip"
  unzip -q -o "$WORK/$core.zip" "$file" -d "$WORK/$core"
  new="$WORK/$core/$file"

  [[ "$(lipo -archs "$new" 2>/dev/null)" == *arm64* ]] || die "$file is not an arm64 binary"
  codesign --verify "$new" 2>/dev/null || die "$file has a broken signature"
  sha="$(shasum -a 256 "$new" | awk '{ print $1 }')"

  if [[ -f "$dest" ]] && [[ "$(shasum -a 256 "$dest" | awk '{ print $1 }')" == "$sha" ]]; then
    say "  same     $core ($build_date, $commit)"
    continue
  fi

  mv -f "$new" "$dest"
  # one line per core: drop the old record, append the new one
  grep -v -E "^${core}"$'\t' "$RECORD" > "$WORK/record" || true
  printf '%s\t%s\t%s\t%s\tbuildbot\t-\n' "$core" "$build_date" "$commit" "$sha" >> "$WORK/record"
  cp "$WORK/record" "$RECORD"
  say "  install  $core ($build_date, $commit)"
done

say "Cores in $CORES_DIR"
