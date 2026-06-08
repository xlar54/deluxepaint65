;=======================================================================================
; Flood fill worker overlay.
;
; Boot-loaded to Attic, DMA'd into OVR_WINDOW_ADDR ($A000), then entered at the first
; byte. Resident tools populate flood_x/flood_y/flood_color/flood_mode/flood_target
; before invoking this overlay.
;=======================================================================================

        .cpu "45gs02"
        .include "../../target/main.lbl"

        * = OVR_WINDOW_ADDR

ovr_flood_main:
        jsr flood_fill
        rts

        .include "../graphics/floodfill_core.asm"

        .cerror * > OVR_WINDOW_ADDR + OVR_WINDOW_SIZE, "ovr-flood grew past overlay window"
        .fill OVR_WINDOW_ADDR + OVR_WINDOW_SIZE - *, 0
