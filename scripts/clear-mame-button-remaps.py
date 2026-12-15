#!/usr/bin/python3 -I
"""Remove button remaps (<port type="Pn_BUTTONm">) from MAME 2010's per-game configs, so the only
controller mapping is RetroArch's (remaps/, scripts/install-remaps.sh). Everything else in the files
(coin counters, DIP switches, other settings) is kept.

  scripts/clear-mame-button-remaps.py          show what would be removed
  scripts/clear-mame-button-remaps.py apply    back up the files, then remove them

Backup: ~/RetroArch-Library/backup/mame2010-cfg-<date>/ (copy it back to undo).
"""
import os
import re
import shutil
import sys
import time

CFG = os.path.expanduser("~/RetroArch-Library/saves/MAME 2010/mame2010/cfg")
BACKUP = os.path.expanduser(f"~/RetroArch-Library/backup/mame2010-cfg-{time.strftime('%Y%m%d-%H%M%S')}")
PORT = re.compile(r'[ \t]*<port\b[^>]*\btype="P\d+_BUTTON\d+"[^>]*>.*?</port>[ \t]*\n', re.S)
EMPTY_INPUT = re.compile(r'[ \t]*<input>\s*</input>[ \t]*\n')

apply = sys.argv[1:] == ["apply"]
changed = []
for name in sorted(os.listdir(CFG)):
    if not name.endswith(".cfg"):
        continue
    path = os.path.join(CFG, name)
    text = open(path, encoding="utf-8-sig").read()
    n = len(PORT.findall(text))
    if n:
        changed.append((name, path, EMPTY_INPUT.sub("", PORT.sub("", text)), n))
for name, _, _, n in changed:
    print(f"{name:<14} {n:>3} button remaps")
print(f"{len(changed)} files, {sum(c[3] for c in changed)} button remaps")
if apply and changed:
    os.makedirs(BACKUP)
    for name, path, new, _ in changed:
        shutil.copy2(path, os.path.join(BACKUP, name))
        with open(path, "w", encoding="utf-8") as f:
            f.write(new)
    print(f"backup: {BACKUP}")
