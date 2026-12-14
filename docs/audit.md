# Audit of the previous setup (read-only)

Date: 2026-12-14. Machine: MacBook Air M4, macOS Tahoe. Nothing was modified during this audit.

## 1. RetroArch install

There is no `/Applications/RetroArch.app`. The previous setup wrapped RetroArch inside a launcher:

| Path | What it is |
|---|---|
| `/Applications/RetroArch CRT.app` | Launcher bundle (`local.retroarch-mac-setup.crt-launcher`). A bash script switches the display mode with a helper tool, then opens the real app. 297 MB. |
| `/Applications/RetroArch CRT.app/Contents/Resources/RetroArch.noindex/RetroArch.app` | Real RetroArch **1.22.2**, `com.libretro.dist.RetroArch`, universal binary (x86_64 + arm64). |
| `/Applications/RetroArch%20CRT.app` | Broken leftover bundle (no `Info.plist`, no executable), 0 B of real content. |
| `~/Library/Application Support/RetroArch/retroarch-mac-setup/` | Display-mode helper (`ra-display`) and a font used by the launcher. |

Both `/Applications` bundles are outside the paths this project may touch (`/Applications/RetroArch.app` only), so removing them needs explicit approval in #2.

## 2. Configuration

- `~/Library/Application Support/RetroArch` contains `portable.txt`, so RetroArch uses that folder as its base.
- Active config: `~/Library/Application Support/RetroArch/config/retroarch.cfg`. A second copy (plus a `.bak`) lives in `~/RetroArch-Library/config/`.
- `saves`, `states`, `system` and `screenshots` in Application Support are symlinks to `~/RetroArch-Library`.

Relevant settings found:

| Setting | Value |
|---|---|
| `video_driver` | `vulkan` |
| `video_shader_enable` | `true` |
| `video_scale_integer` | `true` |
| `run_ahead_enabled` | `false` |
| `input_menu_toggle_gamepad_combo` | `0` (none) |
| `input_quit_gamepad_combo` | `0` (none) |
| `core_updater_buildbot_cores_url` | `https://buildbot.libretro.com/nightly/apple/osx/arm64/latest/` |

Per-core overrides exist for MAME 2010, MAME 2003-Plus, FinalBurn Neo and FB Alpha 2012.

## 3. Installed cores

All arm64, in `~/Library/Application Support/RetroArch/cores`:

| Core | File | Allowed by the arcade rule |
|---|---|---|
| MAME 2010 | `mame2010_libretro.dylib` | yes |
| MAME 2003-Plus | `mame2003_plus_libretro.dylib` | **no** |
| FinalBurn Neo | `fbneo_libretro.dylib` | **no** |
| FB Alpha 2012 | `fbalpha2012_libretro.dylib` | **no** |

No console cores are installed.

## 4. `~/RetroArch-Library`

| Folder | Size | Notes |
|---|---|---|
| `saves` | 96 MB | 30 files |
| `screenshots` | 12 MB | |
| `cache` | 590 MB | thumbnails cache |
| `config` | 308 KB | see above |
| `playlists` | 64 KB | `MAME.lpl` |
| `system` | 0 B | only empty `mame2010/` and `fbneo/` subfolders, **no BIOS files** |
| `states` | 0 B | |

## 5. ROM inventory (`~/ROMs`)

There are 59 uppercase system folders. Only `ARCADE` has content; every other folder, including `SATURN`, `SNES`, `GBA`, `GENESIS` and `PSX`, is empty.

`ARCADE`: 17 zip files, 322 MB, no CHD files.

## 6. MAME romset version

The MAME 2010 core is built from MAME **0.139** (`build_version` in `src/osd/retro/retroos.c` of [libretro/mame2010-libretro](https://github.com/libretro/mame2010-libretro)).

Every zip was checked file by file (name and CRC32) against the ROM definitions in the core's own `cps1.c`, `cps2.c` and `cps3.c` drivers:

| Set | Board | Result |
|---|---|---|
| sf2, sf2ce, sf2hf | CPS1 | exact match, non-merged |
| ssf2t, ssf2u, sfau, sfa2u, sfa3u, xmcotau, xmvsfur1, mshu, mshvsfu, mvscu, sgemf | CPS2 | exact match, non-merged |
| sfiiin, sfiii3n | CPS3 (NO CD) | exact match, non-merged |
| sfiii2n | CPS3 (NO CD) | **does not match 0.139** |

Conclusion: 16 of 17 sets are a non-merged **0.139** romset, consistent with 0.139u1.

### CPS3

- MAME 0.139 defines `sfiiin`, `sfiii2n` and `sfiii3n` as NO CD sets. They need **no CHD**; their content lives in files named `10`, `20`, `30`, `31`, … inside the zip.
- `sfiiin` and `sfiii3n` contain exactly those files.
- `sfiii2n` uses the later naming (`sfiii2-simm1.0` … `sfiii2-simm5.7`, 34 files) from a newer MAME version. MAME 2010 looks for `10`, `20`, `30`, `31`, `40`, `41`, `50`, `51` and will not find them. Only the BIOS file `sfiii2_asia_nocd.29f400.u2` matches. This set needs a 0.139-format replacement.

> **Pending:** the owner will provide a 0.139-format `sfiii2n`. Until then this game is expected to fail; all other arcade games go ahead. Tracked in #7.

## 7. Recommended core

**MAME 2010 (`mame2010_libretro`)**, MAME 0.139.

- Matches 16 of 17 sets exactly.
- arm64 macOS build available on the libretro buildbot: `https://buildbot.libretro.com/nightly/apple/osx/arm64/latest/mame2010_libretro.dylib.zip` (HTTP 200, listed on 2026-11-22 in `.index-extended`).
- CPS2 decryption keys are built into 0.139 (`keys_table` in `src/mame/machine/cps2crpt.c`), so no `.key` files are needed.
