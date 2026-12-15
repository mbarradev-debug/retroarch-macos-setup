#!/bin/bash
# Run content through "RetroArch Arcade.app" (the real launch path: LaunchServices, 1:1 display mode)
# for an exact number of frames with RetroArch's statistics on, and report frame pacing.
#   scripts/measure-frames.sh <core.dylib> <content> <frames> <out dir> [none|auto|<preset>] [key=value ...]
# Uses a temporary config that is never saved. Writes <out dir>/retroarch.log (debug log) and
# <out dir>/last-frame.png (GPU screenshot of the last frame; it shows the statistics panel only when
# the viewport covers the panel, e.g. with aspect_ratio_index=24 video_scale_integer=false).
# SHOT_AT=<seconds> also takes a GPU screenshot while the game runs (network command SCREENSHOT,
# enabled only in the temporary config), saved in <out dir> as RetroArch names it.
# Prints RetroArch's own estimate from the last 2048 frames (needs at least 4096 frames).
set -uo pipefail
CORE=$1; CONTENT=$2; FRAMES=$3; OUT=$4; SHADER=${5:-none}; shift $(( $# < 5 ? $# : 5 ))
LAUNCHER="/Applications/RetroArch Arcade.app"
pgrep -x RetroArch >/dev/null && { echo "error: RetroArch is already running" >&2; exit 1; }
mkdir -p "$OUT"; rm -f "$OUT/retroarch.log" "$OUT/last-frame.png"
{
  echo 'config_save_on_exit = "false"'
  echo 'video_fullscreen = "true"'
  echo 'video_gpu_screenshot = "true"'
  echo 'log_verbosity = "true"'
  echo 'frontend_log_level = "0"'
  echo 'log_to_file = "true"'
  echo 'log_to_file_timestamp = "false"'
  echo "log_dir = \"$OUT\""
  echo 'statistics_show = "true"'
  if [[ -n "${SHOT_AT:-}" ]]; then
    echo 'network_cmd_enable = "true"'; echo 'network_cmd_port = "55355"'; echo "screenshot_directory = \"$OUT\""
  fi
  echo 'menu_enable_widgets = "true"'
  echo 'notification_show_screenshot = "false"'
  echo 'notification_show_screenshot_flash = "0"'
  [[ "$SHADER" == none ]] && echo 'video_shader_enable = "false"' || echo 'video_shader_enable = "true"'
  for kv in "$@"; do echo "${kv%%=*} = \"${kv#*=}\""; done
} > "$OUT/append.cfg"
args=(); [[ "$SHADER" != none && "$SHADER" != auto ]] && args=(--set-shader="$SHADER")
start=$(date +%s)
if [[ -n "${SHOT_AT:-}" ]]; then
  ( sleep "$SHOT_AT"; printf SCREENSHOT | nc -u -w0 127.0.0.1 55355 ) &
fi
open -W "$LAUNCHER" --args --appendconfig="$OUT/append.cfg" ${args[@]+"${args[@]}"} --max-frames="$FRAMES" \
     --max-frames-ss --max-frames-ss-path="$OUT/last-frame.png" -L "$CORE" "$CONTENT"
secs=$(( $(date +%s) - start ))
hz=$(grep -a -o 'Average monitor Hz: [0-9.]* Hz. ([0-9.]* % frame time deviation' "$OUT/retroarch.log" 2>/dev/null | tail -1 | sed 's/Average monitor Hz: //; s/ Hz. (/ Hz, /; s/ % frame time deviation/ % deviation/')
size=$(sips -g pixelWidth -g pixelHeight "$OUT/last-frame.png" 2>/dev/null | awk '/pixel/{printf "%s%s", s, $2; s="x"}')
echo "time=${secs}s ${hz:-no frame statistics in log} viewport=${size:-none}"
