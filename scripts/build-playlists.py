#!/usr/bin/python3 -I
"""Write one RetroArch playlist per system in ~/RetroArch-Library/playlists, from the games in ~/ROMs.

  scripts/build-playlists.py           write the playlists (only those that changed)
  scripts/build-playlists.py --check   exit 1 if a playlist is missing or out of date

Each playlist has its system's core (config/systems.conf) as default core and on every entry, so
RetroArch never asks which core to use. Labels are full game names: MAME 2010's own description for
arcade sets (e.g. "Marvel Vs. Capcom: Clash of Super Heroes (USA 980123)" for mvscu.zip), and the
file name without extension for consoles (No-Intro / Redump names are already full names).
Arcade sets listed in config/arcade-pending.tsv are left out until they work.
Systems without games get no playlist. ~/ROMs is only read.
"""
import importlib.util
import json
import os
import re
import sys

HOME = os.path.expanduser("~")
REPO = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
ROMS = os.path.join(HOME, "ROMs")
PLAYLISTS = os.path.join(HOME, "RetroArch-Library", "playlists")
RA = os.path.join(HOME, "Library", "Application Support", "RetroArch")
ARCHIVES = {"zip", "7z"}


def table(name, columns):
    rows = []
    with open(os.path.join(REPO, "config", name), encoding="utf-8") as f:
        for line in f:
            line = line.rstrip("\n")
            if line.strip() and not line.lstrip().startswith("#"):
                parts = line.split("\t") if "\t" in line else line.split(None, columns - 1)
                rows.append([p.strip() for p in parts[:columns]])
    return rows


def core_info(core):
    info = {}
    with open(os.path.join(RA, "info", f"{core}_libretro.info"), encoding="utf-8") as f:
        for line in f:
            m = re.match(r'\s*(\w+)\s*=\s*"(.*)"', line)
            if m:
                info[m.group(1)] = m.group(2)
    return info


def arcade_names():
    sys.dont_write_bytecode = True   # no __pycache__ in the repository
    spec = importlib.util.spec_from_file_location("check_bios", os.path.join(REPO, "scripts", "check-bios.py"))
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    import xml.etree.ElementTree as ET
    names = {}
    for _, el in ET.iterparse(mod.mame_xml(), events=("end",)):
        if el.tag == "game":
            names[el.get("name")] = el.findtext("description") or el.get("name")
            el.clear()
    return names


def referenced(folder, files):
    """Files named inside .cue / .m3u sheets: shown through their sheet, not on their own."""
    refs = set()
    for f in files:
        if f.lower().endswith((".cue", ".m3u")):
            with open(os.path.join(folder, f), encoding="utf-8", errors="replace") as sheet:
                for line in sheet:
                    m = re.match(r'\s*FILE\s+"(.+)"', line) if f.lower().endswith(".cue") else None
                    name = m.group(1) if m else (line.strip() if f.lower().endswith(".m3u") else "")
                    if name and not name.startswith("#"):
                        refs.add(os.path.basename(name))
    return refs


def build(system, playlist, core, arcade, pending):
    folder = os.path.join(ROMS, system)
    info = core_info(core)
    exts = set(info.get("supported_extensions", "").lower().split("|"))
    if system == "ARCADE":
        exts = {"zip"}
    else:
        exts |= ARCHIVES
    files = sorted(f for f in os.listdir(folder) if not f.startswith(".") and os.path.isfile(os.path.join(folder, f)))
    refs = referenced(folder, files)
    core_path = os.path.join(RA, "cores", f"{core}_libretro.dylib")
    items = []
    for f in files:
        stem, ext = os.path.splitext(f)
        if ext[1:].lower() not in exts or f in refs:
            continue
        if system == "ARCADE":
            if stem in pending:
                continue
            label = arcade.get(stem, stem)
        else:
            label = stem
        items.append({"path": os.path.join(folder, f), "label": label, "core_path": core_path,
                      "core_name": info["display_name"], "crc32": "", "db_name": f"{playlist}.lpl"})
    items.sort(key=lambda e: e["label"].casefold())
    return {"version": "1.5", "default_core_path": core_path, "default_core_name": info["display_name"],
            "label_display_mode": 0, "right_thumbnail_mode": 0, "left_thumbnail_mode": 0,
            "thumbnail_match_mode": 0, "sort_mode": 0, "items": items}


def main():
    check = sys.argv[1:] == ["--check"]
    cores = {s: c for s, c in table("systems.conf", 2)}
    pending = {row[0] for row in table("arcade-pending.tsv", 2)}
    arcade = arcade_names() if os.path.isdir(os.path.join(ROMS, "ARCADE")) else {}
    os.makedirs(PLAYLISTS, exist_ok=True)
    stale = 0
    for system, playlist in table("playlists.tsv", 2):
        if not os.path.isdir(os.path.join(ROMS, system)):
            print(f"{system:<13} no folder ~/ROMs/{system}")
            continue
        data = build(system, playlist, cores[system], arcade, pending)
        path = os.path.join(PLAYLISTS, f"{playlist}.lpl")
        if not data["items"]:
            print(f"{system:<13} no games")
            continue
        text = json.dumps(data, indent=2, ensure_ascii=False) + "\n"
        current = open(path, encoding="utf-8").read() if os.path.isfile(path) else None
        state = "up to date" if current == text else ("out of date" if check else "written")
        if current != text:
            stale += 1
            if not check:
                with open(path + ".tmp", "w", encoding="utf-8") as f:
                    f.write(text)
                os.replace(path + ".tmp", path)
        print(f"{system:<13} {len(data['items']):>4} games  {playlist}.lpl: {state}")
    return 1 if check and stale else 0


if __name__ == "__main__":
    sys.exit(main())
