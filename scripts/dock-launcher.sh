#!/bin/bash
# Put "RetroArch Arcade.app" in the Dock in place of RetroArch.app (and of entries for apps of the
# previous setup that no longer exist). Backs up the Dock settings first, then restarts the Dock.
#   scripts/dock-launcher.sh          show what would change
#   scripts/dock-launcher.sh apply    change it
# Restore the backup: defaults import com.apple.dock <backup.plist> && killall Dock
set -euo pipefail
LAUNCHER="/Applications/RetroArch Arcade.app"
REPLACE=("/Applications/RetroArch.app" "/Applications/RetroArch CRT.app" "/Applications/RetroArch CRT Debug.app")
BACKUP_DIR="$HOME/RetroArch-Library/backup"
[[ -d "$LAUNCHER" ]] || { echo "error: $LAUNCHER not installed (scripts/install-launcher.sh)" >&2; exit 1; }
MODE=${1:-show}
tmp="$(mktemp)"; defaults export com.apple.dock "$tmp"
python3 -I - "$tmp" "$MODE" "$LAUNCHER" "${REPLACE[@]}" <<'PY'
import plistlib, sys, urllib.parse
path, mode, launcher, replace = sys.argv[1], sys.argv[2], sys.argv[3], set(sys.argv[4:])
d = plistlib.load(open(path, "rb"))
apps = d.get("persistent-apps", [])
def app_path(t):
    u = t.get("tile-data", {}).get("file-data", {}).get("_CFURLString", "")
    return urllib.parse.unquote(urllib.parse.urlparse(u).path).rstrip("/")
removed = [(i, app_path(t)) for i, t in enumerate(apps) if app_path(t) in replace]
present = any(app_path(t) == launcher for t in apps)
pos = removed[0][0] if removed else len(apps)
for i, p in removed: print(f"remove  Dock position {i}: {p}")
print("keep    " + launcher + " (already in the Dock)" if present else f"add     Dock position {pos}: {launcher}")
if mode != "apply":
    sys.exit(0)
apps = [t for t in apps if app_path(t) not in replace]
if not present:
    url = "file://" + urllib.parse.quote(launcher + "/")
    tile = {"tile-type": "file-tile", "tile-data": {"file-label": "RetroArch Arcade",
            "file-data": {"_CFURLString": url, "_CFURLStringType": 15}}}
    apps.insert(min(pos, len(apps)), tile)
d["persistent-apps"] = apps
plistlib.dump(d, open(path, "wb"))
PY
if [[ "$MODE" == apply ]]; then
  mkdir -p "$BACKUP_DIR"; b="$BACKUP_DIR/dock-$(date +%Y%m%d-%H%M%S).plist"
  defaults export com.apple.dock "$b"; echo "backup: $b"
  defaults import com.apple.dock "$tmp"; killall Dock; echo "Dock updated"
fi
rm -f "$tmp"
