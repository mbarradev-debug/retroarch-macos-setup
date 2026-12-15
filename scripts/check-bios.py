#!/usr/bin/python3 -I
"""Read-only check of BIOS files and arcade sets.

Consoles: every file in config/bios.tsv is looked up in ~/RetroArch-Library/system and its MD5
compared with the official one (libretro core info files and docs).

Arcade: every zip in ~/ROMs/ARCADE is checked against MAME 2010's own list (metadata/mame2010.xml
from the pinned core commit): each ROM by CRC, the BIOS set it depends on (which MAME 2010 loads
from the ROM folder, not from system/) and any CHD it needs. Sets listed in
config/arcade-pending.tsv are reported as PENDING.

Exit code 1 if a checksum is wrong, an arcade set is incomplete (and not pending), or a system has
games but none of its region BIOS files.
"""
import hashlib
import os
import sys
import urllib.request
import xml.etree.ElementTree as ET
import zipfile

REPO = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
HOME = os.path.expanduser("~")
SYSTEM_DIR = os.path.join(HOME, "RetroArch-Library", "system")
ROMS = os.path.join(HOME, "ROMs")
ARCADE = os.path.join(ROMS, "ARCADE")
CACHE = os.path.join(HOME, "RetroArch-Library", "cache")

# Same commit as scripts/build-mame2010.sh, so the list matches the core that runs the games.
MAME_COMMIT = "5e054957d18c0606b98002c5599dcbd00e1b14e5"
MAME_XML_URL = ("https://raw.githubusercontent.com/libretro/mame2010-libretro/"
                f"{MAME_COMMIT}/metadata/mame2010.xml")
MAME_XML_SHA256 = "20eb4b0a9404cc2b0df6489d0370e215ec5f3d255c1321f7037df899dfdeec36"
MAME_XML = os.path.join(CACHE, f"mame2010-{MAME_COMMIT[:7]}.xml")

failed = False


def line(status, text):
    print(f"  {status:<8}{text}")


def fail(text):
    global failed
    failed = True
    line("FAIL", text)


def read_tsv(path):
    rows = []
    with open(path, encoding="utf-8") as f:
        for raw in f:
            if raw.startswith("#") or not raw.strip():
                continue
            rows.append(raw.rstrip("\n").split("\t"))
    return rows


def md5(path):
    h = hashlib.md5()
    with open(path, "rb") as f:
        for chunk in iter(lambda: f.read(1 << 20), b""):
            h.update(chunk)
    return h.hexdigest()


def has_games(system):
    folder = os.path.join(ROMS, system)
    return os.path.isdir(folder) and any(not n.startswith(".") for n in os.listdir(folder))


# --- consoles ----------------------------------------------------------------------------
def check_consoles():
    rows = read_tsv(os.path.join(REPO, "config", "bios.tsv"))
    header, rows = rows[0], rows[1:]
    assert header[:4] == ["system", "file", "md5", "need"], "unexpected config/bios.tsv header"
    print(f"Console BIOS ({SYSTEM_DIR})")
    region_found = {}
    for system, name, want, need, desc in rows:
        path = os.path.join(SYSTEM_DIR, name)
        if need == "region":
            region_found.setdefault(system, False)
        if not os.path.isfile(path):
            line("missing", f"{system:<13}{name}  ({need}: {desc})")
            continue
        got = md5(path)
        if got == want:
            line("ok", f"{system:<13}{name}")
            if need == "region":
                region_found[system] = True
        else:
            fail(f"{system:<13}{name}: MD5 {got}, expected {want}")
    for system, found in region_found.items():
        if found:
            continue
        if has_games(system):
            fail(f"{system}: games in ~/ROMs/{system} but no region BIOS: they will not start")
        else:
            line("note", f"{system}: no region BIOS yet (needed before adding {system} games)")


# --- arcade ------------------------------------------------------------------------------
def mame_xml():
    if os.path.isfile(MAME_XML):
        return MAME_XML
    os.makedirs(CACHE, exist_ok=True)
    print(f"  Downloading mame2010.xml ({MAME_COMMIT[:7]}) ...")
    tmp = MAME_XML + ".part"
    urllib.request.urlretrieve(MAME_XML_URL, tmp)
    h = hashlib.sha256()
    with open(tmp, "rb") as f:
        for chunk in iter(lambda: f.read(1 << 20), b""):
            h.update(chunk)
    if h.hexdigest() != MAME_XML_SHA256:
        os.remove(tmp)
        sys.exit("error: mame2010.xml checksum mismatch")
    os.replace(tmp, MAME_XML)
    return MAME_XML


def load_games(path):
    games = {}
    for _, el in ET.iterparse(path, events=("end",)):
        if el.tag != "game":
            continue
        games[el.get("name")] = {
            "cloneof": el.get("cloneof"),
            "romof": el.get("romof"),
            "isbios": el.get("isbios") == "yes",
            "roms": [(r.get("name"), r.get("crc"))
                     for r in el.findall("rom")
                     if r.get("status") != "nodump" and r.get("crc")],
            "disks": [d.get("name") for d in el.findall("disk") if d.get("status") != "nodump"],
        }
        el.clear()
    return games


def zip_crcs(name):
    path = os.path.join(ARCADE, name + ".zip")
    if not os.path.isfile(path):
        return None
    with zipfile.ZipFile(path) as z:
        return {format(i.CRC, "08x") for i in z.infolist()}


def bios_root(games, name):
    seen = set()
    while name and name not in seen:
        seen.add(name)
        g = games.get(name)
        if not g:
            return None
        if g["isbios"]:
            return name
        name = g["romof"]
    return None


def check_arcade():
    print(f"Arcade sets ({ARCADE}, MAME 2010 {MAME_COMMIT[:7]})")
    zips = sorted(n[:-4] for n in os.listdir(ARCADE) if n.endswith(".zip")) if os.path.isdir(ARCADE) else []
    if not zips:
        line("note", "no arcade sets")
        return
    games = load_games(mame_xml())
    pending = {r[0]: r[1] for r in read_tsv(os.path.join(REPO, "config", "arcade-pending.tsv"))}
    for z in zips:
        g = games.get(z)
        if g is None:
            fail(f"{z}: not a MAME 0.139 set")
            continue
        if g["isbios"]:
            line("ok", f"{z}: BIOS set")
            continue
        have = zip_crcs(z)
        parent = g["cloneof"]
        parent_have = (zip_crcs(parent) or set()) if parent else set()
        broot = bios_root(games, g["romof"])
        bios_crcs = {c for _, c in games[broot]["roms"]} if broot else set()
        own = [(n, c) for n, c in g["roms"] if c not in bios_crcs]
        needs_bios = any(c in bios_crcs for _, c in g["roms"])
        missing = [n for n, c in own if c not in have and c not in parent_have]
        problems = []
        if missing:
            problems.append(f"{len(missing)} ROM file(s) missing or with wrong CRC: {' '.join(missing[:8])}")
        if needs_bios:
            bhave = zip_crcs(broot)
            if bhave is None:
                problems.append(f"needs BIOS set {broot}.zip in ARCADE")
            elif not {c for _, c in games[broot]["roms"]} <= bhave:
                problems.append(f"BIOS set {broot}.zip is incomplete")
        for d in g["disks"]:
            if not os.path.isfile(os.path.join(ARCADE, z, d + ".chd")):
                problems.append(f"needs CHD ARCADE/{z}/{d}.chd")
        extra = f" (BIOS {broot}.zip)" if needs_bios else ""
        if not problems:
            line("ok", f"{z}{extra}")
        elif z in pending:
            line("PENDING", f"{z}: {problems[0]}. {pending[z]}")
        else:
            fail(f"{z}: " + "; ".join(problems))


def main():
    check_consoles()
    check_arcade()
    print("Some checks failed." if failed else "All required checks passed.")
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main())
