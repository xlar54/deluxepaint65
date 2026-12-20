# deluxepaint65

DeluxePaint 65 is a paint program for the MEGA65, modeled after Electronic Arts'
**Deluxe Paint IV**. It reuses the FCM graphics routines from `m65-fcm` and
selected tooling/helpers from `mega-simcity` to provide a drawing surface,
shape/brush tools, palette handling, and a DeluxePaint-style UI.

## Key goals
- A responsive 320x200, 256-colour drawing surface on the MEGA65 (FCM bitmap mode)
- DeluxePaint IV layout: top title/menu bar, right-side toolbox, FG/BG colour
  indicator, CLR/UNDO, and a palette
- Painting tools: freehand (dotted + continuous), line, curve, fill, airbrush,
  rectangle/circle/ellipse/polygon, brush selector, text, magnify, symmetry
- Palette and colour management via the VIC-IV RAM palette
- A low resident-RAM footprint by pushing heavy features into `$A000` overlays
  (mega-simcity style), staged from Attic RAM on demand

## Architecture
- The **resident** program lives in `$2001-$9FFF` and stays small; a build-time
  guard (`.cerror * > $A000`) keeps it out of the overlay windows.
- There are **two overlay windows** with different lifetime classes:
  - The **modal window** at `$A000-$AFFF` runs one overlay at a time, DMA'd down
    from its Attic megabyte slot and `JMP`'d into (it runs modal and `RTS`es
    back): requesters, the pull-down menus (`ovr-menu`), and the flood-fill
    worker. The file requester is a special 8KB overlay at `$A000-$BFFF`
    because it also owns directory parsing and picture save/load/delete I/O.
  - The **mode window** at `$B000-$BFFF` holds ONE persistent paint mode -
    currently `ovr-mag` (the whole magnify subsystem), loaded when magnify is
    armed and resident in the window for the whole session, so modal overlays
    (e.g. flood fill inside magnify) run without clobbering it. Future tenants:
    stencil/perspective modes.
- The **canvas** is the 320x200 FCM bitmap framebuffer at `$40000`; screen RAM is
  at `$12000`. A hardware sprite (sprite 0) is the mouse pointer.
- The **boot asset loader** loads PRG assets from disk into a `$50000` staging
  buffer, skips the PRG header, then DMAs the body into reserved Attic slots.
  Boot assets: `uifont` (glyphs + toolbar icon bitmaps, read from `$8000000`)
  and the overlays `ovr-about`, `ovr-fill`, `ovr-file`, `ovr-flood`,
  `ovr-quit`, `ovr-flip`, `ovr-notimpl`, `ovr-spacing`, `ovr-menu`, and
  `ovr-mag`, staged in `$8040000` 4KB slots.

## Repository layout
- `src/main.asm` - DeluxePaint 65 entry point (resident).
- `src/paint/` - paint modules: `layout.asm` (geometry), `state.asm`, `mouse.asm`,
  `pointer.asm`, `canvas.asm`, `ui.asm`.
- `src/graphics/` - FCM/NCM/bitmap/shape/fill graphics library (from `m65-fcm`).
- `src/simcity/` - mega-simcity reference (mouse, overlays, toolbar, sprites).
- `src/demos.asm` - standalone graphics-library demo runner (not the paint app).
- `src/overlays/` - overlay PRG sources (modal `$A000` / mode `$B000` windows).
- `tools/autoboot.py` - writes the disk's `AUTOBOOT.C65` (from the MEGA65 project template).
- `docs/` - the DeluxePaint IV manual (PDF and text).
- `target/` - build output: `deluxepaint65.d81`, plus `main.lbl`/`main.lst` for debugging.

## Quick start
1. Build (uses `64tass.exe` and `c1541.exe` in the repo root):

```bat
build.bat
```

This assembles `src\assets\uifont.asm`, `src\main.asm`, and every overlay,
then produces `target\deluxepaint65.d81`. The disk's first file is `autoboot.c65`
(`10 RUN "DELUXEPAINT65"`), so a real MEGA65 starts the program at power-on and
the emulator's autoload runs it. After a successful build only the d81 and
`main.lbl`/`main.lst` are left in `target\`. Needs `python` on the PATH.

2. Run in the MEGA65 emulator:

```bat
run.bat
```

`run.bat` calls `build.bat` and launches `xmega65` with the disk attached and
autoloaded. Adjust the emulator path in `run.bat` if yours differs.

## Manuals
- `docs/DeluxePaint_IV_Manual.txt` - primary design reference (converted from the PDF).
- `docs/DeluxePaint_IV_Manual.pdf` - the original manual.

## Bundled tools
The repo root includes two Windows command-line tools that `build.bat` runs:

| Tool | Used for | Project | Source |
|---|---|---|---|
| `64tass.exe` (v1.60.3243) | Assembler | [64tass](https://tass64.sourceforge.net/) | [SourceForge](https://sourceforge.net/projects/tass64/) |
| `c1541.exe` (VICE 3.9) | Writes the D81 | [VICE](https://vice-emu.sourceforge.io/) | [GitHub mirror](https://github.com/VICE-Team/svn-mirror) |

These are separate projects by their own authors, distributed under the GNU GPL, and
included unmodified so that the project builds without installing anything else. Their
licences apply to them, not to this project.
