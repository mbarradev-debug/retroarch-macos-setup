#!/bin/bash
# Take one GPU screenshot (shader included) at an exact emulated frame, then RetroArch exits by itself.
#   scripts/capture-frame.sh <core.dylib> <content> <frames> <out.png> [none|auto|<preset.slangp>] [key=value ...]
# none: shaders off; auto: the per-system preset RetroArch finds by itself; a path: that preset.
# Extra key=value pairs are added to a temporary config for this run only (config_save_on_exit is
# off, so the user's retroarch.cfg is never changed). The same frame gives the same image every time.
# Retries (up to 4) when the screenshot comes out at the initial window size instead of fullscreen.
set -uo pipefail
CORE=$1; CONTENT=$2; FRAMES=$3; OUT=$4; SHADER=${5:-none}; shift $(( $# < 5 ? $# : 5 ))
RA=/Applications/RetroArch.app/Contents/MacOS/RetroArch
mkdir -p "$(dirname "$OUT")"
CFG="${OUT%.png}.cfg"; LOG="${OUT%.png}.log"
{
  echo 'config_save_on_exit = "false"'
  echo 'video_gpu_screenshot = "true"'
  echo 'video_fullscreen = "true"'
  echo 'video_font_enable = "false"'
  echo 'menu_enable_widgets = "false"'
  echo 'notification_show_screenshot = "false"'
  echo 'notification_show_screenshot_flash = "0"'
  [[ "$SHADER" == none ]] && echo 'video_shader_enable = "false"' || echo 'video_shader_enable = "true"'
  for kv in "$@"; do echo "${kv%%=*} = \"${kv#*=}\""; done
} > "$CFG"
args=(); [[ "$SHADER" != none && "$SHADER" != auto ]] && args=(--set-shader="$SHADER")
size() { sips -g pixelWidth -g pixelHeight "$1" 2>/dev/null | awk '/pixel/{printf "%s%s", s, $2; s="x"}'; }
for try in 1 2 3 4; do
  rm -f "$OUT"
  "$RA" --verbose --appendconfig="$CFG" ${args[@]+"${args[@]}"} --max-frames="$FRAMES" --max-frames-ss \
        --max-frames-ss-path="$OUT" -L "$CORE" "$CONTENT" > "$LOG" 2>&1
  [[ -f "$OUT" ]] || { echo "no screenshot (see $LOG)" >&2; exit 1; }
  win=$(grep -a -o 'Native window size: [0-9]*x[0-9]*' "$LOG" | head -1 | awk '{print $4}')
  [[ "$(size "$OUT")" != "$win" ]] && break
done
echo "$OUT $(size "$OUT") (try $try)"
