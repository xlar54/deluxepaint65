# Paint Overlays

This folder is for DeluxePaint 65 modal overlays that run in the shared
`$A000-$AFFF` resident overlay window, following the `src/simcity/overlays/`
pattern.

Each overlay is assembled as its own PRG with:

```asm
        .cpu "45gs02"
        .include "../../target/main.lbl"
        * = OVR_WINDOW_ADDR
```

The label import gives the overlay access to resident symbols from
`src/main.asm`, including shared constants, state variables, drawing helpers,
and the overlay window constants. Keep overlay entry points at the start of the
file so a resident invoker can DMA the overlay into `OVR_WINDOW_ADDR` and
`jmp OVR_WINDOW_ADDR`, just like the mega-simcity overlays.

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

Current overlays include `ovr-about`, `ovr-fill`, `ovr-file`, `ovr-quit`,
`ovr-flip`, `ovr-notimpl`, `ovr-spacing`, and the non-modal `ovr-flood` worker. Planned paint overlay
candidates include brush modes, stencil/range tools, text options, and larger
tool configuration panels.
