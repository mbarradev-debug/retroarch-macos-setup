#!/bin/bash
# Install the official RetroArch build for macOS (universal: Apple Silicon + Intel) into
# /Applications/RetroArch.app.
#
# Source: libretro buildbot, stable channel. The version and the DMG's SHA-256 are pinned
# below, so every run installs exactly the same build. The app must also carry libretro's
# Developer ID signature and pass Gatekeeper (notarization) before it is copied.
#
# Idempotent: if the pinned version is already installed and its signature is valid, the
# script exits without changes. It never touches configs, cores or ~/ROMs.
#
# To move to a new release: update RA_VERSION and RA_SHA256 (shasum -a 256 of the new DMG).
set -euo pipefail

RA_VERSION="1.22.2"
RA_SHA256="81b79121ba26d539064ae13b4d0419a120c3d165afbe656cf5f5412b15fdb434"
RA_TEAM_ID="UK699V5ZS8"   # Developer ID Application: Daniel De Matteis (libretro)
RA_URL="https://buildbot.libretro.com/stable/${RA_VERSION}/apple/osx/universal/RetroArch_Metal.dmg"
APP="/Applications/RetroArch.app"

say() { printf '%s\n' "$*"; }
die() { printf 'error: %s\n' "$*" >&2; exit 1; }

# Prints nothing and fails if the app is missing or not signed by libretro.
signed_by_libretro() {
  codesign --verify --deep --strict "$1" 2>/dev/null || return 1
  # read the whole output first: grep -q in a pipe would close it early (SIGPIPE + pipefail)
  local info
  info="$(codesign -dv "$1" 2>&1)" || return 1
  [[ "$info" == *$'\n'"TeamIdentifier=${RA_TEAM_ID}"$'\n'* ]]
}

installed_version() {
  /usr/libexec/PlistBuddy -c "Print :CFBundleShortVersionString" "$APP/Contents/Info.plist" 2>/dev/null || true
}

[[ "$(uname -s)" == "Darwin" ]] || die "macOS only"

if [[ -d "$APP" ]] && [[ "$(installed_version)" == "$RA_VERSION" ]] && signed_by_libretro "$APP"; then
  say "RetroArch $RA_VERSION is already installed at $APP. Nothing to do."
  exit 0
fi

if pgrep -x RetroArch >/dev/null; then
  die "RetroArch is running. Quit it and run this script again."
fi

WORK="$(mktemp -d "${TMPDIR:-/tmp}/retroarch-install.XXXXXX")"
MNT="$WORK/mnt"
cleanup() {
  [[ -d "$MNT" ]] && hdiutil detach -quiet "$MNT" 2>/dev/null || true
  rm -rf "$WORK"
}
trap cleanup EXIT

say "Downloading RetroArch $RA_VERSION ..."
curl -fL --retry 3 --progress-bar -o "$WORK/RetroArch.dmg" "$RA_URL"

say "Checking SHA-256 ..."
actual="$(shasum -a 256 "$WORK/RetroArch.dmg" | awk '{print $1}')"
[[ "$actual" == "$RA_SHA256" ]] || die "checksum mismatch: expected $RA_SHA256, got $actual"

mkdir -p "$MNT"
hdiutil attach -readonly -nobrowse -noautoopen -mountpoint "$MNT" "$WORK/RetroArch.dmg" >/dev/null
SRC="$MNT/RetroArch.app"
[[ -d "$SRC" ]] || die "RetroArch.app not found in the DMG"

say "Checking signature and notarization ..."
signed_by_libretro "$SRC" || die "the app is not signed by libretro (team $RA_TEAM_ID)"
spctl --assess --type execute "$SRC" 2>/dev/null || die "Gatekeeper rejected the app"
[[ "$(/usr/libexec/PlistBuddy -c "Print :CFBundleShortVersionString" "$SRC/Contents/Info.plist")" == "$RA_VERSION" ]] \
  || die "the DMG does not contain RetroArch $RA_VERSION"

say "Installing to $APP ..."
# Copy next to the target first, then swap, so a failed copy never leaves a broken app.
STAGE="/Applications/.RetroArch.app.installing"
rm -rf "$STAGE"
ditto "$SRC" "$STAGE"
rm -rf "$APP"
mv "$STAGE" "$APP"

signed_by_libretro "$APP" || die "installed app failed the signature check"
say "RetroArch $(installed_version) installed ($(lipo -archs "$APP/Contents/MacOS/RetroArch"))."
