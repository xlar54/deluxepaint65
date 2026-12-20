;=======================================================================================
; paint/pointer.asm - Hardware mouse pointer (VIC-IV sprite 0).
;
; A sprite pointer floats over the bitmap canvas without touching pixel data
; (no save/restore-under-cursor needed). Uses the VIC-IV relocatable sprite
; pointer block: VIC4_SPRPTRBNK bit7 enables 16-bit pointers, the pointer table
; lives in bank 0 here, and entry 0 = (arrow shape address / 64).
;=======================================================================================

;---------------------------------------------------------------------------------------
; detect_platform - set sprite_x_fix from PLATFORM_FLAGS (mega-simcity pattern).
; bit5 of $D60F is set on real HW (and mega65-emu) and clear under Xemu. The shift
; applied there, SPRITE_X_HW_FIX, is 0 for now (the +16 HW correction is unsettled;
; see main.asm). Run after enable_40mhz (VIC-IV I/O unlock) and before the pointer
; sprite is first positioned.
;---------------------------------------------------------------------------------------
detect_platform:
        lda #0
        sta sprite_x_fix
        lda PLATFORM_FLAGS
        and #PLATFORM_REAL_HW_BIT
        beq +
        lda #SPRITE_X_HW_FIX
        sta sprite_x_fix
+       rts

sprite_x_fix:   .byte 0         ; added to the pointer sprite X (SPRITE_X_HW_FIX on real HW)

;---------------------------------------------------------------------------------------
; pointer_sprite_init
;---------------------------------------------------------------------------------------
pointer_sprite_init:
        ; Make sure VIC-IV extended registers ($D05F/$D06C-E/$D077-8) are writable.
        lda #$47
        sta VIC4_KEY
        lda #$53
        sta VIC4_KEY

        ; sprite 0: clear X bit8 (MSB) and the VIC4 bit9, no expand/multicolor,
        ; drawn in front of the foreground.
        lda SPRITE_X_MSB
        and #%11111110
        sta SPRITE_X_MSB
        lda VIC4_SPRXMSB9
        and #%11111110
        sta VIC4_SPRXMSB9
        ; clear sprite-0 Y high bits (bit8/bit9) -- garbage here flings the
        ; pointer off-screen vertically.
        lda VIC4_SPRYMSB8
        and #%11111110
        sta VIC4_SPRYMSB8
        lda VIC4_SPRYMSB9
        and #%11111110
        sta VIC4_SPRYMSB9
        lda SPRITE_X_EXPAND
        and #%11111110
        sta SPRITE_X_EXPAND
        lda SPRITE_Y_EXPAND
        and #%11111110
        sta SPRITE_Y_EXPAND
        lda SPRITE_MULTICOLOR
        and #%11111110
        sta SPRITE_MULTICOLOR
        lda SPRITE_PRIORITY
        and #%11111110
        sta SPRITE_PRIORITY

        lda #UI_WHITE           ; white arrow
        sta SPRITE0_COLOR

        ; Relocatable sprite-pointer block -> paint_sprite_ptrs in bank 0.
        lda #<paint_sprite_ptrs
        sta VIC4_SPRPTRADRLSB
        lda #>paint_sprite_ptrs
        sta VIC4_SPRPTRADRMSB
        lda #$80                ; bit7 = enable 16-bit pointers, megabyte 0
        sta VIC4_SPRPTRBNK

        lda #<(pointer_shape / 64)
        sta paint_sprite_ptrs
        lda #>(pointer_shape / 64)
        sta paint_sprite_ptrs+1

        ; enable sprite 0 only
        lda SPRITE_ENABLE
        ora #%00000001
        sta SPRITE_ENABLE
        jsr pointer_position
        rts

;---------------------------------------------------------------------------------------
; pointer_position - sprite 0 = mouse pixel + screen offset - shape hotspot
;---------------------------------------------------------------------------------------
pointer_position:
        jsr pointer_update_shape
        jsr pointer_use_tool_cursor
        bcc _pp_use_mouse
        jsr tool_clamp_cursor
        clc
        lda cur_cx
        adc #SPRITE_SCREEN_X
        sta SPRITE0_X
        lda cur_cx+1
        adc #0
        sta pointer_x_hi
        bra _pp_xhot

_pp_use_mouse:
        clc
        lda mouse_x
        adc #SPRITE_SCREEN_X
        sta SPRITE0_X
        lda mouse_x+1
        adc #0
        sta pointer_x_hi
_pp_xhot:
        clc                     ; real-HW sprite-X correction (0 under Xemu);
        lda SPRITE0_X           ; display only - hit-testing uses mouse_x/cur_cx
        adc sprite_x_fix
        sta SPRITE0_X
        lda pointer_x_hi
        adc #0
        sta pointer_x_hi
        sec
        lda SPRITE0_X
        sbc pointer_hot_x
        sta SPRITE0_X
        lda pointer_x_hi
        sbc #0
        ; X bit8 -> SPRITE_X_MSB bit0
        lsr a                   ; bit0 of high byte -> carry
        bcc _pp_clr8
        lda SPRITE_X_MSB
        ora #%00000001
        sta SPRITE_X_MSB
        bra _pp_y
_pp_clr8:
        lda SPRITE_X_MSB
        and #%11111110
        sta SPRITE_X_MSB
_pp_y:
        jsr pointer_use_tool_cursor
        bcc _pp_y_mouse
        clc
        lda cur_cy
        adc #SPRITE_SCREEN_Y
        bra _pp_yhot

_pp_y_mouse:
        clc
        lda mouse_y
        adc #SPRITE_SCREEN_Y
_pp_yhot:
        sec
        sbc pointer_hot_y
        sta SPRITE0_Y
        rts

; Guide tools draw their full-canvas guide from the snapped/clamped tool cursor.
; Position the sprite from that same cursor so the red crosshair and guide meet.
pointer_use_tool_cursor:
        lda color_pick_active
        bne _putc_no
        lda air_size_active
        bne _putc_no
        jsr tool_in_canvas
        bcc _putc_no
        lda cur_tool
        cmp #TOOL_RECT
        beq _putc_yes
        cmp #TOOL_CIRCLE
        beq _putc_yes
        cmp #TOOL_ELLIPSE
        beq _putc_yes
_putc_no:
        clc
        rts
_putc_yes:
        sec
        rts

;---------------------------------------------------------------------------------------
; pointer_update_shape - UI uses arrow; canvas uses active tool cursor.
;---------------------------------------------------------------------------------------
pointer_update_shape:
        ; Arrow only over VISIBLE chrome. Use the dynamic bounds so that with the
        ; bar/toolbox hidden (F9/F10) the revealed area counts as canvas and the
        ; pointer keeps the tool cursor instead of reverting to the arrow.
        lda mouse_y
        cmp canvas_top          ; above the visible bar (canvas_top=0 when hidden)
        bcc pointer_set_arrow
        lda mouse_x+1           ; right of the visible toolbox (canvas_right grows
        cmp canvas_right+1      ; to SCREEN_W-1 when the toolbox is hidden)
        bcc _pus_canvas
        bne pointer_set_arrow
        lda mouse_x
        cmp canvas_right
        bcc _pus_canvas
        beq _pus_canvas
        bne pointer_set_arrow
_pus_canvas:
        lda color_pick_active
        beq _pus_arrow
        jmp pointer_set_eyedropper
_pus_arrow:
        lda air_size_active
        beq _pus_chk_air
        jmp pointer_set_size
_pus_chk_air:
        lda cur_tool
        cmp #TOOL_FILL
        beq _pus_fill
        cmp #TOOL_RECT
        beq _pus_crosshair
        cmp #TOOL_CIRCLE
        beq _pus_crosshair
        cmp #TOOL_ELLIPSE
        beq _pus_crosshair
        cmp #TOOL_AIRBRUSH
        beq _pus_crosshair
        cmp #TOOL_DFREEHAND
        beq _pus_crosshair
        cmp #TOOL_CFREEHAND
        beq _pus_crosshair
        cmp #TOOL_LINE
        beq _pus_crosshair
        cmp #TOOL_CURVE
        beq _pus_crosshair
        cmp #TOOL_POLYGON
        beq _pus_crosshair
        cmp #TOOL_BRUSHSEL
        bne _pus_plain_arrow
        lda brushsel_poly_mode
        bne _pus_crosshair
        bra _pus_plain_arrow
_pus_fill:
        jmp pointer_set_fill
_pus_crosshair:
        jmp pointer_set_crosshair
_pus_plain_arrow:
        jmp pointer_set_arrow

pointer_set_arrow:
        lda #0
        sta pointer_hot_x
        sta pointer_hot_y
        lda #UI_WHITE           ; normal pointer colour
        sta SPRITE0_COLOR
        lda #<(pointer_shape / 64)
        sta paint_sprite_ptrs
        lda #>(pointer_shape / 64)
        sta paint_sprite_ptrs+1
        rts

pointer_set_eyedropper:
        lda #0
        sta pointer_hot_x
        sta pointer_hot_y
        lda #UI_WHITE
        sta SPRITE0_COLOR
        lda #<(pointer_eyedropper_shape / 64)
        sta paint_sprite_ptrs
        lda #>(pointer_eyedropper_shape / 64)
        sta paint_sprite_ptrs+1
        rts

pointer_set_crosshair:
        lda #6                  ; visual centre aligns with canvas guide pixels
        sta pointer_hot_x
        lda #6
        sta pointer_hot_y
        jsr pointer_crosshair_color
        lda #<(pointer_crosshair_shape / 64)
        sta paint_sprite_ptrs
        lda #>(pointer_crosshair_shape / 64)
        sta paint_sprite_ptrs+1
        rts

pointer_set_fill:
        lda #5                  ; fill point: the X bit in pointer_fill_shape
        sta pointer_hot_x
        lda #11
        sta pointer_hot_y
        jsr pointer_crosshair_color
        lda #<(pointer_fill_shape / 64)
        sta paint_sprite_ptrs
        lda #>(pointer_fill_shape / 64)
        sta paint_sprite_ptrs+1
        rts

pointer_set_size:
        lda #0                  ; SIZE label hangs down/right from the nozzle centre
        sta pointer_hot_x
        sta pointer_hot_y
        lda #UI_WHITE
        sta SPRITE0_COLOR
        lda #<(pointer_size_shape / 64)
        sta paint_sprite_ptrs
        lda #>(pointer_size_shape / 64)
        sta paint_sprite_ptrs+1
        rts

pointer_crosshair_color:
        inc pointer_flash

        lda mouse_x
        sta plot_x
        lda mouse_x+1
        sta plot_x+1
        lda mouse_y
        sta plot_y
        jsr canvas_get_pixel
        cmp #UI_RED             ; red underneath the crosshair hotspot?
        bne _pcc_red

        lda pointer_flash
        and #$08
        beq _pcc_red
        lda #UI_BLACK           ; black phase when red would disappear on red art
        bra _pcc_store
_pcc_red:
        lda #UI_RED             ; normal paint cursor colour: red
_pcc_store:
        sta SPRITE0_COLOR
        rts

;---------------------------------------------------------------------------------------
; Sprite pointer table (2 bytes per sprite; only sprite 0 used) + arrow shape.
; Shape must be 64-byte aligned so (addr/64) is exact.
;---------------------------------------------------------------------------------------
        .align 16               ; VIC-IV relocatable sprite pointer block is 16 bytes
paint_sprite_ptrs:
        .word 0                 ; sprite 0 shape index (set at init)
        .word 0,0,0,0,0,0,0     ; sprites 1..7 (unused)

pointer_hot_x: .byte 0
pointer_hot_y: .byte 0
pointer_x_hi:  .byte 0
pointer_flash: .byte 0

        .align 64
pointer_shape:
        ; Classic top-left arrow cursor (24 wide x 21 tall, 1bpp, hotspot 0,0).
        ; Solid triangle head (rows 0-9) with a diagonal tail (rows 10-16).
        .byte %10000000,%00000000,%00000000   ; X
        .byte %11000000,%00000000,%00000000   ; XX
        .byte %11100000,%00000000,%00000000   ; XXX
        .byte %11110000,%00000000,%00000000   ; XXXX
        .byte %11111000,%00000000,%00000000   ; XXXXX
        .byte %11111100,%00000000,%00000000   ; XXXXXX
        .byte %11111110,%00000000,%00000000   ; XXXXXXX
        .byte %11111111,%00000000,%00000000   ; XXXXXXXX
        .byte %11111111,%10000000,%00000000   ; XXXXXXXXX
        .byte %11111111,%11000000,%00000000   ; XXXXXXXXXX
        .byte %11111000,%00000000,%00000000   ; XXXXX     (notch -> tail begins)
        .byte %11011100,%00000000,%00000000   ; XX.XXX
        .byte %10001110,%00000000,%00000000   ; X...XXX
        .byte %00000111,%00000000,%00000000   ; .....XXX
        .byte %00000011,%10000000,%00000000   ; ......XXX
        .byte %00000001,%10000000,%00000000   ; .......XX
        .byte %00000000,%11000000,%00000000   ; ........XX
        .byte %00000000,%00000000,%00000000
        .byte %00000000,%00000000,%00000000
        .byte %00000000,%00000000,%00000000
        .byte %00000000,%00000000,%00000000
        .byte 0                 ; pad to 64 bytes

        .align 64
pointer_eyedropper_shape:
        ; Eyedropper cursor with the sampling point at the top-left hotspot.
        .byte %11000000,%00000000,%00000000
        .byte %11100000,%00000000,%00000000
        .byte %01110000,%00000000,%00000000
        .byte %00111000,%00000000,%00000000
        .byte %00011100,%00000000,%00000000
        .byte %00001110,%00000000,%00000000
        .byte %00000111,%00000000,%00000000
        .byte %00000011,%10000000,%00000000
        .byte %00000001,%11000000,%00000000
        .byte %00000000,%11100000,%00000000
        .byte %00000000,%01110000,%00000000
        .byte %00000000,%00111000,%00000000
        .byte %00000000,%00011100,%00000000
        .byte %00000000,%00011110,%00000000
        .byte %00000000,%00111111,%00000000
        .byte %00000000,%01111111,%10000000
        .byte %00000000,%01110011,%10000000
        .byte %00000000,%01110011,%10000000
        .byte %00000000,%00111111,%00000000
        .byte %00000000,%00011110,%00000000
        .byte %00000000,%00001100,%00000000
        .byte 0

        .align 64
pointer_crosshair_shape:
        ; Symmetric 15x15 crosshair with a clear centre point.
        .byte %00000001,%00000000,%00000000
        .byte %00000001,%00000000,%00000000
        .byte %00000001,%00000000,%00000000
        .byte %00000001,%00000000,%00000000
        .byte %00000001,%00000000,%00000000
        .byte %00000001,%00000000,%00000000
        .byte %00000001,%00000000,%00000000
        .byte %11111110,%11111110,%00000000
        .byte %00000001,%00000000,%00000000
        .byte %00000001,%00000000,%00000000
        .byte %00000001,%00000000,%00000000
        .byte %00000001,%00000000,%00000000
        .byte %00000001,%00000000,%00000000
        .byte %00000001,%00000000,%00000000
        .byte %00000001,%00000000,%00000000
        .byte %00000000,%00000000,%00000000
        .byte %00000000,%00000000,%00000000
        .byte %00000000,%00000000,%00000000
        .byte %00000000,%00000000,%00000000
        .byte %00000000,%00000000,%00000000
        .byte 0

        .align 64
pointer_fill_shape:
        ; Fill cursor. Hotspot is the bottom point marked by X in the source sketch.
        .byte %00000100,%00000000,%00000000
        .byte %00001110,%00000000,%00000000
        .byte %00011111,%00000000,%00000000
        .byte %00111111,%10000000,%00000000
        .byte %00011111,%00000000,%00000000
        .byte %00001110,%00000000,%00000000
        .byte %00000100,%00000000,%00000000
        .byte %00000100,%00000000,%00000000
        .byte %00010101,%00000000,%00000000
        .byte %00001110,%00000000,%00000000
        .byte %00000100,%00000000,%00000000
        .byte %00011111,%00000000,%00000000
        .byte %00000000,%00000000,%00000000
        .byte %00000000,%00000000,%00000000
        .byte %00000000,%00000000,%00000000
        .byte %00000000,%00000000,%00000000
        .byte %00000000,%00000000,%00000000
        .byte %00000000,%00000000,%00000000
        .byte %00000000,%00000000,%00000000
        .byte %00000000,%00000000,%00000000
        .byte %00000000,%00000000,%00000000
        .byte 0

        .align 64
pointer_size_shape:
        ; Vertical SIZE label. The solid nozzle circle is drawn as a temporary canvas
        ; overlay; this sprite supplies the label below the cursor.
        .byte %00000000,%00000000,%00000000
        .byte %00000000,%00000000,%00000000
        .byte %00000000,%00000000,%00000000
        .byte %00000000,%00000000,%00000000
        .byte %00011100,%00000000,%00000000
        .byte %00100000,%00000000,%00000000
        .byte %00011000,%00000000,%00000000
        .byte %00000100,%00000000,%00000000
        .byte %00111000,%00000000,%00000000
        .byte %00011100,%00000000,%00000000
        .byte %00001000,%00000000,%00000000
        .byte %00001000,%00000000,%00000000
        .byte %00001000,%00000000,%00000000
        .byte %00011100,%00000000,%00000000
        .byte %00111100,%00000000,%00000000
        .byte %00000100,%00000000,%00000000
        .byte %00001000,%00000000,%00000000
        .byte %00010000,%00000000,%00000000
        .byte %00111100,%00000000,%00000000
        .byte %00111100,%00000000,%00000000
        .byte %00100000,%00000000,%00000000
        .byte 0
