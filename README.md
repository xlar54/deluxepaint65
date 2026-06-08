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
  guard (`.cerror * > $A000`) keeps it out of the overlay window.
- The **overlay window** at `$A000-$AFFF` runs one overlay at a time, DMA'd down
  from its Attic megabyte slot and `JMP`'d into (it runs modal and `RTS`es back).
  The file requester is a special 8KB overlay at `$A000-$BFFF` because it also
  owns directory parsing and picture save/load/delete I/O. Menus, modes/ranges,
  stencils, etc. are overlay candidates.
- The **canvas** is the 320x200 FCM bitmap framebuffer at `$40000`; screen RAM is
  at `$12000`. A hardware sprite (sprite 0) is the mouse pointer.
- The **boot asset loader** loads PRG assets from disk into a `$50000` staging
  buffer, skips the PRG header, then DMAs the body into reserved Attic slots.
  `uifont`, `ovr-about`, `ovr-fill`, `ovr-file`, `ovr-flood`, `ovr-quit`, and `ovr-flip` are boot
  assets; the resident UI text renderer reads glyph rows from `$8000000`,
  while overlays are staged in `$8040000` 4KB slots.

## Repository layout
- `src/main.asm` - DeluxePaint 65 entry point (resident).
- `src/paint/` - paint modules: `layout.asm` (geometry), `state.asm`, `mouse.asm`,
  `pointer.asm`, `canvas.asm`, `ui.asm`.
- `src/graphics/` - FCM/NCM/bitmap/shape/fill graphics library (from `m65-fcm`).
- `src/simcity/` - mega-simcity reference (mouse, overlays, toolbar, sprites).
- `src/demos.asm` - standalone graphics-library demo runner (not the paint app).
- `target/` - build outputs and the `deluxepaint65.d81` disk image.

## Quick start
1. Build (uses `64tass.exe` and `c1541.exe` in the repo root):

```bat
build.bat
```

This assembles `src\assets\uifont.asm`, `src\main.asm`, and the requester
overlays, then produces `target\deluxepaint65.d81` (the PRGs inside the image
are `deluxepaint65`, `uifont`, `ovr-about`, `ovr-fill`, `ovr-file`,
`ovr-flood`, `ovr-quit`, and `ovr-flip`).

2. Run in the MEGA65 emulator:

```bat
run.bat
```

`run.bat` calls `build.bat` and launches `xmega65` with the disk attached and
autoloaded. Adjust the emulator path in `run.bat` if yours differs.

## Manuals
- `DeluxePaint_IV_Manual.txt` - primary design reference (converted from the PDF).
- `Digi-Paint_3_Manual.txt` - secondary reference from the earlier design target.
