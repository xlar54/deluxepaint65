;=======================================================================================
; Not-yet-implemented requester overlay.
;
; Used by menu entries that are visible from the DPaint IV menus but not wired yet.
;=======================================================================================

        .cpu "45gs02"
        .include "../../target/main.lbl"

        * = OVR_WINDOW_ADDR

NI_X        = 64
NI_Y        = 68
NI_W        = 192
NI_H        = 64
NI_OK_X     = NI_X + 76
NI_OK_Y     = NI_Y + 42
NI_OK_W     = 40
NI_OK_H     = 12

NI_TEXT .macro str, x, y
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

NI_BOX .macro x, y, w, h, face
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

;---------------------------------------------------------------------------------------
; Entry
;---------------------------------------------------------------------------------------
ovr_notimpl_main:
        lda #0
        sta clip_enable

        jsr ni_set_outer
        jsr modal_save_under

        #NI_BOX NI_X, NI_Y, NI_W, NI_H, 2
        #NI_TEXT ni_title, NI_X + 18, NI_Y + 12
        #NI_TEXT ni_line, NI_X + 18, NI_Y + 24
        jsr ni_draw_ok

ni_loop:
        jsr mouse_poll
        jsr pointer_position
        jsr wait_raster

        lda KEY_ASCII
        beq ni_mouse
        cmp #$1B                ; ESC
        beq ni_close_key
        cmp #$0D                ; RETURN
        beq ni_close_key
        bra ni_mouse
ni_close_key:
        lda #0
        sta KEY_ASCII
        bra ni_close

ni_mouse:
        lda mouse_left_click
        beq ni_loop
        jsr ni_hit_ok
        bcc ni_loop

ni_close:
        jsr ni_set_outer
        jsr modal_restore_under
        jsr modal_wait_left_release
        rts

ni_set_outer:
        lda #<NI_X
        sta modal_x
        lda #>NI_X
        sta modal_x+1
        lda #NI_Y
        sta modal_y
        lda #<NI_W
        sta modal_w
        lda #>NI_W
        sta modal_w+1
        lda #NI_H
        sta modal_h
        rts

ni_draw_ok:
        #NI_BOX NI_OK_X, NI_OK_Y, NI_OK_W, NI_OK_H, 2
        #NI_TEXT ni_ok, NI_OK_X + 11, NI_OK_Y + 2
        rts

ni_hit_ok:
        lda mouse_x+1
        bne _nho_no
        lda mouse_x
        cmp #NI_OK_X
        bcc _nho_no
        cmp #(NI_OK_X + NI_OK_W)
        bcs _nho_no
        lda mouse_y
        cmp #NI_OK_Y
        bcc _nho_no
        cmp #(NI_OK_Y + NI_OK_H)
        bcs _nho_no
        sec
        rts
_nho_no:
        clc
        rts

ni_title: .text "DeluxePaint65", 0
ni_line:  .text "Not yet implemented.", 0
ni_ok:    .text "OK", 0

        .cerror * > OVR_WINDOW_ADDR + OVR_WINDOW_SIZE, "not implemented overlay exceeds OVR_WINDOW_SIZE"
        .fill OVR_WINDOW_ADDR + OVR_WINDOW_SIZE - *, 0
