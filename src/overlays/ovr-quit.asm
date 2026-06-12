;=======================================================================================
; Quit requester overlay.
;
; DeluxePaint IV's Quit flow asks whether to save current changes before exiting. This
; overlay only chooses the intent; resident menu code handles Save and top-level exit.
;=======================================================================================

        .cpu "45gs02"
        .include "../../target/main.lbl"

        * = OVR_WINDOW_ADDR

QUIT_X        = 52
QUIT_Y        = 58
QUIT_W        = 216
QUIT_H        = 76
QUIT_BTN_Y    = QUIT_Y + 54
QUIT_CAN_X    = QUIT_X + 14
QUIT_YES_X    = QUIT_X + 86
QUIT_NO_X     = QUIT_X + 150
QUIT_BTN_W    = 52
QUIT_BTN_H    = 12

QUIT_TEXT .macro str, x, y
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

QUIT_BOX .macro x, y, w, h, face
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

QUIT_HIT .macro x, y, w, h
        lda #\x
        sta quit_hit_x
        lda #\y
        sta quit_hit_y
        lda #\w
        sta quit_hit_w
        lda #\h
        sta quit_hit_h
        jsr quit_hit_box
.endmacro

;---------------------------------------------------------------------------------------
; Entry
;---------------------------------------------------------------------------------------
ovr_quit_main:
        lda #0
        sta clip_enable
        sta quit_req_result

        jsr quit_set_outer
        jsr modal_save_under

        #QUIT_BOX QUIT_X, QUIT_Y, QUIT_W, QUIT_H, 2
        #QUIT_TEXT quit_title, QUIT_X + 10, QUIT_Y + 8
        #QUIT_TEXT quit_line1, QUIT_X + 18, QUIT_Y + 24
        #QUIT_TEXT quit_line2, QUIT_X + 18, QUIT_Y + 34
        jsr quit_draw_buttons

quit_loop:
        jsr mouse_poll
        jsr pointer_position
        jsr wait_raster

        lda KEY_ASCII
        beq quit_mouse
        cmp #$1B                ; ESC = cancel
        beq quit_cancel_key
        cmp #$59                ; Y = save first
        beq quit_save_key
        cmp #$79                ; y = save first
        beq quit_save_key
        cmp #$4E                ; N = quit without save
        beq quit_quit_key
        cmp #$6E                ; n = quit without save
        beq quit_quit_key
        cmp #$51                ; Q = quit without save
        beq quit_quit_key
        bra quit_mouse
quit_cancel_key:
        lda #0
        sta KEY_ASCII
        bra quit_close
quit_save_key:
        lda #0
        sta KEY_ASCII
        lda #QUIT_REQ_RESULT_SAVE
        sta quit_req_result
        bra quit_close
quit_quit_key:
        lda #0
        sta KEY_ASCII
        lda #QUIT_REQ_RESULT_QUIT
        sta quit_req_result
        bra quit_close

quit_mouse:
        lda mouse_left_click
        beq quit_loop
        #QUIT_HIT QUIT_CAN_X, QUIT_BTN_Y, QUIT_BTN_W, QUIT_BTN_H
        bcs quit_close
        #QUIT_HIT QUIT_YES_X, QUIT_BTN_Y, QUIT_BTN_W, QUIT_BTN_H
        bcc _qm_no
        lda #QUIT_REQ_RESULT_SAVE
        sta quit_req_result
        bra quit_close
_qm_no:
        #QUIT_HIT QUIT_NO_X, QUIT_BTN_Y, QUIT_BTN_W, QUIT_BTN_H
        bcc quit_loop
        lda #QUIT_REQ_RESULT_QUIT
        sta quit_req_result

quit_close:
        jsr quit_set_outer
        jsr modal_restore_under
        jsr modal_wait_left_release
        rts

quit_set_outer:
        lda #<QUIT_X
        sta modal_x
        lda #>QUIT_X
        sta modal_x+1
        lda #QUIT_Y
        sta modal_y
        lda #<QUIT_W
        sta modal_w
        lda #>QUIT_W
        sta modal_w+1
        lda #QUIT_H
        sta modal_h
        rts

quit_draw_buttons:
        #QUIT_BOX QUIT_CAN_X, QUIT_BTN_Y, QUIT_BTN_W, QUIT_BTN_H, 2
        #QUIT_TEXT quit_cancel, QUIT_CAN_X + 5, QUIT_BTN_Y + 2
        #QUIT_BOX QUIT_YES_X, QUIT_BTN_Y, QUIT_BTN_W, QUIT_BTN_H, 2
        #QUIT_TEXT quit_yes, QUIT_YES_X + 15, QUIT_BTN_Y + 2
        #QUIT_BOX QUIT_NO_X, QUIT_BTN_Y, QUIT_BTN_W, QUIT_BTN_H, 2
        #QUIT_TEXT quit_no, QUIT_NO_X + 17, QUIT_BTN_Y + 2
        rts

quit_hit_box:
        lda mouse_x+1
        bne _qhb_no
        lda mouse_x
        cmp quit_hit_x
        bcc _qhb_no
        lda quit_hit_x
        clc
        adc quit_hit_w
        sta quit_hit_end
        lda mouse_x
        cmp quit_hit_end
        bcs _qhb_no
        lda mouse_y
        cmp quit_hit_y
        bcc _qhb_no
        lda quit_hit_y
        clc
        adc quit_hit_h
        sta quit_hit_end
        lda mouse_y
        cmp quit_hit_end
        bcs _qhb_no
        sec
        rts
_qhb_no:
        clc
        rts

quit_title:  .text "Quit DeluxePaint65", 0
quit_line1:  .text "Save current changes", 0
quit_line2:  .text "before quitting?", 0
quit_cancel: .text "Cancel", 0
quit_yes:    .text "Yes", 0
quit_no:     .text "No", 0

quit_hit_x:   .byte 0
quit_hit_y:   .byte 0
quit_hit_w:   .byte 0
quit_hit_h:   .byte 0
quit_hit_end: .byte 0

        .cerror * > OVR_WINDOW_ADDR + OVR_WINDOW_SIZE, "quit overlay exceeds OVR_WINDOW_SIZE"
        .fill OVR_WINDOW_ADDR + OVR_WINDOW_SIZE - *, 0
