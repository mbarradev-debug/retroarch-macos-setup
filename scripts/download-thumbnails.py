#!/usr/bin/python3 -I
"""Download the gameplay screenshot of every game in the playlists written by scripts/build-playlists.py,
and convert it to the shape of the original screen.

Source: the libretro-thumbnails repositories on GitHub (raw.githubusercontent.com), Named_Snaps only.
thumbnails.libretro.com answered 404 for every image when this was written (#12).

  scripts/download-thumbnails.py            download and convert what is missing
  scripts/download-thumbnails.py --report   only show what is missing or not converted

Screenshots in the repositories keep the system's raw resolution (CPS games are 384x224). Each one is
stretched, never cropped, to the fixed size in config/playlists.tsv (640x480 for 4:3 screens), turned to
480x640 for vertical arcade games, with tools/thumbnail-scale (whole-number nearest-neighbour
enlargement, then one smooth reduction). Originals are kept in ~/RetroArch-Library/cache/thumbnails-src;
converted images go to ~/RetroArch-Library/thumbnails/<playlist>/Named_Snaps/<full name>.png.

If a repository has no screenshot under the game's exact name, the one of the same game for another
region or revision is used (never a bootleg or hack).
"""
import importlib.util
import json
import os
import re
import shutil
import struct
import subprocess
import sys
import time
import urllib.parse
import urllib.request

HOME = os.path.expanduser("~")
REPO = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
LIBRARY = os.path.join(HOME, "RetroArch-Library")
PLAYLISTS = os.path.join(LIBRARY, "playlists")
THUMBS = os.path.join(LIBRARY, "thumbnails")
CACHE = os.path.join(LIBRARY, "cache")
ORIGINALS = os.path.join(CACHE, "thumbnails-src")
KIND = "Named_Snaps"
REGIONS = ("USA", "US", "World", "Europe", "Euro", "Japan", "Asia")
UA = {"User-Agent": "retroarch-macos-setup"}
SCALER_SRC = os.path.join(REPO, "tools", "thumbnail-scale", "main.swift")
SCALER = os.path.join(REPO, "build", "thumbnail-scale", "thumbnail-scale")


def scrub(label):
    """Same character replacement RetroArch uses for thumbnail file names."""
    return re.sub(r'[&*/:`"<>?\\|]', "_", label)


def title_key(name):
    base = name.split(" (")[0].replace(" - ", "_ ")
    return re.sub(r"[ _]+", " ", base.replace("_ ", " ")).casefold().strip()


def png_size(path):
    with open(path, "rb") as f:
        head = f.read(24)
    if head[:8] != b"\x89PNG\r\n\x1a\n":
        return None
    return struct.unpack(">II", head[16:24])


def tree(repo):
    """Paths in a libretro-thumbnails repository (cached for a week)."""
    path = os.path.join(CACHE, f"thumbnails-{repo}.json")
    if not os.path.isfile(path) or time.time() - os.path.getmtime(path) > 7 * 86400:
        url = f"https://api.github.com/repos/libretro-thumbnails/{repo}/git/trees/master?recursive=1"
        with urllib.request.urlopen(urllib.request.Request(url, headers=UA), timeout=120) as r:
            data = json.load(r)
        paths = [e["path"] for e in data["tree"] if e["type"] == "blob" and e["path"].endswith(".png")]
        os.makedirs(CACHE, exist_ok=True)
        with open(path + ".tmp", "w", encoding="utf-8") as f:
            json.dump(paths, f)
        os.replace(path + ".tmp", path)
    with open(path, encoding="utf-8") as f:
        return json.load(f)


def rank(name):
    low = name.casefold()
    if "bootleg" in low or "hack" in low:
        return None
    for i, region in enumerate(REGIONS):
        if re.search(rf"\({region}[ ,)]", name):
            return i
    return len(REGIONS)


def vertical_arcade_sets():
    """MAME 2010 sets whose monitor is mounted vertically (display rotate 90 or 270)."""
    sys.dont_write_bytecode = True   # no __pycache__ in the repository
    spec = importlib.util.spec_from_file_location("check_bios", os.path.join(REPO, "scripts", "check-bios.py"))
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    import xml.etree.ElementTree as ET
    vertical = set()
    for _, el in ET.iterparse(mod.mame_xml(), events=("end",)):
        if el.tag == "game":
            display = el.find("display")
            if display is not None and display.get("rotate") in ("90", "270"):
                vertical.add(el.get("name"))
            el.clear()
    return vertical


def scaler():
    if not os.path.isfile(SCALER) or os.path.getmtime(SCALER) < os.path.getmtime(SCALER_SRC):
        os.makedirs(os.path.dirname(SCALER), exist_ok=True)
        subprocess.run(["swiftc", "-O", "-o", SCALER, SCALER_SRC], check=True)
    return SCALER


def main():
    report = sys.argv[1:] == ["--report"]
    systems = []
    with open(os.path.join(REPO, "config", "playlists.tsv"), encoding="utf-8") as f:
        for line in f:
            if line.strip() and not line.startswith("#"):
                system, name, size = line.rstrip("\n").split("\t")[:3]
                w, h = (int(n) for n in size.split("x"))
                systems.append((system, name, w, h))
    vertical = None
    missing = 0
    for system, name, width, height in systems:
        lpl = os.path.join(PLAYLISTS, f"{name}.lpl")
        if not os.path.isfile(lpl):
            continue
        with open(lpl, encoding="utf-8") as f:
            items = json.load(f)["items"]
        if system == "ARCADE" and vertical is None:
            vertical = vertical_arcade_sets()
        repo = name.replace(" ", "_")
        paths = set(tree(repo))
        by_title = {}
        for p in paths:
            kind, _, file = p.partition("/")
            if kind == KIND:
                by_title.setdefault(title_key(file[:-4]), []).append(file[:-4])
        print(f"{name}: {len(items)} games")
        for item in items:
            file = scrub(item["label"]) + ".png"
            target = os.path.join(THUMBS, name, KIND, file)
            original = os.path.join(ORIGINALS, name, KIND, file)
            stem = os.path.splitext(os.path.basename(item["path"]))[0]
            w, h = (height, width) if system == "ARCADE" and stem in vertical else (width, height)
            if os.path.isfile(target) and png_size(target) == (w, h):
                continue
            if report:
                print(f"  {item['label']}: " + ("not converted" if os.path.isfile(target) else "missing"))
                missing += 1
                continue
            os.makedirs(os.path.dirname(original), exist_ok=True)
            if os.path.isfile(target) and not os.path.isfile(original):
                shutil.move(target, original)          # unconverted download from an earlier run
            if not os.path.isfile(original):
                source = file[:-4] if f"{KIND}/{file}" in paths else None
                if source is None:
                    options = sorted((r, c) for r, c in ((rank(c), c) for c in by_title.get(title_key(file[:-4]), []))
                                     if r is not None)
                    source = options[0][1] if options else None
                if source is None:
                    print(f"  {item['label']}: no screenshot")
                    missing += 1
                    continue
                if source != file[:-4]:
                    print(f"  {item['label']}: screenshot from \"{source}\"")
                url = (f"https://raw.githubusercontent.com/libretro-thumbnails/{repo}/master/"
                       + urllib.parse.quote(f"{KIND}/{source}.png"))
                with urllib.request.urlopen(urllib.request.Request(url, headers=UA), timeout=60) as r:
                    data = r.read()
                if not data.startswith(b"\x89PNG"):
                    sys.exit(f"error: {url} is not a PNG")
                with open(original + ".tmp", "wb") as f:
                    f.write(data)
                os.replace(original + ".tmp", original)
            os.makedirs(os.path.dirname(target), exist_ok=True)
            subprocess.run([scaler(), original, target + ".tmp.png", str(w), str(h)], check=True)
            os.replace(target + ".tmp.png", target)
            ow, oh = png_size(original)
            print(f"  {item['label']}: {ow}x{oh} -> {w}x{h}")
    print(f"missing images: {missing}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
