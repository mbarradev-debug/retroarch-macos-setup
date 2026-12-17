# retroarch-macos-setup

Idempotent RetroArch setup for macOS on Apple Silicon, aimed at a picture and feel close to the original hardware: MAME-only arcade, flat CRT shaders, original aspect ratios, low latency and controller-only navigation.

> **Status: work in progress.** The setup is built one issue at a time. See the [v1.0 milestone](https://github.com/mbarradev-debug/retroarch-macos-setup/milestone/1) for what is done and what is next.

## Target setup

| | |
|---|---|
| Machine | MacBook Air M4 13" (Apple Silicon), macOS Tahoe |
| Controllers | 8BitDo SN30 Pro, 8BitDo M30 (6-button) |
| Video driver | Vulkan (MoltenVK) |
| Systems | ARCADE (MAME), SNES, GBA, GENESIS, SATURN, PSX, NES, MASTERSYSTEM, ATARI2600 |

## Fixed paths

| Path | Content |
|---|---|
| `~/ROMs/<SYSTEM>` | Game files, one uppercase folder per system. Read-only for the scripts, except creating missing system folders. |
| `~/RetroArch-Library` | BIOS, saves, states, configs, playlists, thumbnails |
| `/Applications/RetroArch.app` | Official RetroArch build |

Nothing depends on external disks or iCloud. RetroArch for macOS defaults to `~/Documents/RetroArch`, which iCloud syncs; `scripts/configure.sh` writes `portable.txt` and every path before RetroArch's first launch, so that folder is never created.

## Arcade rule

Every game in `~/ROMs/ARCADE`, including CPS1, CPS2 and CPS3, runs **only** with the MAME 2010 core (MAME 0.139), chosen in [#1](https://github.com/mbarradev-debug/retroarch-macos-setup/issues/1) to match the romset.

FinalBurn Neo, FB Alpha, MAME 2003, MAME 2003-Plus and any other arcade core are not used, even if a game runs better or does not boot with MAME. A game that fails is fixed inside MAME (ROM, CHD or setting), never by switching cores.

This rule applies to arcade only: each console keeps its own core.

## Repository layout

| Folder | Content |
|---|---|
| `scripts/` | Install, configure and maintenance scripts |
| `config/` | RetroArch base config and per-core overrides |
| `shaders/` | Shader presets per system |
| `remaps/` | Controller remaps per core |
| `docs/` | Audit and design notes |

## Usage

The setup is not complete yet; these scripts are available now.

Install RetroArch (official libretro build, pinned version and SHA-256, signature and notarization checked; does nothing if already installed):

```sh
scripts/install-retroarch.sh
```

Apply the base configuration (library and ROM folders, paths, Vulkan, controller menu, Start + Select opens the menu in game):

```sh
scripts/configure.sh                            # safe to run again
scripts/configure.sh --prune-empty-rom-folders  # also remove empty folders in ~/ROMs that are not systems
```

The systems are listed in `config/systems.conf`, one per line; add a line and run `configure.sh` again to add a system. RetroArch settings come from `config/retroarch.base.cfg`; only those keys are changed.

Install the cores (one per system, column 2 of `config/systems.conf`, from the libretro buildbot for macOS arm64; installed cores are kept unless `--update`):

```sh
scripts/install-cores.sh
```

Build the ARCADE core. The buildbot's MAME 2010 crashes in CPS1/CPS2 games and when RetroArch quits with a game loaded, so it is built from upstream commit `5e05495` with `patches/mame2010/0001-never-destroy-global-resource-pool.patch` and `0002-cps-tilemap-null-destination.patch` (needs the Xcode Command Line Tools; `install-cores.sh` never replaces it):

```sh
scripts/build-mame2010.sh
```

| System | Core |
|---|---|
| ARCADE | MAME 2010 (0.139), local build with the CPS fix |
| SNES | bsnes |
| GBA | mGBA |
| GENESIS, MASTERSYSTEM | Genesis Plus GX |
| SATURN | Beetle Saturn |
| PSX | Beetle PSX HW |
| NES | Mesen |
| ATARI2600 | Stella |

Install the shader presets and apply one per system:

```sh
scripts/install-shaders.sh
```

The presets in `shaders/` only reference RetroArch's own slang shaders and set parameters; curvature is always off. `config/shaders.conf` maps each system to its preset, which the script writes as a RetroArch folder preset (`~/RetroArch-Library/config/<core name>/<SYSTEM>.slangp`), so it applies only to games in `~/ROMs/<SYSTEM>` run with that core.

| System | Preset |
|---|---|
| ARCADE | `arcade.slangp`: CRT-Royale, flat, slot mask |

TV consoles (#16) and GBA (#15) are still to be chosen; their candidates are in `shaders/candidates/`.

Install the arcade launcher, `/Applications/RetroArch Arcade.app` (RetroArch's icon with an ARCADE band):

```sh
scripts/install-launcher.sh
scripts/dock-launcher.sh          # preview: put it in the Dock in place of RetroArch.app
scripts/dock-launcher.sh apply    # backs up the Dock settings to ~/RetroArch-Library/backup first
```

The launcher switches the built-in display to its 1:1 mode (1280 × 832, 2560 × 1664 pixels) and opens RetroArch. The mode is held with `kCGConfigureForAppOnly` by the launcher's own process, which ends when RetroArch ends, so macOS restores the user's mode on a normal quit, Cmd+Q, a crash, a force quit, if the launcher itself is killed, and on logout; it is never saved, so a reboot starts in the user's mode. If RetroArch is already running, the launcher only brings it to the front. Log: `~/RetroArch-Library/logs/arcade-launcher.log`. Opening RetroArch.app directly keeps the normal display mode.

ARCADE games use integer scaling on the vertical axis only (`config/overrides/MAME 2010/ARCADE.cfg`, installed by `configure.sh`): in the 1:1 mode CPS1/2/3 games (224 lines) are shown at 7× = 1568 lines, 2093 px wide (core 4:3 aspect). The same file sets the arcade latency settings measured in #10: frame delay 8 ms and a 48 ms audio buffer. `scripts/measure-frames.sh` measures frame pacing through the launcher.

Install the controller remaps:

```sh
scripts/install-remaps.sh
```

ARCADE uses the 8BitDo M30 (connected via USB-C or Bluetooth X-Input) with the 6-button Capcom layout by default (`remaps/MAME 2010/ARCADE.rmp`, a content-directory remap) and the 2×2 KOF/Capcom layout for all Neo Geo sets (`remaps/MAME 2010/layouts/neogeo.rmp`, applied per game from `config/arcade-neogeo.txt`).

| 8BitDo M30 | Capcom 6-button (CPS1 / CPS2 / CPS3) | Neo Geo (e.g. KOF 2000) |
|---|---|---|
| X (top-left) | Light punch (button 1) | A — Light punch (button 1) |
| Y (top-middle) | Medium punch (button 2) | C — Heavy punch (button 3) |
| Z (top-right) | Heavy punch (button 3) | Unmapped |
| A (bottom-left) | Light kick (button 4) | B — Light kick (button 2) |
| B (bottom-middle) | Medium kick (button 5) | D — Heavy kick (button 4) |
| C (bottom-right) | Heavy kick (button 6) | Unmapped |
| L / R shoulders | Unmapped | Unmapped |
| D-pad | Move | Move |
| `-` / `+` | Coin / Start | Coin / Start |
| `+` + `-` | RetroArch menu | RetroArch menu |
| Heart (Home), twice | Quit RetroArch (saves nvram and high scores; Cmd+Q does not) | Same |

Other games with 4 buttons or fewer can use `layouts/4-button.rmp` via `config/arcade-4button.txt` when `scripts/install-remaps.sh` runs. `GENESIS` (`remaps/Genesis Plus GX/GENESIS.rmp`) and `MASTERSYSTEM` (`remaps/Genesis Plus GX/MASTERSYSTEM.rmp`) are also pre-mapped for the 8BitDo M30. The only mapping is RetroArch's: `scripts/clear-mame-button-remaps.py` removes button remaps stored in MAME's own per-game configs (it backs them up first).

Build the playlists and download their thumbnails (run again after adding games to `~/ROMs`):

```sh
scripts/build-playlists.py
scripts/download-thumbnails.py
```

There is one playlist per system with games, named after its libretro database (`config/playlists.tsv`). Each one sets its system's core from `config/systems.conf`, so RetroArch never asks which core to use. Arcade games are listed by MAME 2010's full name (`mvscu.zip` shows as "Marvel Vs. Capcom: Clash of Super Heroes (USA 980123)"); console games by file name. Sets listed in `config/arcade-pending.tsv` are left out until they work.

Thumbnails come from the [libretro-thumbnails](https://github.com/libretro-thumbnails) repositories on GitHub, because thumbnails.libretro.com returns 404. Only the gameplay screenshot is used, one image beside the list. Repository screenshots keep the raw resolution (CPS games are 384x224), so each one is stretched, never cropped, to the shape of the original screen: 640x480 for 4:3 TV and arcade monitors, 480x640 for vertical arcade games, 720x480 for the GBA (sizes in `config/playlists.tsv`). The conversion uses `tools/thumbnail-scale` (whole-number nearest-neighbour enlargement, then one smooth reduction), built with `swiftc` on first use. Originals are kept in `~/RetroArch-Library/cache/thumbnails-src`. When there is no screenshot under the exact name, the one of the same game from another region is used.

Compare shader options on one game (exact-frame GPU screenshots and a local HTML page), with the display in its 1:1 mode only while it runs:

```sh
scripts/with-1to1-display.sh scripts/shader-compare.sh tools/shader-compare/arcade-8.tsv ~/RetroArch-Library/shader-compare
```

`with-1to1-display.sh` switches the built-in display to 1280 × 832 (2560 × 1664 pixels, one rendered pixel per panel pixel) through `tools/display-mode`, a small Swift tool built with the Command Line Tools. The mode is held with `kCGConfigureForAppOnly`, so macOS restores the previous mode when the tool exits for any reason, and the script checks and restores it again on exit. `capture-frame.sh` takes one screenshot at an exact emulated frame with a temporary config that is never saved.

Check BIOS files and arcade sets (read-only):

```sh
scripts/check-bios.py
```

Console BIOS files go in `~/RetroArch-Library/system`; the expected names and MD5 checksums are in `config/bios.tsv` (from the libretro core info files and docs). PSX and SATURN need the BIOS of the game's region; the rest is optional. Arcade BIOS sets (for example `neogeo.zip`) go in `~/ROMs/ARCADE`, next to the games, because MAME 2010 loads them from the ROM folder. Every arcade zip is checked by CRC against MAME 2010's own list (`metadata/mame2010.xml` at the pinned core commit). Known incomplete sets are listed in `config/arcade-pending.tsv`.

Check the installed setup (read-only):

```sh
scripts/check.sh
```

Remove a previous setup:

```sh
scripts/uninstall-previous.sh backup   # copy saves, BIOS and configs to ~/RetroArch-Backup-<date>
scripts/uninstall-previous.sh list     # show what would be removed
scripts/uninstall-previous.sh remove   # remove the previous setup (needs a verified backup)
```

## Updating

Every setup script is idempotent and can be re-run after pulling repository changes or adding ROMs:

- **After adding ROMs to `~/ROMs`:** run `scripts/check-bios.py`, `scripts/build-playlists.py` and `scripts/download-thumbnails.py`.
- **After changing config, shaders or remaps:** quit RetroArch, then run `scripts/configure.sh`, `scripts/install-shaders.sh` and `scripts/install-remaps.sh`.
- **Update libretro cores from the buildbot:** run `scripts/install-cores.sh --update` (the patched local `mame2010` build is never overwritten).
- **Verify everything:** run `scripts/check.sh`.

## Troubleshooting

- **`configure.sh` says RetroArch is running:** quit RetroArch first (with `Heart` twice, or `Cmd+Q`), because RetroArch rewrites `retroarch.cfg` on exit.
- **MAME high scores or NVRAM are not saved on exit:** quit from the RetroArch menu or by pressing `Heart` (`Home`) twice instead of `Cmd+Q`, which skips unloading MAME.
- **An arcade game fails to boot or `check-bios.py` reports a CRC mismatch:** MAME 2010 requires MAME **0.139** non-merged sets (`neogeo.zip` must sit alongside Neo Geo zips in `~/ROMs/ARCADE`). Sets listed in `config/arcade-pending.tsv` are excluded from playlists until replaced.
- **Controller buttons are wrong on the 8BitDo M30:** the remaps target the M30 connected over USB-C or Bluetooth X-Input (`X + Start`), where macOS `mfi` reports `Z` as `Right Shoulder` and `C` as `Right Trigger`. Also run `scripts/clear-mame-button-remaps.py` to make sure MAME's internal `cfg/` has no conflicting per-game button overrides.
- **Display stays at 1280 × 832 after using `RetroArch Arcade.app`:** the launcher holds the 1:1 mode with `kCGConfigureForAppOnly`, so macOS restores the previous mode as soon as RetroArch and the launcher exit. Inspect `~/RetroArch-Library/logs/arcade-launcher.log` if anything looks off.

## What this repository never contains

ROMs, BIOS files, CHDs, disc images, saves, save states or screenshots. Bring your own legally obtained files. The `.gitignore` blocks the usual extensions as a safety net.

## License

[MIT](LICENSE)
