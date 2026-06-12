;=======================================================================================
; Spacing requester overlay.
;
; Right-clicking Straight Line, Curve, and unfilled shape tools opens this requester.
; It controls how the brush is stamped along line/outline paths.
;=======================================================================================

        .cpu "45gs02"
        .include "../../target/main.lbl"

        * = OVR_WINDOW_ADDR

SREQ_X        = 52
SREQ_Y        = 42
SREQ_W        = 216
SREQ_H        = 118
SREQ_ROW0_Y   = SREQ_Y + 24
SREQ_ROW1_Y   = SREQ_ROW0_Y + 12
SREQ_ROW2_Y   = SREQ_ROW1_Y + 12
SREQ_ROW3_Y   = SREQ_ROW2_Y + 12
SREQ_ROW_H    = 10
SREQ_MARK_X   = SREQ_X + 12
SREQ_LABEL_X  = SREQ_X + 38
SREQ_VALUE_X  = SREQ_X + 136
SREQ_VALUE_W  = 32
SREQ_BTN_Y    = SREQ_Y + 96
SREQ_CANCEL_X = SREQ_X + 28
SREQ_OK_X     = SREQ_X + 148
SREQ_BTN_W    = 48
SREQ_BTN_H    = 12

SREQ_TEXT .macro str, x, y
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
        lda #0
        sta modal_text_col
        jsr modal_draw_text_zp
.endmacro

SREQ_BOX .macro x, y, w, h, face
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

SREQ_HIT .macro x, y, w, h
        lda #\x
        sta sp_hit_x
        lda #\y
        sta sp_hit_y
        lda #\w
        sta sp_hit_w
        lda #\h
        sta sp_hit_h
        jsr sp_hit_box
.endmacro

;---------------------------------------------------------------------------------------
; Entry
;---------------------------------------------------------------------------------------
ovr_spacing_main:
        lda #0
        sta clip_enable

        jsr sp_load_temp
        jsr sp_set_outer
        jsr modal_save_under
        jsr sp_draw_all

sp_loop:
        jsr mouse_poll
        jsr pointer_position
        jsr wait_raster

        lda KEY_ASCII
        beq sp_mouse
        cmp #$1B                ; ESC = cancel
        beq sp_cancel_key
        cmp #$0D                ; RETURN = OK
        beq sp_ok_key
        bra sp_mouse
sp_cancel_key:
        lda #0
        sta KEY_ASCII
        bra sp_close
sp_ok_key:
        lda #0
        sta KEY_ASCII
        jsr sp_commit
        bra sp_close

sp_mouse:
        lda mouse_left_click
        beq sp_loop

        #SREQ_HIT SREQ_OK_X, SREQ_BTN_Y, SREQ_BTN_W, SREQ_BTN_H
        bcc _sp_chk_cancel
        jsr sp_commit
        bra sp_close
_sp_chk_cancel:
        #SREQ_HIT SREQ_CANCEL_X, SREQ_BTN_Y, SREQ_BTN_W, SREQ_BTN_H
        bcs sp_close

        jsr sp_hit_rows
        bcc sp_loop
        jsr sp_draw_all
        bra sp_loop

sp_close:
        jsr sp_set_outer
        jsr modal_restore_under
        jsr modal_wait_left_release
        rts

sp_load_temp:
        lda spacing_mode
        sta sp_mode_tmp
        lda spacing_idx
        sta sp_every_idx_tmp
        lda spacing_total_idx
        sta sp_total_idx_tmp
        lda spacing_air_idx
        sta sp_air_idx_tmp
        rts

sp_commit:
        lda sp_mode_tmp
        sta spacing_mode
        lda sp_every_idx_tmp
        sta spacing_idx
        tax
        lda sp_every_values,x
        sta spacing_every
        lda sp_total_idx_tmp
        sta spacing_total_idx
        tax
        lda sp_total_values,x
        sta spacing_total
        lda sp_air_idx_tmp
        sta spacing_air_idx
        tax
        lda sp_air_values,x
        sta spacing_air_count
        rts

sp_set_outer:
        lda #<SREQ_X
        sta modal_x
        lda #>SREQ_X
        sta modal_x+1
        lda #SREQ_Y
        sta modal_y
        lda #<SREQ_W
        sta modal_w
        lda #>SREQ_W
        sta modal_w+1
        lda #SREQ_H
        sta modal_h
        rts

sp_draw_all:
        #SREQ_BOX SREQ_X, SREQ_Y, SREQ_W, SREQ_H, 2
        #SREQ_TEXT sp_title, SREQ_X + 78, SREQ_Y + 8
        jsr sp_draw_options
        #SREQ_BOX SREQ_CANCEL_X, SREQ_BTN_Y, SREQ_BTN_W, SREQ_BTN_H, 2
        #SREQ_TEXT sp_cancel, SREQ_CANCEL_X + 5, SREQ_BTN_Y + 2
        #SREQ_BOX SREQ_OK_X, SREQ_BTN_Y, SREQ_BTN_W, SREQ_BTN_H, 2
        #SREQ_TEXT sp_ok, SREQ_OK_X + 16, SREQ_BTN_Y + 2
        rts

sp_draw_options:
        lda sp_mode_tmp
        cmp #SPACING_MODE_NTOTAL
        bne _sdo_nt_unsel
        #SREQ_TEXT sp_selected, SREQ_MARK_X, SREQ_ROW0_Y
        bra _sdo_nt_label
_sdo_nt_unsel:
        #SREQ_TEXT sp_unselected, SREQ_MARK_X, SREQ_ROW0_Y
_sdo_nt_label:
        #SREQ_TEXT sp_ntotal, SREQ_LABEL_X, SREQ_ROW0_Y
        #SREQ_BOX SREQ_VALUE_X, SREQ_ROW0_Y - 1, SREQ_VALUE_W, SREQ_ROW_H, 2
        jsr sp_draw_total_value

        lda sp_mode_tmp
        cmp #SPACING_MODE_EVERY
        bne _sdo_ev_unsel
        #SREQ_TEXT sp_selected, SREQ_MARK_X, SREQ_ROW1_Y
        bra _sdo_ev_label
_sdo_ev_unsel:
        #SREQ_TEXT sp_unselected, SREQ_MARK_X, SREQ_ROW1_Y
_sdo_ev_label:
        #SREQ_TEXT sp_every, SREQ_LABEL_X, SREQ_ROW1_Y
        #SREQ_BOX SREQ_VALUE_X, SREQ_ROW1_Y - 1, SREQ_VALUE_W, SREQ_ROW_H, 2
        jsr sp_draw_every_value

        lda sp_mode_tmp
        cmp #SPACING_MODE_AIR
        bne _sdo_air_unsel
        #SREQ_TEXT sp_selected, SREQ_MARK_X, SREQ_ROW2_Y
        bra _sdo_air_label
_sdo_air_unsel:
        #SREQ_TEXT sp_unselected, SREQ_MARK_X, SREQ_ROW2_Y
_sdo_air_label:
        #SREQ_TEXT sp_airbrush, SREQ_LABEL_X, SREQ_ROW2_Y
        #SREQ_BOX SREQ_VALUE_X, SREQ_ROW2_Y - 1, SREQ_VALUE_W, SREQ_ROW_H, 2
        jsr sp_draw_air_value

        lda sp_mode_tmp
        cmp #SPACING_MODE_CONT
        bne _sdo_co_unsel
        #SREQ_TEXT sp_selected, SREQ_MARK_X, SREQ_ROW3_Y
        bra _sdo_co_label
_sdo_co_unsel:
        #SREQ_TEXT sp_unselected, SREQ_MARK_X, SREQ_ROW3_Y
_sdo_co_label:
        #SREQ_TEXT sp_continuous, SREQ_LABEL_X, SREQ_ROW3_Y
        rts

sp_draw_total_value:
        lda #SREQ_ROW0_Y + 1
        sta sp_value_y
        ldx sp_total_idx_tmp
        lda sp_total_str_lo,x
        sta $FA
        lda sp_total_str_hi,x
        bra sp_draw_value_zp

sp_draw_every_value:
        lda #SREQ_ROW1_Y + 1
        sta sp_value_y
        ldx sp_every_idx_tmp
        lda sp_every_str_lo,x
        sta $FA
        lda sp_every_str_hi,x
        bra sp_draw_value_zp

sp_draw_air_value:
        lda #SREQ_ROW2_Y + 1
        sta sp_value_y
        ldx sp_air_idx_tmp
        lda sp_air_str_lo,x
        sta $FA
        lda sp_air_str_hi,x

sp_draw_value_zp:
        sta $FB
        lda #<(SREQ_VALUE_X + 8)
        sta modal_text_x
        lda #>(SREQ_VALUE_X + 8)
        sta modal_text_x+1
        lda sp_value_y
        sta modal_text_y
        lda #0
        sta modal_text_col
        jmp modal_draw_text_zp

; The value-drawing callers set the y by falling through via tiny wrappers.
sp_value_y: .byte SREQ_ROW0_Y + 1

;---------------------------------------------------------------------------------------
; Mouse hit handling
;---------------------------------------------------------------------------------------
sp_hit_rows:
        lda mouse_y
        cmp #SREQ_ROW0_Y
        bcc _shr_no
        cmp #(SREQ_ROW0_Y + SREQ_ROW_H)
        bcs _shr_row1
        lda #SPACING_MODE_NTOTAL
        sta sp_mode_tmp
        lda #SREQ_ROW0_Y + 1
        sta sp_value_y
        jsr sp_hit_value_box
        bcc _shr_yes
        inc sp_total_idx_tmp
        lda sp_total_idx_tmp
        cmp #6
        bcc _shr_yes
        lda #0
        sta sp_total_idx_tmp
        bra _shr_yes

_shr_row1:
        cmp #SREQ_ROW1_Y
        bcc _shr_no
        cmp #(SREQ_ROW1_Y + SREQ_ROW_H)
        bcs _shr_row2
        lda #SPACING_MODE_EVERY
        sta sp_mode_tmp
        lda #SREQ_ROW1_Y + 1
        sta sp_value_y
        jsr sp_hit_value_box
        bcc _shr_yes
        inc sp_every_idx_tmp
        lda sp_every_idx_tmp
        cmp #4
        bcc _shr_yes
        lda #0
        sta sp_every_idx_tmp
        bra _shr_yes

_shr_row2:
        cmp #SREQ_ROW2_Y
        bcc _shr_no
        cmp #(SREQ_ROW2_Y + SREQ_ROW_H)
        bcs _shr_row3
        lda #SPACING_MODE_AIR
        sta sp_mode_tmp
        lda #SREQ_ROW2_Y + 1
        sta sp_value_y
        jsr sp_hit_value_box
        bcc _shr_yes
        inc sp_air_idx_tmp
        lda sp_air_idx_tmp
        cmp #4
        bcc _shr_yes
        lda #0
        sta sp_air_idx_tmp
        bra _shr_yes

_shr_row3:
        cmp #SREQ_ROW3_Y
        bcc _shr_no
        cmp #(SREQ_ROW3_Y + SREQ_ROW_H)
        bcs _shr_no
        lda #SPACING_MODE_CONT
        sta sp_mode_tmp
_shr_yes:
        sec
        rts
_shr_no:
        clc
        rts

sp_hit_value_box:
        lda mouse_x+1
        bne _shv_no
        lda mouse_x
        cmp #SREQ_VALUE_X
        bcc _shv_no
        cmp #(SREQ_VALUE_X + SREQ_VALUE_W)
        bcs _shv_no
        sec
        rts
_shv_no:
        clc
        rts

sp_hit_box:
        lda mouse_x+1
        bne _shb_no
        lda mouse_x
        cmp sp_hit_x
        bcc _shb_no
        lda sp_hit_x
        clc
        adc sp_hit_w
        sta sp_hit_end
        lda mouse_x
        cmp sp_hit_end
        bcs _shb_no
        lda mouse_y
        cmp sp_hit_y
        bcc _shb_no
        lda sp_hit_y
        clc
        adc sp_hit_h
        sta sp_hit_end
        lda mouse_y
        cmp sp_hit_end
        bcs _shb_no
        sec
        rts
_shb_no:
        clc
        rts

sp_title:      .text "Spacing", 0
sp_selected:   .text "[X]", 0
sp_unselected: .text "[ ]", 0
sp_ntotal:     .text "N Total", 0
sp_every:      .text "Every Nth dot", 0
sp_airbrush:   .text "Airbrush", 0
sp_continuous: .text "Continuous", 0
sp_cancel:     .text "Cancel", 0
sp_ok:         .text "OK", 0

sp_total_values: .byte 4, 8, 16, 32, 40, 64
sp_every_values: .byte 1, 4, 8, 16
sp_air_values:   .byte 1, 2, 4, 8

sp_total_str_lo: .byte <sp_num_4, <sp_num_8, <sp_num_16, <sp_num_32, <sp_num_40, <sp_num_64
sp_total_str_hi: .byte >sp_num_4, >sp_num_8, >sp_num_16, >sp_num_32, >sp_num_40, >sp_num_64
sp_every_str_lo: .byte <sp_num_1, <sp_num_4, <sp_num_8, <sp_num_16
sp_every_str_hi: .byte >sp_num_1, >sp_num_4, >sp_num_8, >sp_num_16
sp_air_str_lo:   .byte <sp_num_1, <sp_num_2, <sp_num_4, <sp_num_8
sp_air_str_hi:   .byte >sp_num_1, >sp_num_2, >sp_num_4, >sp_num_8

sp_num_1:  .text "1", 0
sp_num_2:  .text "2", 0
sp_num_4:  .text "4", 0
sp_num_8:  .text "8", 0
sp_num_16: .text "16", 0
sp_num_32: .text "32", 0
sp_num_40: .text "40", 0
sp_num_64: .text "64", 0

sp_mode_tmp:      .byte 0
sp_every_idx_tmp: .byte 0
sp_total_idx_tmp: .byte 0
sp_air_idx_tmp:   .byte 0
sp_hit_x:         .byte 0
sp_hit_y:         .byte 0
sp_hit_w:         .byte 0
sp_hit_h:         .byte 0
sp_hit_end:       .byte 0

        .cerror * > OVR_WINDOW_ADDR + OVR_WINDOW_SIZE, "spacing overlay exceeds OVR_WINDOW_SIZE"
        .fill OVR_WINDOW_ADDR + OVR_WINDOW_SIZE - *, 0
