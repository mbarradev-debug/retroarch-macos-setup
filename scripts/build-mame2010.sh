#!/bin/bash
# Build MAME 2010 (MAME 0.139) for Apple Silicon from a pinned upstream commit plus local patches,
# and install it as the ARCADE core.
#
# Why: the buildbot's mame2010 crashes in CPS1/CPS2 games (EXC_BAD_ACCESS at 0x20 in
# cps_tm_draw_instance, introduced upstream in bf31735) and when RetroArch quits with a game
# loaded. patches/mame2010/0002 and 0001 fix them.
#
# Build flags follow libretro's CI template for macOS arm64 (ci-templates/osx-arm64.yml) and the
# mame2010 job in the core's .gitlab-ci.yml. The source and objects live in build/ (git-ignored).
#
# Idempotent: if the installed core was built from the same commit and patches, nothing happens.
set -euo pipefail

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
# 5e05495 is the last upstream commit that builds: 6596f32 renamed path_default_slash() in the
# vendored libretro-common without updating src/osd/retro/retromain.c, so 6596f32 and 16a9093
# fail to compile. The two commits after 5e05495 only swap the SHA-1 and CHD code for
# libretro-common's; CPS1/CPS2 and the NO CD CPS3 sets use neither CHDs nor new hashing.
COMMIT="5e054957d18c0606b98002c5599dcbd00e1b14e5"
UPSTREAM="https://github.com/libretro/mame2010-libretro.git"
# 0001: RetroArch crashed when quit (Cmd+Q) with a game loaded: the global resource pool's
#       destructor ran in exit() and freed machine_config objects that were no longer valid.
# 0002: CPS1/CPS2 crash in cps_tm_draw_instance (NULL dest), libretro/mame2010-libretro#177.
PATCHES=("$REPO/patches/mame2010/0001-never-destroy-global-resource-pool.patch"
         "$REPO/patches/mame2010/0002-cps-tilemap-null-destination.patch")
SRC="$REPO/build/mame2010-libretro"
CORES_DIR="$HOME/Library/Application Support/RetroArch/cores"
DEST="$CORES_DIR/mame2010_libretro.dylib"
RECORD="$CORES_DIR/installed-cores.tsv"
HEADER=$'core\tbuild_date\tcommit\tsha256\tsource\tpatches'

say() { printf '%s\n' "$*"; }
die() { printf 'error: %s\n' "$*" >&2; exit 1; }

# "0002-name.patch:sha256,..." identifies the patch set in the record
patch_ids() {
  local p out=""
  for p in "${PATCHES[@]}"; do
    out+="${out:+,}$(basename "$p"):$(shasum -a 256 "$p" | awk '{ print $1 }')"
  done
  printf '%s' "$out"
}
PATCH_IDS="$(patch_ids)"

# --- already installed? ------------------------------------------------------------------
if [[ -f "$DEST" && -f "$RECORD" ]]; then
  rec="$(awk -F'\t' '$1 == "mame2010"' "$RECORD")"
  sha_now="$(shasum -a 256 "$DEST" | awk '{ print $1 }')"
  if [[ "$(cut -f3 <<< "$rec")" == "${COMMIT:0:7}" && "$(cut -f4 <<< "$rec")" == "$sha_now" \
        && "$(cut -f5 <<< "$rec")" == "local" && "$(cut -f6 <<< "$rec")" == "$PATCH_IDS" ]]; then
    say "mame2010 is already built from ${COMMIT:0:7} with the same patches. Nothing to do."
    exit 0
  fi
fi

command -v clang >/dev/null || die "clang not found: install the Xcode Command Line Tools (xcode-select --install)"
SDK="$(xcrun --sdk macosx --show-sdk-path)" || die "macOS SDK not found"

# --- source at the pinned commit, patched ------------------------------------------------
if [[ ! -d "$SRC/.git" ]]; then
  git init -q "$SRC"
  git -C "$SRC" remote add origin "$UPSTREAM"
fi
if [[ "$(git -C "$SRC" rev-parse -q --verify HEAD 2>/dev/null || true)" != "$COMMIT" ]]; then
  say "Fetching mame2010-libretro ${COMMIT:0:7} ..."
  git -C "$SRC" fetch -q --depth 1 origin "$COMMIT"
  git -C "$SRC" checkout -q -f FETCH_HEAD
fi
# back to the pristine commit (objects are kept, so only changed files recompile), then patch
git -C "$SRC" reset -q --hard "$COMMIT"
for p in "${PATCHES[@]}"; do
  git -C "$SRC" apply --check "$p" || die "$(basename "$p") does not apply to ${COMMIT:0:7}"
  git -C "$SRC" apply "$p"
  say "Applied $(basename "$p")"
done

# --- build -------------------------------------------------------------------------------
JOBS="$(sysctl -n hw.ncpu)"
say "Building with $JOBS jobs (first build takes a while) ..."
make -C "$SRC" -f Makefile -j"$JOBS" \
  platform=osx arch=arm CROSS_COMPILE=1 \
  LIBRETRO_APPLE_PLATFORM=arm64-apple-macos10.15 LIBRETRO_APPLE_ISYSROOT="$SDK" \
  CC=clang++ CXX=clang++ CC_AS=clang AR=ar NATIVELD=ld LD=ld

OUT="$SRC/mame2010_libretro.dylib"
[[ -f "$OUT" ]] || die "build finished without mame2010_libretro.dylib"
[[ "$(lipo -archs "$OUT")" == *arm64* ]] || die "built core is not arm64"
codesign --verify "$OUT" 2>/dev/null || die "built core has no valid signature"

# --- install and record ------------------------------------------------------------------
pgrep -x RetroArch >/dev/null && die "RetroArch is running. Quit it and run this script again."
mkdir -p "$CORES_DIR"
cp -f "$OUT" "$DEST"
sha="$(shasum -a 256 "$DEST" | awk '{ print $1 }')"
tmp="$(mktemp)"
{ printf '%s\n' "$HEADER"; [[ -f "$RECORD" ]] && awk -F'\t' 'NR > 1 && $1 != "mame2010"' "$RECORD"
  printf 'mame2010\t%s\t%s\t%s\tlocal\t%s\n' "$(date +%Y-%m-%d)" "${COMMIT:0:7}" "$sha" "$PATCH_IDS"; } > "$tmp"
mv "$tmp" "$RECORD"
say "Installed mame2010 (${COMMIT:0:7} + ${#PATCHES[@]} patches) to $DEST"
