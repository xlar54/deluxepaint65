;=======================================================================================
; Gridding requester overlay (right-click the Grid tool; manual Fig 3.10).
;
; Sets the grid's X and Y spacing in pixels (arbitrary values, not just powers of two -
; the resident snap is divide/subtract based). Click a field to select it, type digits,
; DEL to backspace; Ok writes grid_x_spacing/grid_y_spacing (+ the half values used for
; round-to-nearest snapping). The manual's "Adjust" visual-drag calibration is deferred.
;=======================================================================================

        .cpu "45gs02"
        .include "../../target/main.lbl"

        * = OVR_WINDOW_ADDR

GRQ_X        = 84
GRQ_Y        = 56
GRQ_W        = 156
GRQ_H        = 80
GRQ_LABEL_X  = GRQ_X + 12
GRQ_BOX_X    = GRQ_X + 108
GRQ_BOX_W    = 40
GRQ_BOX_H    = 10
GRQ_X_ROW    = GRQ_Y + 24
GRQ_Y_ROW    = GRQ_Y + 38
GRQ_CAN_X    = GRQ_X + 16
GRQ_OK_X     = GRQ_X + 92
GRQ_BTN_Y    = GRQ_Y + 58
GRQ_BTN_W    = 56
GRQ_BTN_H    = 12

GRQ_TEXT .macro str, x, y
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

GRQ_BOX .macro x, y, w, h, face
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

GRQ_HIT .macro x, y, w, h
        lda #<(\x)
        sta grq_hx
        lda #\y
        sta grq_hy
        lda #\w
        sta grq_hw
        lda #\h
        sta grq_hh
        jsr grq_hitbox
.endmacro

;---------------------------------------------------------------------------------------
; Entry
;---------------------------------------------------------------------------------------
ovr_grid_main:
        lda #0
        sta clip_enable
        sta grq_active
        lda grid_x_spacing
        sta grq_xval
        lda grid_y_spacing
        sta grq_yval

        jsr grq_set_outer
        jsr modal_save_under

        #GRQ_BOX GRQ_X, GRQ_Y, GRQ_W, GRQ_H, 2
        #GRQ_TEXT grq_title, GRQ_X + 12, GRQ_Y + 8
        #GRQ_TEXT grq_lx, GRQ_LABEL_X, GRQ_X_ROW
        #GRQ_TEXT grq_ly, GRQ_LABEL_X, GRQ_Y_ROW
        #GRQ_BOX GRQ_CAN_X, GRQ_BTN_Y, GRQ_BTN_W, GRQ_BTN_H, 2
        #GRQ_TEXT grq_cancel, GRQ_CAN_X + 5, GRQ_BTN_Y + 2
        #GRQ_BOX GRQ_OK_X, GRQ_BTN_Y, GRQ_BTN_W, GRQ_BTN_H, 2
        #GRQ_TEXT grq_ok, GRQ_OK_X + 16, GRQ_BTN_Y + 2
        jsr grq_draw_fields

grq_loop:
        jsr mouse_poll
        jsr pointer_position
        jsr wait_raster

        lda KEY_ASCII
        beq grq_mouse
        sta grq_key
        lda #0
        sta KEY_ASCII
        lda grq_key
        cmp #$1B                ; ESC = cancel
        beq grq_act_cancel
        cmp #$0D                ; RETURN = Ok
        beq grq_commit
        cmp #$14                ; DEL
        beq grq_del
        cmp #$08
        beq grq_del
        cmp #$30                ; '0'..'9'
        bcc grq_loop
        cmp #$3A
        bcs grq_loop
        sec
        sbc #$30
        jsr grq_add_digit
        jsr grq_draw_fields
        bra grq_loop

grq_del:
        jsr grq_cur_load
        ldx #0                  ; val / 10
_grd_d:
        cmp #10
        bcc _grd_done
        sec
        sbc #10
        inx
        bra _grd_d
_grd_done:
        txa
        jsr grq_cur_store
        jsr grq_draw_fields
        bra grq_loop

grq_mouse:
        lda mouse_left_click
        beq grq_loop

        #GRQ_HIT GRQ_OK_X, GRQ_BTN_Y, GRQ_BTN_W, GRQ_BTN_H
        bcs grq_commit
        #GRQ_HIT GRQ_CAN_X, GRQ_BTN_Y, GRQ_BTN_W, GRQ_BTN_H
        bcs grq_act_cancel
        #GRQ_HIT GRQ_BOX_X, GRQ_X_ROW - 1, GRQ_BOX_W, GRQ_BOX_H
        bcc _grm_chky
        lda #0
        sta grq_active
        jsr grq_draw_fields
        bra grq_loop
_grm_chky:
        #GRQ_HIT GRQ_BOX_X, GRQ_Y_ROW - 1, GRQ_BOX_W, GRQ_BOX_H
        bcc grq_loop
        lda #1
        sta grq_active
        jsr grq_draw_fields
        bra grq_loop

grq_act_cancel:
        jmp grq_close

grq_commit:
        lda grq_xval            ; clamp empty/zero to 1
        bne +
        lda #1
        sta grq_xval
+       lda grq_yval
        bne +
        lda #1
        sta grq_yval
+       lda grq_xval
        sta grid_x_spacing
        lsr
        sta grid_x_half
        lda grq_yval
        sta grid_y_spacing
        lsr
        sta grid_y_half
        ; fall through to close

grq_close:
        jsr grq_set_outer
        jsr modal_restore_under
        jmp modal_wait_left_release

grq_set_outer:
        lda #<GRQ_X
        sta modal_x
        lda #>GRQ_X
        sta modal_x+1
        lda #GRQ_Y
        sta modal_y
        lda #<GRQ_W
        sta modal_w
        lda #>GRQ_W
        sta modal_w+1
        lda #GRQ_H
        sta modal_h
        rts

;---------------------------------------------------------------------------------------
; grq_add_digit - A = digit; current field = field*10 + digit, ignored if > 255.
;---------------------------------------------------------------------------------------
grq_add_digit:
        sta grq_digit
        jsr grq_cur_load
        sta MULTINA
        lda #0
        sta MULTINA+1
        sta MULTINA+2
        sta MULTINA+3
        lda #10
        sta MULTINB
        lda #0
        sta MULTINB+1
        sta MULTINB+2
        sta MULTINB+3
        clc
        lda MULTOUT
        adc grq_digit
        sta grq_new
        lda MULTOUT+1
        adc #0
        bne _gad_done           ; > 255 -> ignore the digit
        lda grq_new
        jsr grq_cur_store
_gad_done:
        rts

grq_cur_load:
        ldx grq_active
        bne _gcl_y
        lda grq_xval
        rts
_gcl_y:
        lda grq_yval
        rts
grq_cur_store:
        ldx grq_active
        bne _gcs_y
        sta grq_xval
        rts
_gcs_y:
        sta grq_yval
        rts

;---------------------------------------------------------------------------------------
; grq_draw_fields - redraw both value boxes; the active one in the lighter face.
;---------------------------------------------------------------------------------------
grq_draw_fields:
        lda grq_active          ; X box face: 3 (light) if active else 2
        bne _gdf_xinact
        #GRQ_BOX GRQ_BOX_X, GRQ_X_ROW - 1, GRQ_BOX_W, GRQ_BOX_H, 3
        bra _gdf_xval
_gdf_xinact:
        #GRQ_BOX GRQ_BOX_X, GRQ_X_ROW - 1, GRQ_BOX_W, GRQ_BOX_H, 2
_gdf_xval:
        lda grq_xval
        jsr grq_num_to_str
        #GRQ_TEXT grq_str, GRQ_BOX_X + 6, GRQ_X_ROW

        lda grq_active          ; Y box
        beq _gdf_yinact
        #GRQ_BOX GRQ_BOX_X, GRQ_Y_ROW - 1, GRQ_BOX_W, GRQ_BOX_H, 3
        bra _gdf_yval
_gdf_yinact:
        #GRQ_BOX GRQ_BOX_X, GRQ_Y_ROW - 1, GRQ_BOX_W, GRQ_BOX_H, 2
_gdf_yval:
        lda grq_yval
        jsr grq_num_to_str
        #GRQ_TEXT grq_str, GRQ_BOX_X + 6, GRQ_Y_ROW
        rts

;---------------------------------------------------------------------------------------
; grq_num_to_str - A (0..255) -> grq_str, decimal, leading zeros suppressed, null-term.
;---------------------------------------------------------------------------------------
grq_num_to_str:
        ldy #0                  ; hundreds
_gns_h:
        cmp #100
        bcc _gns_hd
        sec
        sbc #100
        iny
        bra _gns_h
_gns_hd:
        sty grq_hund
        ldy #0                  ; tens
_gns_t:
        cmp #10
        bcc _gns_td
        sec
        sbc #10
        iny
        bra _gns_t
_gns_td:
        sty grq_t
        clc
        adc #$30
        sta grq_ones            ; ones as ASCII
        ldx #0
        lda grq_hund
        beq _gns_skiph
        clc
        adc #$30
        sta grq_str,x
        inx
        lda #1
        sta grq_lead
        bra _gns_tens
_gns_skiph:
        lda #0
        sta grq_lead
_gns_tens:
        lda grq_t
        bne _gns_emitt
        lda grq_lead
        beq _gns_ones
_gns_emitt:
        lda grq_t
        clc
        adc #$30
        sta grq_str,x
        inx
_gns_ones:
        lda grq_ones
        sta grq_str,x
        inx
        lda #0
        sta grq_str,x
        rts

;---------------------------------------------------------------------------------------
grq_hitbox:
        lda mouse_x+1
        bne _gh_no
        lda mouse_x
        cmp grq_hx
        bcc _gh_no
        lda grq_hx
        clc
        adc grq_hw
        sta grq_he
        lda mouse_x
        cmp grq_he
        bcs _gh_no
        lda mouse_y
        cmp grq_hy
        bcc _gh_no
        lda grq_hy
        clc
        adc grq_hh
        sta grq_he
        lda mouse_y
        cmp grq_he
        bcs _gh_no
        sec
        rts
_gh_no:
        clc
        rts

grq_title:   .text "Gridding", 0
grq_lx:      .text "X-spacing:", 0
grq_ly:      .text "Y-spacing:", 0
grq_cancel:  .text "Cancel", 0
grq_ok:      .text "Ok", 0

grq_active:  .byte 0            ; 0 = X field, 1 = Y field
grq_xval:    .byte 8
grq_yval:    .byte 8
grq_digit:   .byte 0
grq_new:     .word 0
grq_hund:       .byte 0
grq_t:       .byte 0
grq_ones:    .byte 0
grq_lead:    .byte 0
grq_str:     .fill 5, 0
grq_key:     .byte 0
grq_hx:      .byte 0
grq_hy:      .byte 0
grq_hw:      .byte 0
grq_hh:      .byte 0
grq_he:      .byte 0

        .cerror * > OVR_WINDOW_ADDR + OVR_WINDOW_SIZE, "grid overlay exceeds OVR_WINDOW_SIZE"
        .fill OVR_WINDOW_ADDR + OVR_WINDOW_SIZE - *, 0
