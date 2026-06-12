;=======================================================================================
; Picture Flip overlay.
;
; Picture>Flip offers Horiz/Vert in the DPaint IV manual. This overlay owns the small
; choice panel and the destructive pixel swap so the resident menu only carries a tiny
; dispatcher.
;=======================================================================================

        .cpu "45gs02"
        .include "../../target/main.lbl"

        * = OVR_WINDOW_ADDR

FLIPREQ_X       = 92
FLIPREQ_Y       = 54
FLIPREQ_W       = 136
FLIPREQ_H       = 70
FLIPREQ_BTN_X   = FLIPREQ_X + 20
FLIPREQ_HORIZ_Y = FLIPREQ_Y + 24
FLIPREQ_VERT_Y  = FLIPREQ_Y + 38
FLIPREQ_CAN_Y   = FLIPREQ_Y + 52
FLIPREQ_BTN_W   = 96
FLIPREQ_BTN_H   = 12
FLIP_HALF_W     = TOOLBOX_X / 2

FLIPREQ_TEXT .macro str, x, y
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

FLIPREQ_BOX .macro x, y, w, h, face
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

FLIPREQ_HIT .macro x, y, w, h
        lda #\x
        sta flipreq_hit_x
        lda #\y
        sta flipreq_hit_y
        lda #\w
        sta flipreq_hit_w
        lda #\h
        sta flipreq_hit_h
        jsr flipreq_hit_box
.endmacro

;---------------------------------------------------------------------------------------
; Entry
;---------------------------------------------------------------------------------------
ovr_flip_main:
        lda #0
        sta clip_enable
        sta flip_req_result
        sta flipreq_choice

        jsr flipreq_set_outer
        jsr modal_save_under

        #FLIPREQ_BOX FLIPREQ_X, FLIPREQ_Y, FLIPREQ_W, FLIPREQ_H, 2
        #FLIPREQ_TEXT flipreq_title, FLIPREQ_X + 10, FLIPREQ_Y + 8
        jsr flipreq_draw_buttons

flipreq_loop:
        jsr mouse_poll
        jsr pointer_position
        jsr wait_raster

        lda KEY_ASCII
        beq flipreq_mouse
        cmp #$1B                ; ESC = cancel
        beq flipreq_cancel_key
        cmp #$48                ; H
        beq flipreq_horiz_key
        cmp #$68                ; h
        beq flipreq_horiz_key
        cmp #$56                ; V
        beq flipreq_vert_key
        cmp #$76                ; v
        beq flipreq_vert_key
        bra flipreq_mouse

flipreq_cancel_key:
        lda #0
        sta KEY_ASCII
        bra flipreq_close

flipreq_horiz_key:
        lda #0
        sta KEY_ASCII
        lda #FLIP_AXIS_HORIZ
        bra flipreq_choose

flipreq_vert_key:
        lda #0
        sta KEY_ASCII
        lda #FLIP_AXIS_VERT
        bra flipreq_choose

flipreq_mouse:
        lda mouse_left_click
        beq flipreq_loop
        #FLIPREQ_HIT FLIPREQ_BTN_X, FLIPREQ_HORIZ_Y, FLIPREQ_BTN_W, FLIPREQ_BTN_H
        bcc _frm_vert
        lda #FLIP_AXIS_HORIZ
        bra flipreq_choose
_frm_vert:
        #FLIPREQ_HIT FLIPREQ_BTN_X, FLIPREQ_VERT_Y, FLIPREQ_BTN_W, FLIPREQ_BTN_H
        bcc _frm_cancel
        lda #FLIP_AXIS_VERT
        bra flipreq_choose
_frm_cancel:
        #FLIPREQ_HIT FLIPREQ_BTN_X, FLIPREQ_CAN_Y, FLIPREQ_BTN_W, FLIPREQ_BTN_H
        bcc flipreq_loop

flipreq_close:
        jsr flipreq_set_outer
        jsr modal_restore_under
        jsr modal_wait_left_release
        rts

flipreq_choose:
        sta flip_axis
        lda #1
        sta flipreq_choice
        jsr flipreq_set_outer
        jsr modal_restore_under
        jsr modal_wait_left_release
        jsr flip_picture
        lda #FLIP_REQ_RESULT_OK
        sta flip_req_result
        rts

flipreq_set_outer:
        lda #<FLIPREQ_X
        sta modal_x
        lda #>FLIPREQ_X
        sta modal_x+1
        lda #FLIPREQ_Y
        sta modal_y
        lda #<FLIPREQ_W
        sta modal_w
        lda #>FLIPREQ_W
        sta modal_w+1
        lda #FLIPREQ_H
        sta modal_h
        rts

flipreq_draw_buttons:
        #FLIPREQ_BOX FLIPREQ_BTN_X, FLIPREQ_HORIZ_Y, FLIPREQ_BTN_W, FLIPREQ_BTN_H, 2
        #FLIPREQ_TEXT flipreq_horiz, FLIPREQ_BTN_X + 8, FLIPREQ_HORIZ_Y + 2
        #FLIPREQ_BOX FLIPREQ_BTN_X, FLIPREQ_VERT_Y, FLIPREQ_BTN_W, FLIPREQ_BTN_H, 2
        #FLIPREQ_TEXT flipreq_vert, FLIPREQ_BTN_X + 8, FLIPREQ_VERT_Y + 2
        #FLIPREQ_BOX FLIPREQ_BTN_X, FLIPREQ_CAN_Y, FLIPREQ_BTN_W, FLIPREQ_BTN_H, 2
        #FLIPREQ_TEXT flipreq_cancel, FLIPREQ_BTN_X + 8, FLIPREQ_CAN_Y + 2
        rts

flipreq_hit_box:
        lda mouse_x+1
        bne _fhb_no
        lda mouse_x
        cmp flipreq_hit_x
        bcc _fhb_no
        lda flipreq_hit_x
        clc
        adc flipreq_hit_w
        sta flipreq_hit_end
        lda mouse_x
        cmp flipreq_hit_end
        bcs _fhb_no
        lda mouse_y
        cmp flipreq_hit_y
        bcc _fhb_no
        lda flipreq_hit_y
        clc
        adc flipreq_hit_h
        sta flipreq_hit_end
        lda mouse_y
        cmp flipreq_hit_end
        bcs _fhb_no
        sec
        rts
_fhb_no:
        clc
        rts

;---------------------------------------------------------------------------------------
; Destructive flip worker.
;---------------------------------------------------------------------------------------
flip_picture:
        jsr tool_cancel_edit

        lda mag_on
        ora mag_pick
        beq _fp_capture
        jsr mag_leave

_fp_capture:
        jsr undo_capture
        jsr flip_begin_pixel_io
        lda flip_axis
        cmp #FLIP_AXIS_VERT
        beq _fp_vert
        jsr flip_about_x_axis
        bra _fp_done
_fp_vert:
        jsr flip_about_y_axis
_fp_done:
        jmp flip_end_pixel_io

flip_begin_pixel_io:
        lda mag_suppress
        sta flip_saved_mag_suppress
        lda clip_enable
        sta flip_saved_clip_enable
        lda #1
        sta mag_suppress
        lda #0
        sta clip_enable
        rts

flip_end_pixel_io:
        lda flip_saved_mag_suppress
        sta mag_suppress
        lda flip_saved_clip_enable
        sta clip_enable
        rts

; Horiz: flip about the horizontal/X axis, so top and bottom rows swap.
flip_about_x_axis:
        lda #CANVAS_Y0
        sta flip_y_a
        lda #CANVAS_Y1
        sta flip_y_b
_fax_row:
        lda flip_y_a
        cmp flip_y_b
        bcs _fax_done
        lda #0
        sta flip_x
        sta flip_x+1
_fax_col:
        jsr flip_read_a
        sta flip_col_a
        jsr flip_read_b
        sta flip_col_b
        lda flip_col_b
        jsr flip_write_a
        lda flip_col_a
        jsr flip_write_b
        jsr flip_inc_x
        bcc _fax_col
        inc flip_y_a
        dec flip_y_b
        bra _fax_row
_fax_done:
        rts

; Vert: flip about the vertical/Y axis, so left and right columns swap.
flip_about_y_axis:
        lda #CANVAS_Y0
        sta flip_y_a
_fay_row:
        lda #0
        sta flip_x
        sta flip_x+1
_fay_col:
        jsr flip_calc_right_x
        jsr flip_read_left
        sta flip_col_a
        jsr flip_read_right
        sta flip_col_b
        lda flip_col_b
        jsr flip_write_left
        lda flip_col_a
        jsr flip_write_right
        inc flip_x
        lda flip_x
        cmp #FLIP_HALF_W
        bcc _fay_col
        inc flip_y_a
        lda flip_y_a
        cmp #SCREEN_H
        bcc _fay_row
        rts

flip_read_a:
        jsr flip_set_xy_a
        jmp canvas_get_pixel

flip_read_b:
        jsr flip_set_xy_b
        jmp canvas_get_pixel

flip_write_a:
        sta plot_col
        jsr flip_set_xy_a
        jmp canvas_plot

flip_write_b:
        sta plot_col
        jsr flip_set_xy_b
        jmp canvas_plot

flip_read_left:
        jsr flip_set_xy_left
        jmp canvas_get_pixel

flip_read_right:
        jsr flip_set_xy_right
        jmp canvas_get_pixel

flip_write_left:
        sta plot_col
        jsr flip_set_xy_left
        jmp canvas_plot

flip_write_right:
        sta plot_col
        jsr flip_set_xy_right
        jmp canvas_plot

flip_set_xy_a:
        lda flip_x
        sta plot_x
        lda flip_x+1
        sta plot_x+1
        lda flip_y_a
        sta plot_y
        rts

flip_set_xy_b:
        lda flip_x
        sta plot_x
        lda flip_x+1
        sta plot_x+1
        lda flip_y_b
        sta plot_y
        rts

flip_set_xy_left:
        lda flip_x
        sta plot_x
        lda #0
        sta plot_x+1
        lda flip_y_a
        sta plot_y
        rts

flip_set_xy_right:
        lda flip_right_x
        sta plot_x
        lda flip_right_x+1
        sta plot_x+1
        lda flip_y_a
        sta plot_y
        rts

flip_calc_right_x:
        sec
        lda #<CANVAS_X1
        sbc flip_x
        sta flip_right_x
        lda #>CANVAS_X1
        sbc #0
        sta flip_right_x+1
        rts

flip_inc_x:
        inc flip_x
        bne _fix_cmp
        inc flip_x+1
_fix_cmp:
        lda flip_x+1
        cmp #>TOOLBOX_X
        bcc _fix_more
        bne _fix_done
        lda flip_x
        cmp #<TOOLBOX_X
        bcc _fix_more
_fix_done:
        sec
        rts
_fix_more:
        clc
        rts

flipreq_title:  .text "Flip Picture", 0
flipreq_horiz:  .text "Horiz", 0
flipreq_vert:   .text "Vert", 0
flipreq_cancel: .text "Cancel", 0

flipreq_hit_x:   .byte 0
flipreq_hit_y:   .byte 0
flipreq_hit_w:   .byte 0
flipreq_hit_h:   .byte 0
flipreq_hit_end: .byte 0
flipreq_choice:  .byte 0
flip_saved_mag_suppress: .byte 0
flip_saved_clip_enable:  .byte 0
flip_x:          .word 0
flip_right_x:    .word 0
flip_y_a:        .byte 0
flip_y_b:        .byte 0
flip_col_a:      .byte 0
flip_col_b:      .byte 0

        .cerror * > OVR_WINDOW_ADDR + OVR_WINDOW_SIZE, "flip overlay exceeds OVR_WINDOW_SIZE"
        .fill OVR_WINDOW_ADDR + OVR_WINDOW_SIZE - *, 0
