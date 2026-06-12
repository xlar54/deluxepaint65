;=======================================================================================
; Range requester overlay (MODAL window, $A000) - Color > Ranges...
;
; Six DPaint cycle ranges, one row each: a selection marker + range number, then the
; 16 palette colours. Colours inside the range's span draw as tall swatches; the rest
; as thin strips. Interactions:
;   - click the number zone        -> select that range as current (cur_range)
;   - LEFT-click a colour swatch   -> set that range's LOW colour (and select it)
;   - RIGHT-click a colour swatch  -> set that range's HIGH colour (and select it)
;     (lo/hi auto-swap when reversed; lo == hi means the range is empty/disabled)
;   - Ok button or a click outside -> close (ranges live resident; nothing to commit)
;=======================================================================================

        .cpu "45gs02"
        .include "../../target/main.lbl"

        * = OVR_WINDOW_ADDR

        jmp range_req_open              ; +0

RR_X        = 56
RR_Y        = 36
RR_W        = 192
RR_H        = 108
RR_ROWS_Y   = RR_Y + 14                 ; first range row
RR_ROW_H    = 12
RR_SW_X     = RR_X + 24                 ; first swatch column
RR_SW_W     = 10                        ; swatch cell pitch
RR_OK_X     = RR_X + 76
RR_OK_Y     = RR_Y + 90
RR_OK_W     = 40
RR_OK_H     = 12

RR_BOX .macro x, y, w, h, face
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
        sta modal_col
        jsr modal_rect
.endmacro

range_req_open:
        lda #0
        sta clip_enable

        ; save-under + chrome
        jsr rr_set_panel_rect
        jsr modal_save_under
        lda #BTN_FACE
        sta modal_face_col
        lda #BTN_LIGHT
        sta modal_light_col
        lda #BTN_DARK
        sta modal_dark_col
        jsr modal_bevel_box

        ; title
        lda #<rr_title
        sta $FA
        lda #>rr_title
        sta $FB
        lda #<(RR_X+4)
        sta modal_text_x
        lda #>(RR_X+4)
        sta modal_text_x+1
        lda #(RR_Y+3)
        sta modal_text_y
        lda #0
        sta modal_text_col
        jsr modal_draw_text_zp

        ; Ok button (raised bevel)
        lda #<RR_OK_X
        sta modal_x
        lda #>RR_OK_X
        sta modal_x+1
        lda #RR_OK_Y
        sta modal_y
        lda #<RR_OK_W
        sta modal_w
        lda #>RR_OK_W
        sta modal_w+1
        lda #RR_OK_H
        sta modal_h
        jsr modal_bevel_box
        lda #<rr_ok
        sta $FA
        lda #>rr_ok
        sta $FB
        lda #<(RR_OK_X+12)
        sta modal_text_x
        lda #>(RR_OK_X+12)
        sta modal_text_x+1
        lda #(RR_OK_Y+2)
        sta modal_text_y
        lda #0
        sta modal_text_col
        jsr modal_draw_text_zp

        jsr rr_draw_rows

_rro_loop:
        jsr mouse_poll
        jsr pointer_position
        jsr wait_raster
        lda mouse_left_click
        bne _rro_left
        lda mouse_right_click
        bne _rro_right
        bra _rro_loop

_rro_left:
        jsr rr_hit_ok
        bcs _rro_close
        lda #0
        sta rr_btn
        bra _rro_apply
_rro_right:
        lda #1
        sta rr_btn
_rro_apply:
        jsr rr_hit_apply        ; carry set = handled inside the panel
        bcc _rro_close
        jsr rr_draw_rows
        bra _rro_loop

_rro_close:
        jsr rr_set_panel_rect
        jsr modal_restore_under
        jmp modal_wait_left_release

rr_set_panel_rect:
        lda #<RR_X
        sta modal_x
        lda #>RR_X
        sta modal_x+1
        lda #RR_Y
        sta modal_y
        lda #<RR_W
        sta modal_w
        lda #>RR_W
        sta modal_w+1
        lda #RR_H
        sta modal_h
        rts

;---------------------------------------------------------------------------------------
; rr_hit_ok - carry set when the click is inside the Ok button.
;---------------------------------------------------------------------------------------
rr_hit_ok:
        lda mouse_x+1
        bne _rho_no
        lda mouse_x
        cmp #<RR_OK_X
        bcc _rho_no
        cmp #<(RR_OK_X+RR_OK_W)
        bcs _rho_no
        lda mouse_y
        cmp #RR_OK_Y
        bcc _rho_no
        cmp #(RR_OK_Y+RR_OK_H)
        bcs _rho_no
        sec
        rts
_rho_no:
        clc
        rts

;---------------------------------------------------------------------------------------
; rr_hit_apply - process a click. carry set = stay open (handled / ignore);
; carry clear = the click was outside the panel -> close.
;---------------------------------------------------------------------------------------
rr_hit_apply:
        lda mouse_x+1
        bne _rha_close          ; panel is entirely below x=256
        ; row index from y
        lda mouse_y
        sec
        sbc #RR_ROWS_Y
        bcc _rha_panel          ; above the rows (title strip): ignore if inside
        ldx #0
_rha_div:
        cmp #RR_ROW_H
        bcc _rha_got
        sbc #RR_ROW_H           ; carry is set here
        inx
        bra _rha_div
_rha_got:
        cpx #RANGE_COUNT
        bcs _rha_panel          ; below the rows (Ok strip): ignore if inside
        stx rr_row
        ; column zone
        lda mouse_x
        cmp #<RR_X
        bcc _rha_close
        cmp #<RR_SW_X
        bcc _rha_select         ; number zone: select the range
        sec
        sbc #<RR_SW_X
        ldy #0
_rha_cdiv:
        cmp #RR_SW_W
        bcc _rha_cgot
        sbc #RR_SW_W            ; carry set
        iny
        bra _rha_cdiv
_rha_cgot:
        cpy #16
        bcs _rha_select         ; right of the swatches: just select
        ldx rr_row
        lda rr_btn
        bne _rha_sethi
        tya                     ; LEFT button: set low colour
        sta range_lo,x
        bra _rha_norm
_rha_sethi:
        tya                     ; RIGHT button: set high colour
        sta range_hi,x
_rha_norm:
        lda range_lo,x          ; keep lo <= hi (auto-swap a reversed pick)
        cmp range_hi,x
        bcc _rha_select
        beq _rha_select
        tay
        lda range_hi,x
        sta range_lo,x
        tya
        sta range_hi,x
_rha_select:
        ldx rr_row
        stx cur_range
        sec
        rts

_rha_panel:
        ; inside the panel rectangle? yes -> ignore (stay open); no -> close
        lda mouse_x
        cmp #<RR_X
        bcc _rha_close
        cmp #<(RR_X+RR_W)
        bcs _rha_close
        lda mouse_y
        cmp #RR_Y
        bcc _rha_close
        cmp #(RR_Y+RR_H)
        bcs _rha_close
        sec
        rts
_rha_close:
        clc
        rts

;---------------------------------------------------------------------------------------
; rr_draw_rows - all six range rows: marker, number, 16 swatches (tall inside the
; span, thin strip outside).
;---------------------------------------------------------------------------------------
rr_draw_rows:
        lda #0
        sta rr_r
_rdr_row:
        ; row pixel y
        lda rr_r
        asl
        adc rr_r                ; *3
        asl
        asl                     ; *12
        clc
        adc #RR_ROWS_Y
        sta rr_ry

        ; clear the row band to the panel face
        lda #<(RR_X+2)
        sta modal_x
        lda #>(RR_X+2)
        sta modal_x+1
        lda rr_ry
        sta modal_y
        lda #<(RR_W-4)
        sta modal_w
        lda #>(RR_W-4)
        sta modal_w+1
        lda #(RR_ROW_H-1)
        sta modal_h
        lda #BTN_FACE
        sta modal_col
        jsr modal_rect

        ; selection marker: black block when this row is the current range
        lda #<(RR_X+4)
        sta modal_x
        lda #>(RR_X+4)
        sta modal_x+1
        lda rr_ry
        clc
        adc #1
        sta modal_y
        lda #4
        sta modal_w
        lda #0
        sta modal_w+1
        lda #8
        sta modal_h
        lda rr_r
        cmp cur_range
        beq _rdr_mark
        lda #BTN_FACE
        bra _rdr_markc
_rdr_mark:
        lda #0
_rdr_markc:
        sta modal_col
        jsr modal_rect

        ; range number (1..6)
        lda rr_r
        clc
        adc #'1'
        sta rr_dstr
        lda #0
        sta rr_dstr+1
        lda #<rr_dstr
        sta $FA
        lda #>rr_dstr
        sta $FB
        lda #<(RR_X+11)
        sta modal_text_x
        lda #>(RR_X+11)
        sta modal_text_x+1
        lda rr_ry
        clc
        adc #1
        sta modal_text_y
        lda #0
        sta modal_text_col
        jsr modal_draw_text_zp

        ; 16 colour swatches
        lda #0
        sta rr_c
_rdr_col:
        ; x = RR_SW_X + c*10
        lda rr_c
        asl
        asl
        adc rr_c                ; *5
        asl                     ; *10
        clc
        adc #<RR_SW_X
        sta modal_x
        lda #>RR_SW_X
        adc #0
        sta modal_x+1
        ; inside [lo,hi] of a non-empty range -> tall swatch, else thin strip
        ldx rr_r
        lda range_lo,x
        cmp range_hi,x
        bcs _rdr_thin           ; empty range: everything thin
        lda rr_c
        cmp range_lo,x
        bcc _rdr_thin
        cmp range_hi,x
        beq _rdr_tall
        bcs _rdr_thin
_rdr_tall:
        lda rr_ry
        sta modal_y
        lda #(RR_ROW_H-2)
        sta modal_h
        bra _rdr_paint
_rdr_thin:
        lda rr_ry
        clc
        adc #(RR_ROW_H-5)
        sta modal_y
        lda #3
        sta modal_h
_rdr_paint:
        lda #(RR_SW_W-1)
        sta modal_w
        lda #0
        sta modal_w+1
        lda rr_c
        sta modal_col
        jsr modal_rect
        inc rr_c
        lda rr_c
        cmp #16
        bne _rdr_col

        inc rr_r
        lda rr_r
        cmp #RANGE_COUNT
        bne _rdr_row
        rts

rr_title:       .text "Ranges  L:lo R:hi", 0
rr_ok:          .text "Ok", 0

rr_row:         .byte 0
rr_btn:         .byte 0
rr_r:           .byte 0
rr_ry:          .byte 0
rr_c:           .byte 0
rr_dstr:        .byte 0, 0

        .cerror * > OVR_WINDOW_ADDR + OVR_WINDOW_SIZE, "range requester exceeds OVR_WINDOW_SIZE"
        .fill OVR_WINDOW_ADDR + OVR_WINDOW_SIZE - *, 0
