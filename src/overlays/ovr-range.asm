;=======================================================================================
; Range requester overlay (MODAL window, $A000) - Color > Ranges...
;
; Styled after the DPaint IV Range Requester (manual Figure 4.9):
;   - upper left : the range selector (six numbered cells; the current one highlights)
;   - upper right: a colour indicator showing the last colour you touched
;   - centre     : the full 64-colour palette (16x4). LEFT-click sets the current
;                  range's LOW colour, RIGHT-click its HIGH colour (auto-swap when
;                  reversed). The current span's cells carry small black ticks.
;   - below      : the RANGE BAR - the current range's colours stretched across the
;                  bar, which is also what a gradient/cycle of this range looks like
;   - bottom     : CLEAR (empty the current range) and Ok
; Our ranges are contiguous palette spans (lo..hi), so the original's bead-placement
; bar, REVERSE and Random/Dither dither controls do not apply (yet). Clicking outside
; the panel closes it; ranges live resident, so there is nothing to commit.
;=======================================================================================

        .cpu "45gs02"
        .include "../../target/main.lbl"

        * = OVR_WINDOW_ADDR

        jmp range_req_open              ; +0

RR_X        = 48
RR_Y        = 20
RR_W        = 208
RR_H        = 114
RR_SEL_X    = RR_X + 6                  ; range selector cells (6 x 13px)
RR_SEL_Y    = RR_Y + 14
RR_SEL_CW   = 13
RR_SEL_H    = 12
RR_IND_X    = RR_X + RR_W - 28          ; colour indicator (bead)
RR_IND_Y    = RR_Y + 13
RR_GRID_X   = RR_X + 8                  ; 16x4 palette grid, 12px cells
RR_GRID_Y   = RR_Y + 29
RR_BAR_X    = RR_X + 8                  ; range bar (the gradient strip)
RR_BAR_Y    = RR_Y + 81
RR_BAR_W    = 192
RR_BAR_H    = 10
RR_CLR_X    = RR_X + 8                  ; CLEAR button
RR_BTN_Y    = RR_Y + 96
RR_CLR_W    = 52
RR_BTN_H    = 13
RR_OK_X     = RR_X + RR_W - 48
RR_OK_W     = 40

range_req_open:
        lda #0
        sta clip_enable

        jsr rq_set_panel_rect
        jsr modal_save_under
        lda #BTN_FACE
        sta modal_face_col
        lda #BTN_LIGHT
        sta modal_light_col
        lda #BTN_DARK
        sta modal_dark_col
        jsr modal_bevel_box

        ; title
        lda #<rq_title
        sta $FA
        lda #>rq_title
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

        ; bead = current range's low colour
        ldx cur_range
        cpx #RANGE_COUNT
        bcs +
        lda range_lo,x
        sta rq_bead
+
        ; CLEAR button
        lda #<RR_CLR_X
        sta modal_x
        lda #>RR_CLR_X
        sta modal_x+1
        lda #RR_BTN_Y
        sta modal_y
        lda #<RR_CLR_W
        sta modal_w
        lda #>RR_CLR_W
        sta modal_w+1
        lda #RR_BTN_H
        sta modal_h
        jsr modal_bevel_box
        lda #<rq_clear
        sta $FA
        lda #>rq_clear
        sta $FB
        lda #<(RR_CLR_X+6)
        sta modal_text_x
        lda #>(RR_CLR_X+6)
        sta modal_text_x+1
        lda #(RR_BTN_Y+3)
        sta modal_text_y
        lda #0
        sta modal_text_col
        jsr modal_draw_text_zp

        ; Ok button
        lda #<RR_OK_X
        sta modal_x
        lda #>RR_OK_X
        sta modal_x+1
        lda #RR_BTN_Y
        sta modal_y
        lda #<RR_OK_W
        sta modal_w
        lda #>RR_OK_W
        sta modal_w+1
        lda #RR_BTN_H
        sta modal_h
        jsr modal_bevel_box
        lda #<rq_ok
        sta $FA
        lda #>rq_ok
        sta $FB
        lda #<(RR_OK_X+12)
        sta modal_text_x
        lda #>(RR_OK_X+12)
        sta modal_text_x+1
        lda #(RR_BTN_Y+3)
        sta modal_text_y
        lda #0
        sta modal_text_col
        jsr modal_draw_text_zp

        jsr rq_draw_all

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
        jsr rq_hit_ok
        bcs _rro_close
        jsr rq_hit_clear
        bcc _rro_lapply
        ldx cur_range           ; CLEAR: empty the current range
        cpx #RANGE_COUNT
        bcs _rro_redraw
        lda #0
        sta range_lo,x
        sta range_hi,x
        bra _rro_redraw
_rro_lapply:
        lda #0
        sta rq_btn
        bra _rro_apply
_rro_right:
        lda #1
        sta rq_btn
_rro_apply:
        jsr rq_hit_apply        ; carry set = handled / ignore; clear = close
        bcc _rro_close
_rro_redraw:
        jsr rq_draw_all
        bra _rro_loop

_rro_close:
        jsr rq_set_panel_rect
        jsr modal_restore_under
        jmp modal_wait_left_release

rq_draw_all:
        jsr rq_draw_selector
        jsr rq_draw_bead
        jsr rq_draw_grid
        jmp rq_draw_bar

rq_set_panel_rect:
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
; button hit tests
;---------------------------------------------------------------------------------------
rq_hit_ok:
        lda mouse_x+1
        bne _rho_no
        lda mouse_y
        cmp #RR_BTN_Y
        bcc _rho_no
        cmp #(RR_BTN_Y+RR_BTN_H)
        bcs _rho_no
        lda mouse_x
        cmp #<RR_OK_X
        bcc _rho_no
        cmp #<(RR_OK_X+RR_OK_W)
        bcs _rho_no
        sec
        rts
_rho_no:
        clc
        rts

rq_hit_clear:
        lda mouse_x+1
        bne _rhc_no
        lda mouse_y
        cmp #RR_BTN_Y
        bcc _rhc_no
        cmp #(RR_BTN_Y+RR_BTN_H)
        bcs _rhc_no
        lda mouse_x
        cmp #<RR_CLR_X
        bcc _rhc_no
        cmp #<(RR_CLR_X+RR_CLR_W)
        bcs _rhc_no
        sec
        rts
_rhc_no:
        clc
        rts

;---------------------------------------------------------------------------------------
; rq_hit_apply - selector / palette grid. carry set = stay open; clear = close.
;---------------------------------------------------------------------------------------
rq_hit_apply:
        lda mouse_x+1
        bne _rha_close          ; the panel is entirely below x=256

        ; --- range selector cells ---
        lda mouse_y
        cmp #RR_SEL_Y
        bcc _rha_panel
        cmp #(RR_SEL_Y+RR_SEL_H)
        bcs _rha_grid
        lda mouse_x
        sec
        sbc #<RR_SEL_X
        bcc _rha_panel
        ldx #0
_rha_sdiv:
        cmp #RR_SEL_CW
        bcc _rha_sgot
        sbc #RR_SEL_CW
        inx
        bra _rha_sdiv
_rha_sgot:
        cpx #RANGE_COUNT
        bcs _rha_panel
        stx cur_range
        lda range_lo,x          ; bead follows the selected range
        sta rq_bead
        sec
        rts

        ; --- palette grid: set lo (left) / hi (right) on the current range ---
_rha_grid:
        lda mouse_y
        sec
        sbc #RR_GRID_Y
        bcc _rha_panel
        ldx #0
_rha_gry:
        cmp #12
        bcc _rha_gotgy
        sbc #12
        inx
        bra _rha_gry
_rha_gotgy:
        cpx #4
        bcs _rha_panel
        stx rq_tmp              ; grid row 0..3
        lda mouse_x
        sec
        sbc #<RR_GRID_X
        bcc _rha_panel
        ldy #0
_rha_grx:
        cmp #12
        bcc _rha_gotgx
        sbc #12
        iny
        bra _rha_grx
_rha_gotgx:
        cpy #16
        bcs _rha_panel
        lda rq_tmp              ; colour = row*16 + col
        asl
        asl
        asl
        asl
        sta rq_tmp
        tya
        ora rq_tmp
        sta rq_bead             ; the indicator shows what you touched
        tay
        ldx cur_range
        cpx #RANGE_COUNT
        bcs _rha_stay
        lda rq_btn
        bne _rha_sethi
        tya                     ; LEFT: low colour
        sta range_lo,x
        bra _rha_norm
_rha_sethi:
        tya                     ; RIGHT: high colour
        sta range_hi,x
_rha_norm:
        lda range_lo,x          ; keep lo <= hi (auto-swap a reversed pick)
        cmp range_hi,x
        bcc _rha_stay
        beq _rha_stay
        tay
        lda range_hi,x
        sta range_lo,x
        tya
        sta range_hi,x
_rha_stay:
        sec
        rts

_rha_panel:
        ; inside the panel rectangle? yes -> ignore (stay open); no -> close
        lda mouse_x
        cmp #<RR_X
        bcc _rha_close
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
; rq_draw_selector - six numbered range cells; the current one highlights.
;---------------------------------------------------------------------------------------
rq_draw_selector:
        lda #0
        sta rq_r
_rds_cell:
        ; x = RR_SEL_X + r*13
        lda rq_r
        asl
        asl
        asl
        clc
        adc rq_r
        clc
        adc rq_r
        clc
        adc rq_r
        clc
        adc rq_r
        clc
        adc rq_r                ; r*13 = r*8 + 5*r
        clc
        adc #<RR_SEL_X
        sta modal_x
        sta rq_gx               ; remember for the number
        lda #0
        sta modal_x+1
        lda #RR_SEL_Y
        sta modal_y
        lda #(RR_SEL_CW-1)
        sta modal_w
        lda #0
        sta modal_w+1
        lda #RR_SEL_H
        sta modal_h
        lda rq_r
        cmp cur_range
        beq _rds_cur
        lda #BTN_FACE
        bra _rds_col
_rds_cur:
        lda #MENU_HILITE_BG     ; current range cell highlighted
_rds_col:
        sta modal_col
        jsr modal_rect

        lda rq_r                ; cell number 1..6
        clc
        adc #'1'
        sta rq_dstr
        lda #0
        sta rq_dstr+1
        lda #<rq_dstr
        sta $FA
        lda #>rq_dstr
        sta $FB
        lda rq_gx
        clc
        adc #3
        sta modal_text_x
        lda #0
        sta modal_text_x+1
        lda #(RR_SEL_Y+2)
        sta modal_text_y
        lda #0
        sta modal_text_col
        jsr modal_draw_text_zp

        inc rq_r
        lda rq_r
        cmp #RANGE_COUNT
        bne _rds_cell
        rts

;---------------------------------------------------------------------------------------
; rq_draw_bead - the colour indicator in the upper right (black frame + colour).
;---------------------------------------------------------------------------------------
rq_draw_bead:
        lda #<RR_IND_X
        sta modal_x
        lda #>RR_IND_X
        sta modal_x+1
        lda #RR_IND_Y
        sta modal_y
        lda #20
        sta modal_w
        lda #0
        sta modal_w+1
        lda #13
        sta modal_h
        lda #ICON_COL           ; black frame
        sta modal_col
        jsr modal_rect
        lda #<(RR_IND_X+1)
        sta modal_x
        lda #>(RR_IND_X+1)
        sta modal_x+1
        lda #(RR_IND_Y+1)
        sta modal_y
        lda #18
        sta modal_w
        lda #0
        sta modal_w+1
        lda #11
        sta modal_h
        lda rq_bead
        sta modal_col
        jsr modal_rect
        rts

;---------------------------------------------------------------------------------------
; rq_draw_grid - the 16x4 palette with lo/hi ticks for the current range
; (black 3x3 at top-left = lo, bottom-right = hi).
;---------------------------------------------------------------------------------------
rq_draw_grid:
        lda #0
        sta rq_c
_rdg_cell:
        ; x = RR_GRID_X + (c & 15)*12 ; y = RR_GRID_Y + (c >> 4)*12
        lda rq_c
        and #$0F
        sta rq_tmp
        asl
        clc
        adc rq_tmp              ; *3
        asl
        asl                     ; *12
        clc
        adc #<RR_GRID_X
        sta modal_x
        sta rq_gx
        lda #0
        sta modal_x+1
        lda rq_c
        lsr
        lsr
        lsr
        lsr
        sta rq_tmp
        asl
        clc
        adc rq_tmp              ; *3
        asl
        asl                     ; *12
        clc
        adc #RR_GRID_Y
        sta modal_y
        sta rq_gy
        lda #11
        sta modal_w
        lda #0
        sta modal_w+1
        lda #11
        sta modal_h
        lda rq_c
        sta modal_col
        jsr modal_rect

        ; lo/hi ticks for the current range
        ldx cur_range
        cpx #RANGE_COUNT
        bcs _rdg_next
        lda range_lo,x
        cmp range_hi,x
        bcs _rdg_next           ; empty range: no ticks
        lda rq_c
        cmp range_lo,x
        bne _rdg_chkhi
        lda rq_gx               ; lo: black tick top-left
        sta modal_x
        lda rq_gy
        sta modal_y
        bra _rdg_tick
_rdg_chkhi:
        cmp range_hi,x
        bne _rdg_next
        lda rq_gx               ; hi: black tick bottom-right
        clc
        adc #8
        sta modal_x
        lda rq_gy
        clc
        adc #8
        sta modal_y
_rdg_tick:
        lda #0
        sta modal_x+1
        lda #3
        sta modal_w
        lda #0
        sta modal_w+1
        lda #3
        sta modal_h
        lda #ICON_COL
        sta modal_col
        jsr modal_rect
_rdg_next:
        inc rq_c
        lda rq_c
        cmp #64
        bne _rdg_cell
        rts

;---------------------------------------------------------------------------------------
; rq_draw_bar - the RANGE BAR: the current range's colours stretched evenly across
; (this is also what a gradient/cycle of the range will look like). Black frame;
; an empty range leaves the bar as bare panel face.
;---------------------------------------------------------------------------------------
rq_draw_bar:
        ; frame
        lda #<(RR_BAR_X-1)
        sta modal_x
        lda #>(RR_BAR_X-1)
        sta modal_x+1
        lda #(RR_BAR_Y-1)
        sta modal_y
        lda #<(RR_BAR_W+2)
        sta modal_w
        lda #>(RR_BAR_W+2)
        sta modal_w+1
        lda #(RR_BAR_H+2)
        sta modal_h
        lda #ICON_COL
        sta modal_col
        jsr modal_rect
        ; interior: panel face (covers the empty-range case)
        lda #<RR_BAR_X
        sta modal_x
        lda #>RR_BAR_X
        sta modal_x+1
        lda #RR_BAR_Y
        sta modal_y
        lda #<RR_BAR_W
        sta modal_w
        lda #>RR_BAR_W
        sta modal_w+1
        lda #RR_BAR_H
        sta modal_h
        lda #BTN_FACE
        sta modal_col
        jsr modal_rect

        ldx cur_range
        cpx #RANGE_COUNT
        bcs _rdb_done
        lda range_lo,x
        cmp range_hi,x
        bcs _rdb_done           ; empty range: bare bar

        ; len = hi - lo + 1 ; cell width = RR_BAR_W / len, remainder spread left
        lda range_hi,x
        sec
        sbc range_lo,x
        clc
        adc #1
        sta rq_len
        lda #<RR_BAR_W
        sta rq_rem              ; RR_BAR_W = 192 fits a byte
        lda #0
        sta rq_cw
_rdb_div:
        lda rq_rem
        cmp rq_len
        bcc _rdb_divdone
        sec
        sbc rq_len
        sta rq_rem
        inc rq_cw
        bra _rdb_div
_rdb_divdone:
        lda range_lo,x
        sta rq_c                ; running colour
        lda #<RR_BAR_X
        sta rq_gx               ; running x (max 240, fits a byte)
_rdb_seg:
        lda rq_gx
        sta modal_x
        lda #0
        sta modal_x+1
        lda #RR_BAR_Y
        sta modal_y
        lda rq_cw
        ldy rq_rem              ; first 'remainder' segments are one pixel wider
        beq _rdb_w
        clc
        adc #1
        dec rq_rem
_rdb_w:
        sta modal_w
        sta rq_tmp
        lda #0
        sta modal_w+1
        lda #RR_BAR_H
        sta modal_h
        lda rq_c
        sta modal_col
        jsr modal_rect
        lda rq_gx
        clc
        adc rq_tmp
        sta rq_gx
        ldx cur_range
        lda rq_c
        cmp range_hi,x
        beq _rdb_done
        inc rq_c
        bra _rdb_seg
_rdb_done:
        rts

rq_title:       .text "Color Ranges", 0
rq_clear:       .text "Clear", 0
rq_ok:          .text "Ok", 0

rq_btn:         .byte 0
rq_r:           .byte 0
rq_c:           .byte 0
rq_tmp:         .byte 0
rq_gx:          .byte 0
rq_gy:          .byte 0
rq_bead:        .byte 0
rq_len:         .byte 0
rq_cw:          .byte 0
rq_rem:         .byte 0
rq_dstr:        .byte 0, 0

        .cerror * > OVR_WINDOW_ADDR + OVR_WINDOW_SIZE, "range requester exceeds OVR_WINDOW_SIZE"
        .fill OVR_WINDOW_ADDR + OVR_WINDOW_SIZE - *, 0
