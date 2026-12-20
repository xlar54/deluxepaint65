# deluxepaint65 — CLAUDE.md

A DeluxePaint IV clone for the MEGA65, written in 64tass assembly (`.cpu "45gs02"`).
Reference manuals in `docs/`: `docs/DeluxePaint_IV_Manual.txt` (primary), PDF alongside.

## Build & run

- `build.bat` — two-stage build:
  1. assembles `src\assets\uifont.asm` and `src\main.asm` (emits `target\main.lbl`),
  2. assembles every `src\overlays\ovr-*.asm` **against that fresh `main.lbl`**,
  3. writes `autoboot.c65` (first file, `10 RUN "DELUXEPAINT65"`, from `tools\autoboot.py`
     — needs `python`) then all PRGs to `target\deluxepaint65.d81` via c1541,
  4. deletes every other file in `target\` except the d81 and `main.lbl`/`main.lst`.
- Quit returns to BASIC by RTS (never a reset: with AUTOBOOT.C65 a reset restarts us).
- Test headless in the user's mega65-emu (`..\mega65-emu`); see its README for flags.
- `run.bat` — build.bat + launch the `%XMEGA65%` emulator.
- `64tass.exe` / `c1541.exe` live in the repo root and are invoked by **bare name**
  (cwd must be on the exe search path). Do **not** rewrite build.bat with path
  prefixes (user directive).
- From PowerShell: `$env:PATH = "$PWD;$env:PATH"; .\build.bat`
- **NEVER** run `cmd.exe /c build.bat` from git-bash/MSYS — `/c` is path-converted to
  `C:\`, cmd starts interactively, the bat never runs, and the exit code is a lying 0.
- Resident overflow shows up as the `.cerror` "resident code grew past
  OVR_WINDOW_ADDR" — scuttle a feature to an overlay, don't raise the ceiling.

## CPU memory map (bank 0)

| Range | Use |
|---|---|
| `$2001-$9FFF` | Resident program (`src/main.asm` + paint modules + graphics lib). Guarded by `.cerror * > $A000`. |
| `$A000-$AFFF` | **MODAL overlay window** (`OVR_WINDOW_*`): call → run → RTS → forget. Requesters, workers, menus. One at a time. |
| `$B000-$BFFF` | **MODE overlay window** (`OVR_MODE_WINDOW_*`): ONE persistent paint mode. Occupied by `ovr-mag` (magnify) while magnify is armed/active; later stencil/perspective. Stays loaded for the whole mode session so modal overlays at `$A000` can run concurrently (e.g. flood fill inside magnify). Loaded on demand by `ovr_mag_ensure`, tracked by `ovr_mag_loaded`; resident stubs in `paint/tools.asm` front the fixed entry table. |
| `$10000-$11FFF` | **RESERVED — C65 KERNAL DOS variables. DO NOT USE.** Clobbered by any disk I/O. |
| `$12000` | Screen RAM (FCM char-code map). Deliberately past the DOS area. |
| `$1F800-$1FFFF` | C65 colour-RAM window (first 2K of colour RAM) — avoid as general RAM. |
| `$40000` | Canvas: 320×200 256-colour FCM bitmap framebuffer (64000 bytes). |
| `$50000` | Magnify/preview snapshot page (also boot asset staging, which finishes before snapshot use). |

Colour RAM is always addressed as **`$FF80000`** (32-bit, full 32K) — never `$D800`/`$1F800`.

## Attic RAM map (`$8xxxxxx`)

| Address | Use |
|---|---|
| `$8000000` | UI font asset (boot-loaded; glyphs read via `[PTR]` 32-bit pointer) |
| `$8010000` | Undo page (one full framebuffer) |
| `$8020000` | Custom brush capture (row-major pixels) |
| `$8030000` | Modal save-under scratch (menus/requesters) |
| `$8040000`+ | Overlay PRG slots, 4KB apart: about `$0000`, fill `$1000`, file `$2000` (8KB), flood `$4000`, quit `$5000`, flip `$6000`, notimpl `$7000`, spacing `$8000`, menu `$9000`, mag `$A000`, range `$B000`, symmetry `$C000` (sine table at +`$E00`, read in place by the resident rotation engine), text `$D000` (transient: DMA'd per keystroke/blink, RTSes back; also hosts the boot-init entry), shape `$E000` (transient: rotated-ellipse renderer) |

## Overlay system (the central architecture)

**Hard constraint: RAM is tight. Anything not the core paint loop gets scuttled to an
overlay** (mega-simcity pattern). At boot, `paint/assets.asm` KERNAL-loads each overlay
PRG and DMAs it to its Attic slot. At use time, an invoker in `paint/overlays.asm` DMAs
the slot into the window and `JMP`s in; the overlay `RTS`es back to the invoker's caller.
Each overlay assembles with `* = OVR_WINDOW_ADDR` and `.include "../../target/main.lbl"`
to reference resident symbols.

Two windows, two lifetime classes:
- **`$A000` modal**: requesters/workers/menus. Loaded per call, forgotten after RTS.
- **`$B000` mode**: one persistent paint mode, loaded when the mode toggles on, resident
  in the window the whole session. Rules:
  - All mode **state lives resident** (overlay RAM resets on every re-DMA); the overlay
    holds only code and constant data. Same rule applies to modal overlays whose callers
    set parameters before invoking.
  - Mode overlays begin with a **fixed `jmp` entry table** at the window base; resident
    code calls fixed offsets, never overlay-internal labels.
  - Only the 8KB `ovr-file` (spans `$A000-$BFFF`) may trespass on `$B000`; its invoker
    calls `mode_leave_active` first. `mode_leave_active` derives activity from each
    mode's own flag (e.g. `mag_on`) — no duplicate state byte to desync.

Adding a modal overlay (checklist):
1. `src/overlays/ovr-<name>.asm` (copy ovr-template; end with `.cerror` size guard + `.fill` pad).
2. `ATTIC_OVR_<NAME>_*` constants in `main.asm` (next free 4KB slot in bank `$04`).
3. Loader stanza + name string + ready flag in `paint/assets.asm`; chain into `assets_boot_load`.
4. Invoker in `paint/overlays.asm` (check ready flag; degrade gracefully if missing).
5. build.bat: del line, assemble line, `-write` to the d81.

Shared chrome for requesters/menus: `paint/modal.asm` (bevel box, rect, text, Attic
save-under/restore, wait-left-release). Menus: resident bar/dispatch in `paint/menu.asm`,
drop-down panel in `src/overlays/ovr-menu.asm` (contract: `mu_idx` in, `A`=`CMD_*` out;
dispatch runs after the overlay returns, so handlers may invoke other modal overlays).

## Repo layout

- `src/main.asm` — resident entry; hardware constants; main loop; include order matters.
- `src/paint/` — paint modules (tools, ui, menu, modal, overlays, assets, mouse, canvas,
  canvas_mode descriptor seam, undo, state, layout, pointer).
- `src/graphics/` — FCM bitmap graphics library (plot/line/rect/circle/ellipse/polygon/
  curve/floodfill/gradient/gradfill). `floodfill_core.asm` is included by the flood
  overlay, not the resident.
- `src/overlays/` — overlay PRG sources (see its README for the full rules).
- `src/assets/` — boot-loaded assets (UI font) + shared layout include.
- `src/simcity/` — mega-simcity **reference only**; gitignored, never part of the build.
- `target/` — build output; gitignored.

## Hard-won gotchas (do not relearn these)

- **64tass symbols are case-insensitive** (`tool_fill` collides with `TOOL_FILL`), and
  cheap-local labels (`_name`) are only reachable under the enclosing non-`_` label.
- **Never keep a loop counter in X/Y/A across a `jsr`** whose callee you don't fully
  control. A clobbered X in `brush_stroke` caused the infamous "works a few times, then
  hard-freezes" magnify hang. Use a memory counter or `phx`/`plx`.
- Magnify redirects `plot_pixel`/`get_pixel` per-pixel via `mag_on`/`mag_suppress` —
  anything that draws while magnify is active goes through those hooks. Code reached
  from inside the hooks must not touch `line_*`/`rect_*` state or recurse into the
  primitives.
- Canvas X coordinates are **16-bit** everywhere (canvas is 296 px wide, toolbar at
  `x>=296`); `plot_pixel` has an optional clip window (`clip_enable`).
- Heavy per-frame redraws are synced to vblank (`wait_raster`, `$D011` bit 7); the mouse
  is polled before the wait so the whole blank window is free for drawing.
- Debugging hard hangs: border-colour stage markers (`sta $D020` at suspect stages) —
  the frozen colour names the hung stage. This is how the magnify freeze was found.
- Filled circles delegate to `draw_ellipse`'s scanline filler, and rotated ellipses
  delegate to `draw_polygon_vertices` — the shape primitives are a web; they stay
  resident together (and `ovr-fill` calls them from the modal window).
