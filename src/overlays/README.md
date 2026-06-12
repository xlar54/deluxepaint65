# Paint Overlays

This folder is for DeluxePaint 65 overlays, following the
`src/simcity/overlays/` pattern. There are **two overlay windows** with
different lifetime classes:

- `$A000-$AFFF` **modal window** (`OVR_WINDOW_*`): call -> run -> RTS -> forget.
  Requesters, workers, and menus live here. One modal overlay at a time.
- `$B000-$BFFF` **mode window** (`OVR_MODE_WINDOW_*`): reserved for ONE
  persistent paint mode (magnify; later stencil/perspective). A mode overlay is
  loaded when its mode toggles on and stays in the window for the whole mode
  session - modal overlays at `$A000` may run while the mode is active (e.g.
  flood fill inside magnify) without clobbering it.

Mode-window rules:
- Nothing but the active mode overlay occupies `$B000-$BFFF`. The single
  exception is the 8KB `ovr-file` (spans `$A000-$BFFF`); its invoker calls
  `mode_leave_active` first so no mode depends on the window while it runs.
- All mode STATE lives resident (overlay RAM is reset on every re-DMA); the
  overlay holds only code and constant data.
- Mode overlays begin with a fixed entry table (`jmp` vectors at the window
  base) so resident code calls fixed offsets, never overlay-internal labels.

Each overlay is assembled as its own PRG with:

```asm
        .cpu "45gs02"
        .include "../../target/main.lbl"
        * = OVR_WINDOW_ADDR        ; modal overlays
        ; * = OVR_MODE_WINDOW_ADDR ; mode overlays (e.g. ovr-mag)
```

The label import gives the overlay access to resident symbols from
`src/main.asm`, including shared constants, state variables, drawing helpers,
and the overlay window constants. Keep overlay entry points at the start of the
file so a resident invoker can DMA the overlay into its window and `jmp` to the
window base, just like the mega-simcity overlays.

Rules:
- Overlay code/data must fit within `OVR_WINDOW_SIZE` (`$1000` bytes), except
  `ovr-file`, which is an 8KB requester/disk-I/O overlay using `$A000-$BFFF`.
- Preserve resident state unless the overlay's contract says otherwise.
- Return with `rts` when the modal action is complete.
- Do not assume an overlay remains resident after returning; the next overlay
  may overwrite `$A000`.
- Use the resident `paint/modal.asm` helpers for requester/menu chrome:
  set `modal_x/modal_y/modal_w/modal_h`, call `modal_save_under`,
  draw with `modal_bevel_box`, `modal_rect`, and `modal_draw_text_zp`,
  then call `modal_restore_under`.

Current overlays: `ovr-about`, `ovr-fill`, `ovr-file`, `ovr-quit`, `ovr-flip`,
`ovr-notimpl`, `ovr-spacing`, `ovr-menu` (the pull-down menu panels), the
non-modal `ovr-flood` worker, and `ovr-mag` (the magnify subsystem - the
first tenant of the `$B000` mode window). Planned overlay candidates include
brush modes, stencil/range tools, text options, and larger tool configuration
panels.
