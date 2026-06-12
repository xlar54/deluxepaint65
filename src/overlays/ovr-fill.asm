;=======================================================================================
; Fill Type requester overlay.
;
; Boot-loaded to Attic, DMA'd into OVR_WINDOW_ADDR ($A000), then entered at the first
; byte. The requester state lives in resident paint/state.asm so tools can keep using it
; after this overlay is gone.
;=======================================================================================

        .cpu "45gs02"
        .include "../../target/main.lbl"

        * = OVR_WINDOW_ADDR

FILLREQ_X        = 40
FILLREQ_Y        = 22
FILLREQ_W        = 232
FILLREQ_H        = 174

FILLREQ_MODE_X   = FILLREQ_X + 12
FILLREQ_MODE_TX  = FILLREQ_X + 24
FILLREQ_MODE_Y   = FILLREQ_Y + 21
FILLREQ_MODE_H   = 12

FILLREQ_WRAP_X   = FILLREQ_X + 196
FILLREQ_WRAP_Y   = FILLREQ_Y + 7
FILLREQ_RANGE_X  = FILLREQ_X + 10
FILLREQ_RANGE_Y  = FILLREQ_Y + 106
FILLREQ_RANGE_W  = 124
FILLREQ_RANGE_H  = 36
FILLREQ_GBTN_X   = FILLREQ_X + 134
FILLREQ_GBTN_Y   = FILLREQ_Y + 106
FILLREQ_GBTN_W   = 22
FILLREQ_GBTN_H   = 12

FILLREQ_DITH_X   = FILLREQ_X + 76
FILLREQ_DITH_Y   = FILLREQ_Y + 146
FILLREQ_RAND_X   = FILLREQ_X + 76
FILLREQ_RAND_Y   = FILLREQ_Y + 158

FILLREQ_CAN_X    = FILLREQ_X + 92
FILLREQ_CAN_Y    = FILLREQ_Y + 140
FILLREQ_CAN_W    = 64
FILLREQ_CAN_H    = 12
FILLREQ_OK_X     = FILLREQ_X + 174
FILLREQ_OK_Y     = FILLREQ_Y + 140
FILLREQ_OK_W     = 40
FILLREQ_OK_H     = 12

FILLREQ_TEXTC .macro str, x, y, col
        lda #<\str
        sta $FA
        lda #>\str
        sta $FB
        lda #<(\x)
        sta modal_text_x
        lda #>(\x)
        sta modal_text_x+1
        lda #\y
        sta modal_text_y
        lda #\col
        sta modal_text_col
        jsr modal_draw_text_zp
.endmacro

FILLREQ_TEXT .macro str, x, y
        #FILLREQ_TEXTC \str, \x, \y, 0
.endmacro

FILLREQ_RECT .macro x, y, w, h, col
        lda #<(\x)
        sta modal_x
        lda #>(\x)
        sta modal_x+1
        lda #\y
        sta modal_y
        lda #<(\w)
        sta modal_w
        lda #>(\w)
        sta modal_w+1
        lda #\h
        sta modal_h
        lda #\col
        sta modal_col
        jsr modal_rect
.endmacro

FILLREQ_BOX .macro x, y, w, h, face
        lda #<(\x)
        sta modal_x
        lda #>(\x)
        sta modal_x+1
        lda #\y
        sta modal_y
        lda #<(\w)
        sta modal_w
        lda #>(\w)
        sta modal_w+1
        lda #\h
        sta modal_h
        lda #\face
        sta modal_face_col
        lda #BTN_LIGHT
        sta modal_light_col
        lda #0
        sta modal_dark_col
        jsr modal_bevel_box
.endmacro

FILLREQ_HIT .macro x, y, w, h
        lda #\x
        sta fillreq_hit_x
        lda #\y
        sta fillreq_hit_y
        lda #\w
        sta fillreq_hit_w
        lda #\h
        sta fillreq_hit_h
        jsr fillreq_hit_box
.endmacro

;---------------------------------------------------------------------------------------
; Entry
;---------------------------------------------------------------------------------------
ovr_filltype_main:
        lda #0
        sta clip_enable

        lda fill_type_mode
        sta fillreq_work_mode
        lda fill_type_wrap
        sta fillreq_work_wrap
        lda fill_type_random
        sta fillreq_work_random
        lda fill_type_dither
        sta fillreq_work_dither
        lda fill_type_grad
        sta fillreq_work_grad

        jsr fillreq_set_outer
        jsr modal_save_under
        jsr fillreq_draw_dialog

fillreq_loop:
        jsr mouse_poll
        jsr pointer_position
        jsr wait_raster

        lda KEY_ASCII
        beq fillreq_mouse
        cmp #$1B                ; ESC
        beq fillreq_close_key
        cmp #$0D                ; RETURN
        beq fillreq_accept_key
        bra fillreq_mouse
fillreq_accept_key:
        lda #0
        sta KEY_ASCII
        bra fillreq_accept
fillreq_close_key:
        lda #0
        sta KEY_ASCII
        bra fillreq_close

fillreq_mouse:
        lda mouse_left_click
        beq fillreq_loop

        #FILLREQ_HIT FILLREQ_OK_X, FILLREQ_OK_Y, FILLREQ_OK_W, FILLREQ_OK_H
        bcs fillreq_accept
        #FILLREQ_HIT FILLREQ_CAN_X, FILLREQ_CAN_Y, FILLREQ_CAN_W, FILLREQ_CAN_H
        bcs fillreq_close

        #FILLREQ_HIT FILLREQ_WRAP_X, FILLREQ_WRAP_Y, 8, 8
        bcc fillreq_try_dither
        lda fillreq_work_wrap
        eor #1
        sta fillreq_work_wrap
        jsr fillreq_refresh_marks
        bra fillreq_loop

fillreq_try_dither:
        #FILLREQ_HIT FILLREQ_DITH_X, FILLREQ_DITH_Y, 8, 8
        bcc fillreq_try_random
        lda fillreq_work_dither
        eor #1
        sta fillreq_work_dither
        jsr fillreq_refresh_marks
        bra fillreq_loop

fillreq_try_random:
        #FILLREQ_HIT FILLREQ_RAND_X, FILLREQ_RAND_Y, 8, 8
        bcc fillreq_try_modes
        lda fillreq_work_random
        eor #1
        sta fillreq_work_random
        jsr fillreq_refresh_marks
        bra fillreq_loop

fillreq_try_modes:
        jsr fillreq_hit_mode
        bcc fillreq_try_grad
        sta fillreq_work_mode
        jsr fillreq_refresh_marks
        bra fillreq_loop

fillreq_try_grad:
        jsr fillreq_hit_grad
        bcc fillreq_loop
        sta fillreq_work_grad
        jsr fillreq_refresh_marks
        bra fillreq_loop

fillreq_accept:
        lda fillreq_work_mode
        sta fill_type_mode
        lda fillreq_work_wrap
        sta fill_type_wrap
        lda fillreq_work_random
        sta fill_type_random
        lda fillreq_work_dither
        sta fill_type_dither
        lda fillreq_work_grad
        sta fill_type_grad
        lda #0                  ; gradient drawing is enabled later by the paint engine
        sta gf_mode

fillreq_close:
        jsr fillreq_set_outer
        jsr modal_restore_under
        jsr modal_wait_left_release
        rts

;---------------------------------------------------------------------------------------
; Drawing
;---------------------------------------------------------------------------------------
fillreq_set_outer:
        lda #<FILLREQ_X
        sta modal_x
        lda #>FILLREQ_X
        sta modal_x+1
        lda #FILLREQ_Y
        sta modal_y
        lda #<FILLREQ_W
        sta modal_w
        lda #>FILLREQ_W
        sta modal_w+1
        lda #FILLREQ_H
        sta modal_h
        rts

fillreq_draw_dialog:
        jsr fillreq_set_outer
        lda #BTN_FACE
        sta modal_face_col
        lda #BTN_LIGHT
        sta modal_light_col
        lda #0
        sta modal_dark_col
        jsr modal_bevel_box

        #FILLREQ_TEXT fillreq_title, FILLREQ_X + 8, FILLREQ_Y + 7
        #FILLREQ_TEXT fillreq_wrap, FILLREQ_X + 154, FILLREQ_Y + 7
        jsr fillreq_draw_wrap_box

        jsr fillreq_draw_modes
        jsr fillreq_draw_range
        jsr fillreq_draw_toggles
        jsr fillreq_draw_buttons
        rts

fillreq_refresh_marks:
        jsr fillreq_draw_wrap_box
        jsr fillreq_draw_mode_marks
        jsr fillreq_draw_grad_buttons
        jsr fillreq_draw_toggle_boxes
        rts

fillreq_draw_wrap_box:
        #FILLREQ_BOX FILLREQ_WRAP_X, FILLREQ_WRAP_Y, 8, 8, 2
        lda fillreq_work_wrap
        beq fillreq_no_wrap_mark
        #FILLREQ_TEXT fillreq_xmark, FILLREQ_WRAP_X, FILLREQ_WRAP_Y
fillreq_no_wrap_mark:
        rts

fillreq_draw_modes:
        #FILLREQ_TEXT fillreq_solid, FILLREQ_MODE_TX, FILLREQ_MODE_Y
        #FILLREQ_TEXT fillreq_brush, FILLREQ_MODE_TX, FILLREQ_MODE_Y + FILLREQ_MODE_H
        #FILLREQ_TEXT fillreq_persp, FILLREQ_MODE_TX, FILLREQ_MODE_Y + FILLREQ_MODE_H * 2
        #FILLREQ_TEXT fillreq_pattern, FILLREQ_MODE_TX, FILLREQ_MODE_Y + FILLREQ_MODE_H * 3
        #FILLREQ_TEXT fillreq_frombrush, FILLREQ_MODE_TX, FILLREQ_MODE_Y + FILLREQ_MODE_H * 4
        jmp fillreq_draw_mode_marks

fillreq_draw_mode_marks:
        #FILLREQ_BOX FILLREQ_MODE_X, FILLREQ_MODE_Y, 8, 8, 2
        #FILLREQ_BOX FILLREQ_MODE_X, FILLREQ_MODE_Y + FILLREQ_MODE_H, 8, 8, 2
        #FILLREQ_BOX FILLREQ_MODE_X, FILLREQ_MODE_Y + FILLREQ_MODE_H * 2, 8, 8, 2
        #FILLREQ_BOX FILLREQ_MODE_X, FILLREQ_MODE_Y + FILLREQ_MODE_H * 3, 8, 8, 2
        #FILLREQ_BOX FILLREQ_MODE_X, FILLREQ_MODE_Y + FILLREQ_MODE_H * 4, 8, 8, 2

        lda fillreq_work_mode
        cmp #FILL_TYPE_SOLID
        bne fillreq_mark_brush
        #FILLREQ_TEXT fillreq_xmark, FILLREQ_MODE_X, FILLREQ_MODE_Y
        rts
fillreq_mark_brush:
        cmp #FILL_TYPE_BRUSH
        bne fillreq_mark_persp
        #FILLREQ_TEXT fillreq_xmark, FILLREQ_MODE_X, FILLREQ_MODE_Y + FILLREQ_MODE_H
        rts
fillreq_mark_persp:
        cmp #FILL_TYPE_PERSPECT
        bne fillreq_mark_pattern
        #FILLREQ_TEXT fillreq_xmark, FILLREQ_MODE_X, FILLREQ_MODE_Y + FILLREQ_MODE_H * 2
        rts
fillreq_mark_pattern:
        cmp #FILL_TYPE_PATTERN
        bne fillreq_mark_from
        #FILLREQ_TEXT fillreq_xmark, FILLREQ_MODE_X, FILLREQ_MODE_Y + FILLREQ_MODE_H * 3
        rts
fillreq_mark_from:
        #FILLREQ_TEXT fillreq_xmark, FILLREQ_MODE_X, FILLREQ_MODE_Y + FILLREQ_MODE_H * 4
        rts

fillreq_draw_range:
        #FILLREQ_BOX FILLREQ_RANGE_X, FILLREQ_RANGE_Y, FILLREQ_RANGE_W, FILLREQ_RANGE_H, 2
        #FILLREQ_TEXT fillreq_range, FILLREQ_RANGE_X + 5, FILLREQ_RANGE_Y + 5

        #FILLREQ_RECT FILLREQ_RANGE_X + 48, FILLREQ_RANGE_Y + 18, 9, 8, 4
        #FILLREQ_RECT FILLREQ_RANGE_X + 57, FILLREQ_RANGE_Y + 18, 9, 8, 5
        #FILLREQ_RECT FILLREQ_RANGE_X + 66, FILLREQ_RANGE_Y + 18, 9, 8, 6
        #FILLREQ_RECT FILLREQ_RANGE_X + 75, FILLREQ_RANGE_Y + 18, 9, 8, 7
        #FILLREQ_RECT FILLREQ_RANGE_X + 84, FILLREQ_RANGE_Y + 18, 9, 8, 8
        #FILLREQ_RECT FILLREQ_RANGE_X + 93, FILLREQ_RANGE_Y + 18, 9, 8, 10
        #FILLREQ_RECT FILLREQ_RANGE_X + 102, FILLREQ_RANGE_Y + 18, 9, 8, 13
        #FILLREQ_RECT FILLREQ_RANGE_X + 111, FILLREQ_RANGE_Y + 18, 9, 8, 4

        jsr fillreq_draw_grad_buttons
        rts

fillreq_draw_grad_buttons:
        jsr fillreq_draw_grad_h
        jsr fillreq_draw_grad_v
        jsr fillreq_draw_grad_ln
        jsr fillreq_draw_grad_sh
        jsr fillreq_draw_grad_cir
        jsr fillreq_draw_grad_con
        rts

fillreq_draw_grad_h:
        #FILLREQ_BOX FILLREQ_GBTN_X, FILLREQ_GBTN_Y, FILLREQ_GBTN_W, FILLREQ_GBTN_H, 2
        #FILLREQ_TEXT fillreq_lbl_h, FILLREQ_GBTN_X + 7, FILLREQ_GBTN_Y + 2
        lda fillreq_work_grad
        cmp #FILL_GRAD_H
        bne fillreq_grad_h_done
        #FILLREQ_TEXT fillreq_xmark, FILLREQ_GBTN_X, FILLREQ_GBTN_Y + 2
fillreq_grad_h_done:
        rts

fillreq_draw_grad_v:
        #FILLREQ_BOX FILLREQ_GBTN_X + 26, FILLREQ_GBTN_Y, FILLREQ_GBTN_W, FILLREQ_GBTN_H, 2
        #FILLREQ_TEXT fillreq_lbl_v, FILLREQ_GBTN_X + 33, FILLREQ_GBTN_Y + 2
        lda fillreq_work_grad
        cmp #FILL_GRAD_V
        bne fillreq_grad_v_done
        #FILLREQ_TEXT fillreq_xmark, FILLREQ_GBTN_X + 26, FILLREQ_GBTN_Y + 2
fillreq_grad_v_done:
        rts

fillreq_draw_grad_ln:
        #FILLREQ_BOX FILLREQ_GBTN_X + 52, FILLREQ_GBTN_Y, FILLREQ_GBTN_W, FILLREQ_GBTN_H, 2
        #FILLREQ_TEXT fillreq_lbl_ln, FILLREQ_GBTN_X + 55, FILLREQ_GBTN_Y + 2
        lda fillreq_work_grad
        cmp #FILL_GRAD_LINE
        bne fillreq_grad_ln_done
        #FILLREQ_TEXT fillreq_xmark, FILLREQ_GBTN_X + 52, FILLREQ_GBTN_Y + 2
fillreq_grad_ln_done:
        rts

fillreq_draw_grad_sh:
        #FILLREQ_BOX FILLREQ_GBTN_X, FILLREQ_GBTN_Y + 14, FILLREQ_GBTN_W, FILLREQ_GBTN_H, 2
        #FILLREQ_TEXT fillreq_lbl_sh, FILLREQ_GBTN_X + 3, FILLREQ_GBTN_Y + 16
        lda fillreq_work_grad
        cmp #FILL_GRAD_SHAPE
        bne fillreq_grad_sh_done
        #FILLREQ_TEXT fillreq_xmark, FILLREQ_GBTN_X, FILLREQ_GBTN_Y + 16
fillreq_grad_sh_done:
        rts

fillreq_draw_grad_cir:
        #FILLREQ_BOX FILLREQ_GBTN_X + 26, FILLREQ_GBTN_Y + 14, FILLREQ_GBTN_W, FILLREQ_GBTN_H, 2
        #FILLREQ_TEXT fillreq_lbl_cir, FILLREQ_GBTN_X + 27, FILLREQ_GBTN_Y + 16
        lda fillreq_work_grad
        cmp #FILL_GRAD_CIR
        bne fillreq_grad_cir_done
        #FILLREQ_TEXT fillreq_xmark, FILLREQ_GBTN_X + 26, FILLREQ_GBTN_Y + 16
fillreq_grad_cir_done:
        rts

fillreq_draw_grad_con:
        #FILLREQ_BOX FILLREQ_GBTN_X + 52, FILLREQ_GBTN_Y + 14, FILLREQ_GBTN_W, FILLREQ_GBTN_H, 2
        #FILLREQ_TEXT fillreq_lbl_con, FILLREQ_GBTN_X + 53, FILLREQ_GBTN_Y + 16
        lda fillreq_work_grad
        cmp #FILL_GRAD_CON
        bne fillreq_grad_con_done
        #FILLREQ_TEXT fillreq_xmark, FILLREQ_GBTN_X + 52, FILLREQ_GBTN_Y + 16
fillreq_grad_con_done:
        rts

fillreq_draw_toggles:
        #FILLREQ_TEXT fillreq_dither, FILLREQ_X + 12, FILLREQ_Y + 146
        #FILLREQ_TEXT fillreq_random, FILLREQ_X + 12, FILLREQ_Y + 158

fillreq_draw_toggle_boxes:
        #FILLREQ_BOX FILLREQ_DITH_X, FILLREQ_DITH_Y, 8, 8, 2
        lda fillreq_work_dither
        beq fillreq_no_dither
        #FILLREQ_TEXT fillreq_xmark, FILLREQ_DITH_X, FILLREQ_DITH_Y
fillreq_no_dither:
        #FILLREQ_BOX FILLREQ_RAND_X, FILLREQ_RAND_Y, 8, 8, 2
        lda fillreq_work_random
        beq fillreq_no_random
        #FILLREQ_TEXT fillreq_xmark, FILLREQ_RAND_X, FILLREQ_RAND_Y
fillreq_no_random:
        rts

fillreq_draw_buttons:
        #FILLREQ_BOX FILLREQ_CAN_X, FILLREQ_CAN_Y, FILLREQ_CAN_W, FILLREQ_CAN_H, 2
        #FILLREQ_TEXT fillreq_cancel, FILLREQ_CAN_X + 7, FILLREQ_CAN_Y + 2
        #FILLREQ_BOX FILLREQ_OK_X, FILLREQ_OK_Y, FILLREQ_OK_W, FILLREQ_OK_H, 2
        #FILLREQ_TEXT fillreq_ok, FILLREQ_OK_X + 11, FILLREQ_OK_Y + 2
        rts

;---------------------------------------------------------------------------------------
; Hit tests
;---------------------------------------------------------------------------------------
fillreq_hit_box:
        lda mouse_x+1
        bne fillreq_hit_no
        lda mouse_x
        cmp fillreq_hit_x
        bcc fillreq_hit_no
        lda fillreq_hit_x
        clc
        adc fillreq_hit_w
        sta fillreq_hit_end
        lda mouse_x
        cmp fillreq_hit_end
        bcs fillreq_hit_no
        lda mouse_y
        cmp fillreq_hit_y
        bcc fillreq_hit_no
        lda fillreq_hit_y
        clc
        adc fillreq_hit_h
        sta fillreq_hit_end
        lda mouse_y
        cmp fillreq_hit_end
        bcs fillreq_hit_no
        sec
        rts
fillreq_hit_no:
        clc
        rts

fillreq_hit_mode:
        lda mouse_x+1
        bne fillreq_mode_no
        lda mouse_x
        cmp #FILLREQ_MODE_X
        bcc fillreq_mode_no
        cmp #FILLREQ_MODE_X + 112
        bcs fillreq_mode_no
        lda mouse_y
        cmp #FILLREQ_MODE_Y
        bcc fillreq_mode_no
        cmp #FILLREQ_MODE_Y + FILLREQ_MODE_H * 5
        bcs fillreq_mode_no
        sec
        sbc #FILLREQ_MODE_Y
        ldx #0
fillreq_mode_div:
        cmp #FILLREQ_MODE_H
        bcc fillreq_mode_got
        sec
        sbc #FILLREQ_MODE_H
        inx
        bra fillreq_mode_div
fillreq_mode_got:
        lda fillreq_mode_values,x
        sec
        rts
fillreq_mode_no:
        clc
        rts

fillreq_hit_grad:
        #FILLREQ_HIT FILLREQ_GBTN_X, FILLREQ_GBTN_Y, FILLREQ_GBTN_W, FILLREQ_GBTN_H
        bcc fillreq_grad_try_v
        lda #FILL_GRAD_H
        sec
        rts
fillreq_grad_try_v:
        #FILLREQ_HIT FILLREQ_GBTN_X + 26, FILLREQ_GBTN_Y, FILLREQ_GBTN_W, FILLREQ_GBTN_H
        bcc fillreq_grad_try_ln
        lda #FILL_GRAD_V
        sec
        rts
fillreq_grad_try_ln:
        #FILLREQ_HIT FILLREQ_GBTN_X + 52, FILLREQ_GBTN_Y, FILLREQ_GBTN_W, FILLREQ_GBTN_H
        bcc fillreq_grad_try_sh
        lda #FILL_GRAD_LINE
        sec
        rts
fillreq_grad_try_sh:
        #FILLREQ_HIT FILLREQ_GBTN_X, FILLREQ_GBTN_Y + 14, FILLREQ_GBTN_W, FILLREQ_GBTN_H
        bcc fillreq_grad_try_cir
        lda #FILL_GRAD_SHAPE
        sec
        rts
fillreq_grad_try_cir:
        #FILLREQ_HIT FILLREQ_GBTN_X + 26, FILLREQ_GBTN_Y + 14, FILLREQ_GBTN_W, FILLREQ_GBTN_H
        bcc fillreq_grad_try_con
        lda #FILL_GRAD_CIR
        sec
        rts
fillreq_grad_try_con:
        #FILLREQ_HIT FILLREQ_GBTN_X + 52, FILLREQ_GBTN_Y + 14, FILLREQ_GBTN_W, FILLREQ_GBTN_H
        bcc fillreq_grad_no
        lda #FILL_GRAD_CON
        sec
        rts
fillreq_grad_no:
        clc
        rts

;---------------------------------------------------------------------------------------
; Strings/state
;---------------------------------------------------------------------------------------
fillreq_title:     .text "Fill Type", 0
fillreq_wrap:      .text "Wrap", 0
fillreq_solid:     .text "Solid", 0
fillreq_brush:     .text "Brush", 0
fillreq_persp:     .text "Perspective", 0
fillreq_pattern:   .text "Pattern", 0
fillreq_frombrush: .text "From brush", 0
fillreq_range:     .text "Range:", 0
fillreq_dither:    .text "Dither:", 0
fillreq_random:    .text "Random", 0
fillreq_cancel:    .text "Cancel", 0
fillreq_ok:        .text "OK", 0
fillreq_xmark:     .text "X", 0
fillreq_lbl_h:     .text "H", 0
fillreq_lbl_v:     .text "V", 0
fillreq_lbl_ln:    .text "Ln", 0
fillreq_lbl_sh:    .text "Sh", 0
fillreq_lbl_cir:   .text "Cir", 0
fillreq_lbl_con:   .text "Con", 0

fillreq_mode_values:
        .byte FILL_TYPE_SOLID
        .byte FILL_TYPE_BRUSH
        .byte FILL_TYPE_PERSPECT
        .byte FILL_TYPE_PATTERN
        .byte FILL_TYPE_FROMBRUSH

fillreq_work_mode:   .byte 0
fillreq_work_wrap:   .byte 0
fillreq_work_random: .byte 0
fillreq_work_dither: .byte 0
fillreq_work_grad:   .byte 0
fillreq_hit_x:       .byte 0
fillreq_hit_y:       .byte 0
fillreq_hit_w:       .byte 0
fillreq_hit_h:       .byte 0
fillreq_hit_end:     .byte 0

        .cerror * > OVR_WINDOW_ADDR + OVR_WINDOW_SIZE, "fill type overlay exceeds OVR_WINDOW_SIZE"
        .fill OVR_WINDOW_ADDR + OVR_WINDOW_SIZE - *, 0
