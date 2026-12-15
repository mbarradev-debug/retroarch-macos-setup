#!/bin/bash
# Run a command with the built-in display in its 1:1 mode (1280 x 832 points = 2560 x 1664 pixels
# on the 13" MacBook Air M4) and always put back the mode that was active before.
#   scripts/with-1to1-display.sh <command> [args...]
# Restoring has two layers: the mode is held by a display-mode process with kCGConfigureForAppOnly,
# so macOS reverts it as soon as that process ends for any reason; and the EXIT trap compares the
# final mode with the saved one and sets it explicitly if they differ.
set -uo pipefail
REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
DM="$("$REPO/scripts/build-display-mode.sh")" || exit 1
ONE_TO_ONE=(1280 832 2560x1664)
ORIG="$("$DM" current)"                         # e.g. "1710x1112 pixels 3420x2224 60Hz"
read -r OW OP <<< "$(awk '{print $1, $3}' <<< "$ORIG")"
LOG="$(mktemp -t display-mode)"
HOLD=""
restore() {
  [[ -n "$HOLD" ]] && { kill "$HOLD" 2>/dev/null; wait "$HOLD" 2>/dev/null; }
  sleep 2
  local now; now="$("$DM" current)"
  if [[ "$now" != "$ORIG" ]]; then
    echo "display not restored by macOS ($now); setting $ORIG explicitly" >&2
    "$DM" set "${OW%x*}" "${OW#*x}" "$OP"; sleep 2; now="$("$DM" current)"
  fi
  echo "display after: $now (before: $ORIG)" >&2
  rm -f "$LOG"
}
trap restore EXIT
trap 'exit 130' INT TERM HUP
"$DM" hold "${ONE_TO_ONE[@]}" > "$LOG" 2>&1 & HOLD=$!
for _ in $(seq 1 20); do grep -q holding "$LOG" && break; sleep 0.25; done
grep -q holding "$LOG" || { echo "could not switch the display: $(cat "$LOG")" >&2; exit 1; }
sleep 2
echo "display during: $("$DM" current)" >&2
"$@"
