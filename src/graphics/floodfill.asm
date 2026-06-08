;=======================================================================================
; floodfill.asm - Resident flood fill parameters.
;
; The flood fill worker and stack live in the ovr-flood overlay. Keep the small public
; parameter block resident so paint tools can set up a fill before invoking the overlay.
;=======================================================================================

flood_x:        .word 0         ; Seed point X (16-bit)
flood_y:        .byte 0         ; Seed point Y (8-bit)
flood_color:    .byte 0         ; Color to fill with
flood_mode:     .byte 0         ; 0 = boundary fill, 1 = replace fill
flood_target:   .byte 0         ; Target color to replace (mode 1 only)
