;=======================================================================================
; About requester overlay.
;
; Boot-loaded to Attic, DMA'd into OVR_WINDOW_ADDR ($A000), then entered at the first
; byte. Uses resident modal.asm helpers for save-under, chrome, text, and release wait.
;=======================================================================================

        .cpu "45gs02"
        .include "../../target/main.lbl"

        * = OVR_WINDOW_ADDR

ABOUT_X        = 58
ABOUT_Y        = 54
ABOUT_W        = 204
ABOUT_H        = 72
ABOUT_OK_X     = ABOUT_X + 82
ABOUT_OK_Y     = ABOUT_Y + 54
ABOUT_OK_W     = 40
ABOUT_OK_H     = 12

ABOUT_TEXT .macro str, x, y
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

;---------------------------------------------------------------------------------------
; Entry
;---------------------------------------------------------------------------------------
ovr_about_main:
        lda #0
        sta clip_enable

        jsr about_set_outer
        jsr modal_save_under

        lda #12
        sta modal_face_col
        lda #1
        sta modal_light_col
        lda #0
        sta modal_dark_col
        jsr modal_bevel_box

        #ABOUT_TEXT about_title, ABOUT_X + 10, ABOUT_Y + 8
        #ABOUT_TEXT about_line1, ABOUT_X + 10, ABOUT_Y + 22
        #ABOUT_TEXT about_line2, ABOUT_X + 10, ABOUT_Y + 32
        #ABOUT_TEXT about_line3, ABOUT_X + 10, ABOUT_Y + 42

        jsr about_draw_ok

about_loop:
        jsr mouse_poll
        jsr pointer_position
        jsr wait_raster

        lda KEY_ASCII
        beq about_mouse
        cmp #$1B                ; ESC
        beq about_close_key
        cmp #$0D                ; RETURN
        beq about_close_key
        bra about_mouse
about_close_key:
        lda #0
        sta KEY_ASCII
        bra about_close

about_mouse:
        lda mouse_left_click
        beq about_loop
        jsr about_hit_ok
        bcc about_loop

about_close:
        jsr about_set_outer
        jsr modal_restore_under
        jsr modal_wait_left_release
        rts

about_set_outer:
        lda #<ABOUT_X
        sta modal_x
        lda #>ABOUT_X
        sta modal_x+1
        lda #ABOUT_Y
        sta modal_y
        lda #<ABOUT_W
        sta modal_w
        lda #>ABOUT_W
        sta modal_w+1
        lda #ABOUT_H
        sta modal_h
        rts

;---------------------------------------------------------------------------------------
; OK button
;---------------------------------------------------------------------------------------
about_draw_ok:
        lda #<ABOUT_OK_X
        sta modal_x
        lda #>ABOUT_OK_X
        sta modal_x+1
        lda #ABOUT_OK_Y
        sta modal_y
        lda #<ABOUT_OK_W
        sta modal_w
        lda #>ABOUT_OK_W
        sta modal_w+1
        lda #ABOUT_OK_H
        sta modal_h
        lda #12
        sta modal_face_col
        lda #1
        sta modal_light_col
        lda #0
        sta modal_dark_col
        jsr modal_bevel_box

        #ABOUT_TEXT about_ok, ABOUT_OK_X + 11, ABOUT_OK_Y + 2
        rts

about_hit_ok:
        lda mouse_x+1
        bne _aho_no
        lda mouse_x
        cmp #ABOUT_OK_X
        bcc _aho_no
        cmp #(ABOUT_OK_X + ABOUT_OK_W)
        bcs _aho_no
        lda mouse_y
        cmp #ABOUT_OK_Y
        bcc _aho_no
        cmp #(ABOUT_OK_Y + ABOUT_OK_H)
        bcs _aho_no
        sec
        rts
_aho_no:
        clc
        rts

;---------------------------------------------------------------------------------------
; Strings
;---------------------------------------------------------------------------------------
about_title: .text "DeluxePaint 65", 0
about_line1: .text "MEGA65 paint system", 0
about_line2: .text "After DeluxePaint IV", 0
about_line3: .text "Resident plus overlays", 0
about_ok:    .text "OK", 0

        .cerror * > OVR_WINDOW_ADDR + OVR_WINDOW_SIZE, "about overlay exceeds OVR_WINDOW_SIZE"
        .fill OVR_WINDOW_ADDR + OVR_WINDOW_SIZE - *, 0
