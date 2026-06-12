;=======================================================================================
; paint/canvas.asm - Drawing onto the 320x200 bitmap canvas.
;
; Dotted Freehand stamps once at each sampled mouse position ("splats").
; Continuous Freehand interpolates between samples with Bresenham so a fast drag
; leaves an unbroken trail instead of spaced dots.
;=======================================================================================

;---------------------------------------------------------------------------------------
; brush_splat - stamp the current brush at the sampled mouse position only.
; This is the DPaint Dotted Freehand feel: fast cursor motion naturally leaves gaps.
;---------------------------------------------------------------------------------------
brush_splat:
        lda mouse_x
        sta dab_x
        lda mouse_x+1
        sta dab_x+1
        lda mouse_y
        sta dab_y
        jmp brush_splat_dab

brush_splat_cur:
        lda cur_cx
        sta dab_x
        lda cur_cx+1
        sta dab_x+1
        lda cur_cy
        sta dab_y
        ; fall through

brush_splat_dab:
        lda stroke_active
        beq _bsp_first
        lda dab_x
        cmp last_x
        bne _bsp_stamp
        lda dab_x+1
        cmp last_x+1
        bne _bsp_stamp
        lda dab_y
        cmp last_y
        bne _bsp_stamp
        rts
_bsp_first:
        lda #1
        sta stroke_active
_bsp_stamp:
        jsr brush_dab
        jmp bs_save_dab_last

;---------------------------------------------------------------------------------------
; brush_stroke - extend the current freehand stroke to the mouse position.
; First call of a stroke just stamps once; later calls interpolate from last.
;---------------------------------------------------------------------------------------
brush_stroke:
        lda stroke_active
        bne _bs_cont

        ; --- first point of a new stroke ---
        lda #1
        sta stroke_active
        lda mouse_x
        sta dab_x
        lda mouse_x+1
        sta dab_x+1
        lda mouse_y
        sta dab_y
        jsr brush_dab
        jmp bs_save_last

_bs_cont:
        ; dx / dy = mouse - last  (always within the per-frame clamp, fits a
        ; signed byte; the low byte of the 16-bit subtraction is exact here).
        sec
        lda mouse_x
        sbc last_x
        sta bs_dx
        sec
        lda mouse_y
        sbc last_y
        sta bs_dy

        ; |dx|, sign sx
        lda bs_dx
        bpl _bs_dx_pos
        eor #$FF
        clc
        adc #1
        sta bs_adx
        lda #$FF
        sta bs_sx
        bra _bs_dy
_bs_dx_pos:
        sta bs_adx
        lda #$01
        sta bs_sx
_bs_dy:
        ; |dy|, sign sy
        lda bs_dy
        bpl _bs_dy_pos
        eor #$FF
        clc
        adc #1
        sta bs_ady
        lda #$FF
        sta bs_sy
        bra _bs_check
_bs_dy_pos:
        sta bs_ady
        lda #$01
        sta bs_sy
_bs_check:
        ; no movement this frame -> nothing to draw
        lda bs_adx
        ora bs_ady
        bne _bs_have
        jmp bs_save_last
_bs_have:
        ; current walking point starts at last
        lda last_x
        sta dab_x
        lda last_x+1
        sta dab_x+1
        lda last_y
        sta dab_y

        lda bs_adx
        cmp bs_ady
        bcs _bs_xmajor
        jmp _bs_ymajor

;--- X is the major axis ---
_bs_xmajor:
        lda bs_adx
        lsr
        sta bs_err
        ldx bs_adx
_bs_xloop:
        jsr bs_step_x
        lda bs_err
        sec
        sbc bs_ady
        sta bs_err
        bpl _bs_xnoy
        jsr bs_step_y
        lda bs_err
        clc
        adc bs_adx
        sta bs_err
_bs_xnoy:
        phx                     ; X is the loop counter; brush_dab clobbers it
        jsr brush_dab           ; (esp. via mag_setptr's ldx in magnify mode)
        plx
        dex
        bne _bs_xloop
        jmp bs_save_last

;--- Y is the major axis ---
_bs_ymajor:
        lda bs_ady
        lsr
        sta bs_err
        ldx bs_ady
_bs_yloop:
        jsr bs_step_y
        lda bs_err
        sec
        sbc bs_adx
        sta bs_err
        bpl _bs_ynox
        jsr bs_step_x
        lda bs_err
        clc
        adc bs_ady
        sta bs_err
_bs_ynox:
        phx                     ; X is the loop counter; brush_dab clobbers it
        jsr brush_dab
        plx
        dex
        bne _bs_yloop
        ; fall through

;---------------------------------------------------------------------------------------
; bs_save_last - remember the mouse position as the stroke's last point
;---------------------------------------------------------------------------------------
bs_save_last:
        lda mouse_x
        sta last_x
        lda mouse_x+1
        sta last_x+1
        lda mouse_y
        sta last_y
        rts

bs_save_dab_last:
        lda dab_x
        sta last_x
        lda dab_x+1
        sta last_x+1
        lda dab_y
        sta last_y
        rts

;---------------------------------------------------------------------------------------
; bs_step_x / bs_step_y - advance the walking point one pixel along the sign
;---------------------------------------------------------------------------------------
bs_step_x:
        lda bs_sx
        bmi _bsx_dec
        inc dab_x
        bne +
        inc dab_x+1
+       rts
_bsx_dec:
        lda dab_x
        bne +
        dec dab_x+1
+       dec dab_x
        rts

bs_step_y:
        lda bs_sy
        bmi _bsy_dec
        inc dab_y
        rts
_bsy_dec:
        dec dab_y
        rts

;---------------------------------------------------------------------------------------
; brush_dab - lay the selected built-in/custom brush at (dab_x, dab_y).
;---------------------------------------------------------------------------------------
brush_dab:
        lda brush_paint_mode
        cmp #BPM_SMEAR          ; Smear (F4): the brush drags canvas colours
        bne _bd_notsmear
        jmp smear_dab
_bd_notsmear:
        cmp #BPM_SHADE          ; Shade (F5): step range colours under the brush
        bne _bd_notshade
        jmp shade_dab
_bd_notshade:
        cmp #BPM_BLEND          ; Blend (F6): smear, but averaging via the mix LUT
        bne _bd_notblend
        jmp blend_dab
_bd_notblend:
        cmp #BPM_SMOOTH         ; Smooth (F8): neighbour-average under the brush
        bne _bd_notsmooth
        jmp smooth_dab
_bd_notsmooth:
        cmp #BPM_MIX            ; Mix (F9): brush colour mixes 50/50 with the page
        bne _bd_notmix
        jmp mix_dab
_bd_notmix:
        cmp #BPM_CYCLE          ; Cycle (F7): advance the cycle colour, then paint
        bne _bd_dispatch
        jsr cycle_advance_color
_bd_dispatch:
        lda brush_shape
        cmp #BRUSH_CUSTOM
        beq _bd_custom
        cmp #BRUSH_SQUARE
        beq _bd_square
        cmp #BRUSH_SPARSE
        beq _bd_sparse

        lda brush_size
        bne _bd_circle

        lda dab_x
        sta plot_x
        lda dab_x+1
        sta plot_x+1
        lda dab_y
        sta plot_y
        lda draw_color
        sta plot_col
        jsr canvas_plot         ; paint-layer seam -> active backend (fcm8_plot)
        lda sym_on
        beq _bd_done
        jsr bd_mirror_dabx      ; plot_x = CANVAS_X1 - dab_x
        lda dab_y
        sta plot_y
        lda draw_color
        sta plot_col
        jsr canvas_plot
_bd_done:
        rts
_bd_custom:
        jmp custom_brush_dab

_bd_circle:
        lda dab_x
        sta circ_cx
        lda dab_x+1
        sta circ_cx+1
        lda dab_y
        sta circ_cy
        lda brush_size
        sta circ_r
        lda draw_color
        sta circ_col
        lda #0
        sta circ_grad
        sec                     ; filled
        jsr draw_circle
        lda sym_on
        beq _bd_done2
        jsr bd_mirror_dabx_w    ; circ_cx = CANVAS_X1 - dab_x (16-bit)
        lda dab_y
        sta circ_cy
        lda brush_size
        sta circ_r
        lda draw_color
        sta circ_col
        lda #0
        sta circ_grad
        sec
        jsr draw_circle
_bd_done2:
        rts

_bd_square:
        jsr bd_load_dab_center
        lda brush_size
        cmp #4
        beq _bd_square_block2
        jsr bd_square_center
        bra _bd_square_mirror
_bd_square_block2:
        jsr bd_block2_center
_bd_square_mirror:
        lda sym_on
        beq _bd_square_done
        jsr bd_load_mirror_center
        lda brush_size
        cmp #4
        beq _bd_square_block2_m
        jsr bd_square_center
        bra _bd_square_done
_bd_square_block2_m:
        jsr bd_block2_center
_bd_square_done:
        rts

_bd_sparse:
        jsr bd_load_dab_center
        jsr bd_sparse_center
        lda sym_on
        beq _bd_sparse_done
        jsr bd_load_mirror_center
        jsr bd_sparse_center
_bd_sparse_done:
        rts

;---------------------------------------------------------------------------------------
; custom_brush_dab - render the current custom brush from Attic at dab_x/dab_y.
; The brush is stored row-major, one byte per pixel. Pixels matching the transparent
; colour latched at pickup are skipped; all other pixels keep their original colour.
;---------------------------------------------------------------------------------------
custom_brush_dab:
        lda custom_brush_valid
        bne +
        rts
+
        jsr cb_set_ptr

        sec
        lda dab_x
        sbc custom_brush_hx
        sta cb_base_x
        lda dab_x+1
        sbc custom_brush_hx+1
        sta cb_base_x+1
        sec
        lda dab_y
        sbc custom_brush_hy
        sta cb_base_y

        lda custom_brush_h
        sta cb_rows
        lda #0
        sta cb_row
_cbd_row:
        lda cb_base_x
        sta cb_px
        lda cb_base_x+1
        sta cb_px+1
        lda cb_base_y
        clc
        adc cb_row
        sta cb_py
        lda custom_brush_w
        sta cb_cols
        lda custom_brush_w+1
        sta cb_cols+1
_cbd_col:
        ldz #0
        lda [CB_PTR],z
        sta cb_colval
        jsr cb_ptr_inc
        lda brush_paint_mode
        cmp #BPM_REPLC          ; Replc (F3): original form, NO transparency
        beq _cbd_draw
        lda cb_colval
        cmp custom_brush_trans
        beq _cbd_skip
        lda brush_paint_mode
        cmp #BPM_COLOR          ; Color (F2): the brush SHAPE in the current FG
        beq _cbd_fg
        cmp #BPM_CYCLE          ; Cycle (F7): the shape in the cycling colour
        bne _cbd_draw           ; Matte (F1) and others keep the brush colours
        lda draw_color
        bra _cbd_setcol
_cbd_fg:
        lda cur_fg
_cbd_setcol:
        sta cb_colval
_cbd_draw:
        lda cb_px
        sta plot_x
        lda cb_px+1
        sta plot_x+1
        lda cb_py
        sta plot_y
        lda cb_colval
        sta plot_col
        jsr canvas_plot
        lda sym_on
        beq _cbd_skip
        sec
        lda #<CANVAS_X1
        sbc cb_px
        sta plot_x
        lda #>CANVAS_X1
        sbc cb_px+1
        sta plot_x+1
        lda cb_py
        sta plot_y
        lda cb_colval
        sta plot_col
        jsr canvas_plot
_cbd_skip:
        inc cb_px
        bne +
        inc cb_px+1
+       jsr cb_dec_cols
        bne _cbd_col
        inc cb_row
        dec cb_rows
        bne _cbd_row
        rts

cb_set_ptr:
        lda #<ATTIC_CUSTOM_BRUSH_ADDR
        sta CB_PTR
        lda #>ATTIC_CUSTOM_BRUSH_ADDR
        sta CB_PTR+1
        lda #ATTIC_CUSTOM_BRUSH_BANK
        sta CB_PTR+2
        lda #(ATTIC_CUSTOM_BRUSH_PHYS >> 24)
        sta CB_PTR+3
        rts

cb_ptr_inc:
        inc CB_PTR
        bne +
        inc CB_PTR+1
        bne +
        inc CB_PTR+2
+       rts

cb_dec_cols:
        sec
        lda cb_cols
        sbc #1
        sta cb_cols
        lda cb_cols+1
        sbc #0
        sta cb_cols+1
        lda cb_cols
        ora cb_cols+1
        rts

bd_load_dab_center:
        lda dab_x
        sta bd_cx
        lda dab_x+1
        sta bd_cx+1
        lda dab_y
        sta bd_cy
        rts

bd_load_mirror_center:
        sec
        lda #<CANVAS_X1
        sbc dab_x
        sta bd_cx
        lda #>CANVAS_X1
        sbc dab_x+1
        sta bd_cx+1
        lda dab_y
        sta bd_cy
        rts

bd_square_center:
        lda brush_size
        sta bd_radius
        asl
        clc
        adc #1
        sta bd_side

        lda bd_cy
        sec
        sbc bd_radius
        sta bd_py
        lda bd_side
        sta bd_rows
_bdsq_y:
        sec
        lda bd_cx
        sbc bd_radius
        sta bd_px
        lda bd_cx+1
        sbc #0
        sta bd_px+1
        lda bd_side
        sta bd_cols
_bdsq_x:
        lda bd_px
        sta plot_x
        lda bd_px+1
        sta plot_x+1
        lda bd_py
        sta plot_y
        lda draw_color
        sta plot_col
        jsr canvas_plot
        inc bd_px
        bne +
        inc bd_px+1
+       dec bd_cols
        bne _bdsq_x
        inc bd_py
        dec bd_rows
        bne _bdsq_y
        rts

bd_block2_center:
        lda bd_cy
        sta bd_py
        lda #2
        sta bd_rows
_bdb2_y:
        lda bd_cx
        sta bd_px
        lda bd_cx+1
        sta bd_px+1
        lda #2
        sta bd_cols
_bdb2_x:
        lda bd_px
        sta plot_x
        lda bd_px+1
        sta plot_x+1
        lda bd_py
        sta plot_y
        lda draw_color
        sta plot_col
        jsr canvas_plot
        inc bd_px
        bne +
        inc bd_px+1
+       dec bd_cols
        bne _bdb2_x
        inc bd_py
        dec bd_rows
        bne _bdb2_y
        rts

bd_sparse_center:
        lda brush_size
        cmp #2
        beq _bdsp_plus
        cmp #1
        beq _bdsp_random
        ldx #0
_bdsp_three:
        lda bd_sparse0_dx,x
        sta bd_offx
        lda bd_sparse0_dy,x
        sta bd_offy
        phx
        jsr bd_plot_offset
        plx
        inx
        cpx #3
        bne _bdsp_three
        rts
_bdsp_random:
        ldx #0
_bdsp_random_loop:
        lda bd_sparse1_dx,x
        sta bd_offx
        lda bd_sparse1_dy,x
        sta bd_offy
        phx
        jsr bd_plot_offset
        plx
        inx
        cpx #4
        bne _bdsp_random_loop
        rts
_bdsp_plus:
        ldx #0
_bdsp_plus_loop:
        lda bd_plus_dx,x
        sta bd_offx
        lda bd_plus_dy,x
        sta bd_offy
        phx
        jsr bd_plot_offset
        plx
        inx
        cpx #5
        bne _bdsp_plus_loop
        rts

bd_plot_offset:
        lda bd_offx
        bpl _bdpo_xpos
        clc
        lda bd_cx
        adc bd_offx
        sta plot_x
        lda bd_cx+1
        adc #$FF
        sta plot_x+1
        bra _bdpo_y
_bdpo_xpos:
        clc
        lda bd_cx
        adc bd_offx
        sta plot_x
        lda bd_cx+1
        adc #0
        sta plot_x+1
_bdpo_y:
        clc
        lda bd_cy
        adc bd_offy
        sta plot_y
        lda draw_color
        sta plot_col
        jmp canvas_plot

; bd_mirror_dabx  - plot_x  = CANVAS_X1 - dab_x  (mirror across vertical centre)
bd_mirror_dabx:
        sec
        lda #<CANVAS_X1
        sbc dab_x
        sta plot_x
        lda #>CANVAS_X1
        sbc dab_x+1
        sta plot_x+1
        rts
; bd_mirror_dabx_w - circ_cx = CANVAS_X1 - dab_x
bd_mirror_dabx_w:
        sec
        lda #<CANVAS_X1
        sbc dab_x
        sta circ_cx
        lda #>CANVAS_X1
        sbc dab_x+1
        sta circ_cx+1
        rts

;---------------------------------------------------------------------------------------
; Stroke state
;---------------------------------------------------------------------------------------
stroke_active:  .byte 0
last_x:         .word 0
last_y:         .byte 0
dab_x:          .word 0
dab_y:          .byte 0
bs_dx:          .byte 0
bs_dy:          .byte 0
bs_adx:         .byte 0
bs_ady:         .byte 0
bs_sx:          .byte 0
bs_sy:          .byte 0
bs_err:         .byte 0
bd_cx:          .word 0
bd_cy:          .byte 0
bd_radius:      .byte 0
bd_side:        .byte 0
bd_rows:        .byte 0
bd_cols:        .byte 0
bd_px:          .word 0
bd_py:          .byte 0
bd_offx:        .byte 0
bd_offy:        .byte 0
cb_base_x:      .word 0
cb_base_y:      .byte 0
cb_px:          .word 0
cb_py:          .byte 0
cb_rows:        .byte 0
cb_row:         .byte 0
cb_cols:        .word 0
cb_colval:      .byte 0

bd_sparse0_dx:  .byte $FF, $01, $00             ; three-dot brush
bd_sparse0_dy:  .byte $00, $FF, $02
bd_sparse1_dx:  .byte $FE, $01, $FF, $03        ; four scattered dots
bd_sparse1_dy:  .byte $FF, $00, $02, $01
bd_plus_dx:     .byte $00, $FF, $01, $00, $00
bd_plus_dy:     .byte $00, $00, $00, $FF, $01

;=======================================================================================
; smear_dab - Mode>Smear (F4): each footprint pixel at P copies the canvas colour
; from P - delta, where delta is the step from the previous dab (consecutive
; brush_stroke dabs are 1 px apart, so colours get dragged along the stroke). A jump
; of more than 2 px starts a fresh smear (delta 0 = pixel copies itself = no-op).
; Built-in brushes use a square footprint of the brush size (round approximated);
; the custom brush uses its non-transparent pixel mask. Brush colour is irrelevant.
; Works inside magnify for free: get_pixel reads the source, canvas_plot commits
; through the redirect. Writes are clipped by the caller's canvas clip window.
;=======================================================================================
smear_dab:
        lda #0                  ; per-pixel op = smear copy
        sta sm_mode
        bra sm_delta_walk
blend_dab:
        lda #2                  ; per-pixel op = blend (average via mixlut)
        sta sm_mode
sm_delta_walk:
        ; delta = dab - previous dab; remember the new position
        sec
        lda dab_x
        sbc sm_px
        sta sm_dx
        lda dab_x+1
        sbc sm_px+1
        sta sm_tmp              ; high byte of the 16-bit x difference
        sec
        lda dab_y
        sbc sm_py
        sta sm_dy
        lda dab_x
        sta sm_px
        lda dab_x+1
        sta sm_px+1
        lda dab_y
        sta sm_py
        ; continuity: |dx| <= 2 (16-bit aware) and |dy| <= 2, else fresh smear
        lda sm_tmp
        beq _sm_dxpos
        cmp #$FF
        bne _sm_fresh
        lda sm_dx               ; negative dx: only $FE/$FF qualify
        cmp #$FE
        bcs _sm_chky
        bra _sm_fresh
_sm_dxpos:
        lda sm_dx               ; positive dx: only 0..2 qualify
        cmp #3
        bcc _sm_chky
_sm_fresh:
        lda #0
        sta sm_dx
        sta sm_dy
        bra sm_shape_walk
_sm_chky:
        lda sm_dy
        cmp #3
        bcc sm_shape_walk           ; 0..2
        cmp #$FE
        bcs sm_shape_walk           ; -1/-2
        bra _sm_fresh
sm_shape_walk:
        lda brush_shape
        cmp #BRUSH_CUSTOM
        beq _sm_custom

        ; --- built-in: square footprint, side = brush_size*2 + 1, iterated AWAY
        ; from the stroke delta so a dab never reads a pixel it already wrote.
        ; (Reading freshly-written pixels cascaded the trailing-edge colour
        ; through the whole footprint - the "solid background pipe" smear bug.)
        lda brush_size
        asl
        clc
        adc #1
        sta sm_side
        ; x run: default left-to-right from the left edge
        sec
        lda dab_x
        sbc brush_size
        sta sm_xs
        lda dab_x+1
        sbc #0
        sta sm_xs+1
        lda #1
        sta sm_xstep
        lda sm_dx
        bmi _smq_ydir           ; moving left: ascending x is safe
        beq _smq_ydir
        clc                     ; moving right: start at the RIGHT edge, step left
        lda dab_x
        adc brush_size
        sta sm_xs
        lda dab_x+1
        adc #0
        sta sm_xs+1
        lda #$FF
        sta sm_xstep
_smq_ydir:
        sec
        lda dab_y
        sbc brush_size
        sta sm_ys
        lda #1
        sta sm_ystep
        lda sm_dy
        bmi _smq_go
        beq _smq_go
        clc                     ; moving down: start at the BOTTOM row, step up
        lda dab_y
        adc brush_size
        sta sm_ys
        lda #$FF
        sta sm_ystep
_smq_go:
        lda sm_ys
        sta sm_cy
        lda #0
        sta sm_j
_smq_row:
        lda sm_xs
        sta sm_cx
        lda sm_xs+1
        sta sm_cx+1
        lda #0
        sta sm_i
_smq_col:
        jsr sm_pixel_op
        ldx #0                  ; sm_cx += sign-extended sm_xstep
        lda sm_xstep
        bpl +
        ldx #$FF
+       clc
        adc sm_cx
        sta sm_cx
        txa
        adc sm_cx+1
        sta sm_cx+1
        inc sm_i
        lda sm_i
        cmp sm_side
        bne _smq_col
        clc
        lda sm_cy
        adc sm_ystep
        sta sm_cy
        inc sm_j
        lda sm_j
        cmp sm_side
        bne _smq_row
        rts

        ; --- custom brush: walk the non-transparent mask pixels, same anti-cascade
        ; direction rules (row pointer steps +/- the brush stride) ---
_sm_custom:
        lda custom_brush_valid
        bne +
        rts
+       jsr cb_set_ptr          ; CB_PTR = brush data base (bank/MB fixed)
        sec
        lda dab_x
        sbc custom_brush_hx
        sta cb_base_x
        lda dab_x+1
        sbc custom_brush_hx+1
        sta cb_base_x+1
        sec
        lda dab_y
        sbc custom_brush_hy
        sta cb_base_y

        ; rows: default top-down from the first data row
        lda CB_PTR
        sta cbr_lo
        lda CB_PTR+1
        sta cbr_hi
        lda cb_base_y
        sta sm_cy
        lda #1
        sta sm_ystep
        lda sm_dy
        bmi _smc_rows
        beq _smc_rows
        ; moving down: start at the LAST row, step upwards
        lda custom_brush_h
        sec
        sbc #1
        sta MULTINA
        lda #0
        sta MULTINA+1
        sta MULTINA+2
        sta MULTINA+3
        lda custom_brush_w
        sta MULTINB
        lda custom_brush_w+1
        sta MULTINB+1
        lda #0
        sta MULTINB+2
        sta MULTINB+3
        clc
        lda cbr_lo
        adc MULTOUT
        sta cbr_lo
        lda cbr_hi
        adc MULTOUT+1
        sta cbr_hi
        clc
        lda cb_base_y
        adc custom_brush_h
        sec
        sbc #1
        sta sm_cy
        lda #$FF
        sta sm_ystep
_smc_rows:
        lda custom_brush_h
        sta cb_rows
_smc_row:
        ; column run for this row
        lda cbr_lo
        sta CB_PTR
        lda cbr_hi
        sta CB_PTR+1
        lda cb_base_x
        sta cb_px
        lda cb_base_x+1
        sta cb_px+1
        lda #1
        sta sm_xstep
        lda sm_dx
        bmi _smc_cols
        beq _smc_cols
        ; moving right: start at the row's LAST pixel, step left
        clc
        lda CB_PTR
        adc custom_brush_w
        sta CB_PTR
        lda CB_PTR+1
        adc custom_brush_w+1
        sta CB_PTR+1
        jsr cb_ptr_dec
        clc
        lda cb_px
        adc custom_brush_w
        sta cb_px
        lda cb_px+1
        adc custom_brush_w+1
        sta cb_px+1
        sec
        lda cb_px
        sbc #1
        sta cb_px
        lda cb_px+1
        sbc #0
        sta cb_px+1
        lda #$FF
        sta sm_xstep
_smc_cols:
        lda custom_brush_w
        sta cb_cols
        lda custom_brush_w+1
        sta cb_cols+1
_smc_col:
        ldz #0
        lda [CB_PTR],z
        cmp custom_brush_trans
        beq _smc_skip           ; outside the brush mask
        sta sm_mixcol           ; Mix: each brush pixel mixes its own colour
        lda cb_px
        sta sm_cx
        lda cb_px+1
        sta sm_cx+1
        jsr sm_pixel_op
_smc_skip:
        lda sm_xstep
        bmi _smc_back
        jsr cb_ptr_inc
        inc cb_px
        bne _smc_cnt
        inc cb_px+1
        bra _smc_cnt
_smc_back:
        jsr cb_ptr_dec
        lda cb_px
        bne +
        dec cb_px+1
+       dec cb_px
_smc_cnt:
        lda cb_cols
        bne +
        dec cb_cols+1
+       dec cb_cols
        lda cb_cols
        ora cb_cols+1
        bne _smc_col
        ; next row: row pointer +/- stride, y += ystep
        lda sm_ystep
        bmi _smc_rowup
        clc
        lda cbr_lo
        adc custom_brush_w
        sta cbr_lo
        lda cbr_hi
        adc custom_brush_w+1
        sta cbr_hi
        bra _smc_rowy
_smc_rowup:
        sec
        lda cbr_lo
        sbc custom_brush_w
        sta cbr_lo
        lda cbr_hi
        sbc custom_brush_w+1
        sta cbr_hi
_smc_rowy:
        clc
        lda sm_cy
        adc sm_ystep
        sta sm_cy
        dec cb_rows
        bne _smc_row
        rts

; cb_ptr_dec - step the custom-brush data pointer back one byte (data never
; crosses the Attic bank, so two bytes suffice)
cb_ptr_dec:
        lda CB_PTR
        bne +
        dec CB_PTR+1
+       dec CB_PTR
        rts

; sm_pixel_op - per-footprint-pixel operation, selected by sm_mode:
;   0 = smear copy: canvas[sm_cx,sm_cy] = canvas[sm_cx - sm_dx, sm_cy - sm_dy]
;       (skipped when the source falls outside the canvas - edges do not smear)
;   1 = shade step: a range colour at (sm_cx,sm_cy) moves one step up (left button)
;       or down (right button) within the selected range, saturating at the ends
sm_pixel_op:
        lda sm_mode
        beq sm_copy_pixel       ; 0 = smear copy
        cmp #2
        beq sm_copy_pixel       ; 2 = blend (same source math; differs at the write)
        cmp #1
        bne +
        jmp sm_shade_pixel      ; 1 = shade
+       cmp #3
        bne +
        jmp sm_mix_pixel        ; 3 = mix
+       jmp sm_smooth_pixel     ; 4 = smooth

sm_copy_pixel:
        jsr ab_next             ; smear AND blend: STOCHASTIC ~50% per pixel -
        lsr                     ; the DPaint crunchy feel, and it keeps repeated
        bcc _smcp_skip          ; blending gentle instead of racing to a black hole
_smcp_go:
        ; source x = sm_cx - sign-extended sm_dx
        ldx #0
        lda sm_dx
        bpl +
        ldx #$FF
+       stx sm_tmp
        sec
        lda sm_cx
        sbc sm_dx
        sta plot_x
        lda sm_cx+1
        sbc sm_tmp
        sta plot_x+1
        bmi _smcp_skip          ; source left of the canvas
        cmp #>(CANVAS_X1+1)
        bcc _smcp_y
        bne _smcp_skip
        lda plot_x
        cmp #<(CANVAS_X1+1)
        bcs _smcp_skip
_smcp_y:
        ; source y = sm_cy - sign-extended sm_dy (8-bit)
        ldx #0
        lda sm_dy
        bpl +
        ldx #$FF
+       stx sm_tmp
        sec
        lda sm_cy
        sbc sm_dy
        tay                     ; candidate source y
        lda sm_tmp
        beq _smcp_ypos
        ; negative dy: y grew; reject wrap past the bottom
        cpy #200
        bcs _smcp_skip
        bra _smcp_read
_smcp_ypos:
        ; positive dy: y shrank; reject borrow above the top
        bcc _smcp_skip
        cpy #200
        bcs _smcp_skip
_smcp_read:
        sty plot_y
        jsr get_pixel
        sta sm_col              ; colour one stroke-step behind
        lda sm_cx
        sta plot_x
        lda sm_cx+1
        sta plot_x+1
        lda sm_cy
        sta plot_y
        lda sm_mode
        beq _smcp_write         ; smear: copy the source colour as-is
        jsr get_pixel           ; blend: nearest palette colour to avg(src, dest)
        sta sm_tmp
        lda sm_col
        jsr mix_lookup
        sta sm_col
_smcp_write:
        lda sm_col
        sta plot_col
        jsr canvas_plot
_smcp_skip:
        rts

;---------------------------------------------------------------------------------------
; Smear state
;---------------------------------------------------------------------------------------
sm_px:          .word 0         ; previous dab position
sm_py:          .byte 0
sm_dx:          .byte 0         ; stroke step (signed, |v| <= 2 or reset to 0)
sm_dy:          .byte 0
sm_tmp:         .byte 0
sm_x0:          .word 0         ; square footprint origin
sm_y0:          .byte 0
sm_side:        .byte 0
sm_i:           .byte 0
sm_j:           .byte 0
sm_cx:          .word 0         ; current footprint pixel
sm_cy:          .byte 0
sm_col:         .byte 0
sm_mode:        .byte 0         ; 0 = smear copy, 1 = shade step

;=======================================================================================
; shade_dab - Mode>Shade (F5): walk the brush footprint stepping range colours.
; No stroke delta needed; reuses the smear footprint walkers via sm_mode=1.
;=======================================================================================
shade_dab:
        ldx cur_range
        bmi _shd_done           ; no range selected
        cpx #RANGE_COUNT
        bcs _shd_done
        lda range_lo,x
        cmp range_hi,x
        bcs _shd_done           ; empty range
        lda #1
        sta sm_mode
        jmp sm_shape_walk
_shd_done:
        rts

; sm_shade_pixel - the per-pixel shade step (called from sm_pixel_op)
sm_shade_pixel:
        lda sm_cx
        sta plot_x
        lda sm_cx+1
        sta plot_x+1
        lda sm_cy
        sta plot_y
        jsr get_pixel           ; A = colour under the brush
        ldx cur_range
        cmp range_lo,x
        bcc _ssp_done           ; outside the range: untouched (manual)
        cmp range_hi,x
        beq _ssp_in
        bcs _ssp_done
_ssp_in:
        tay
        lda mouse_buttons
        and #MOUSE_BUTTON_RIGHT
        bne _ssp_down
        tya                     ; left button: next-higher, saturate at hi
        cmp range_hi,x
        bcs _ssp_done
        iny
        bra _ssp_store
_ssp_down:
        tya                     ; right button: next-lower, saturate at lo
        cmp range_lo,x
        beq _ssp_done
        dey
_ssp_store:
        sty plot_col            ; plot_x/y still hold the pixel position
        jsr canvas_plot
_ssp_done:
        rts

;=======================================================================================
; cycle_advance_color - Mode>Cycle (F7): one range step per dab -> draw_color.
; Plain colour when no range is selected or the FG is outside it (manual).
;=======================================================================================
cycle_advance_color:
        ldx cur_range
        bmi _cac_done
        cpx #RANGE_COUNT
        bcs _cac_done
        lda range_lo,x
        cmp range_hi,x
        bcs _cac_done           ; empty range
        lda cur_fg
        cmp range_lo,x
        bcc _cac_done
        cmp range_hi,x
        beq _cac_go
        bcs _cac_done
_cac_go:
        lda cyc_color           ; step lo..hi inclusive, wrapping
        cmp range_lo,x
        bcc _cac_reset
        cmp range_hi,x
        bcs _cac_reset
        inc cyc_color
        bra _cac_set
_cac_reset:
        lda range_lo,x
        sta cyc_color
_cac_set:
        lda cyc_color
        sta draw_color
_cac_done:
        rts

;=======================================================================================
; range_select_for_fg - manual: "a range is selected if one of its members is
; selected". The first range containing cur_fg becomes current; otherwise the
; selection is kept (so a requester/key choice survives unrelated colour picks).
;=======================================================================================
range_select_for_fg:
        ldx #0
_rsf_loop:
        lda range_lo,x
        cmp range_hi,x
        bcs _rsf_next           ; empty range
        lda cur_fg
        cmp range_lo,x
        bcc _rsf_next
        cmp range_hi,x
        beq _rsf_hit
        bcs _rsf_next
_rsf_hit:
        stx cur_range
        rts
_rsf_next:
        inx
        cpx #RANGE_COUNT
        bcc _rsf_loop
        rts

;=======================================================================================
; mix_dab / smooth_dab - footprint-walk entries for the LUT-based modes.
;=======================================================================================
mix_dab:
        lda draw_color          ; built-in brushes mix the active draw colour;
        sta sm_mixcol           ; the custom-brush walk overrides per brush pixel
        lda #3
        sta sm_mode
        jmp sm_shape_walk

smooth_dab:
        lda #4
        sta sm_mode
        jmp sm_shape_walk

; sm_mix_pixel - canvas[P] = mixlut[brush colour][canvas[P]]
sm_mix_pixel:
        lda sm_cx
        sta plot_x
        lda sm_cx+1
        sta plot_x+1
        lda sm_cy
        sta plot_y
        jsr get_pixel
        sta sm_tmp
        lda sm_mixcol
        jsr mix_lookup
        sta plot_col
        lda sm_cx               ; mix_lookup borrowed PTR; restore the write coords
        sta plot_x
        lda sm_cx+1
        sta plot_x+1
        lda sm_cy
        sta plot_y
        jmp canvas_plot

; sm_smooth_pixel - canvas[P] = mix(mix(left,right), mix(up,down)); pixels on the
; canvas border are left untouched so every neighbour read stays on the canvas.
sm_smooth_pixel:
        lda sm_cx+1
        bne _ssm_xhi
        lda sm_cx
        beq _ssm_done           ; x == 0
        bra _ssm_ychk
_ssm_xhi:
        lda sm_cx
        cmp #<CANVAS_X1
        beq _ssm_done           ; x == CANVAS_X1 (high byte is already 1 here)
_ssm_ychk:
        lda sm_cy
        cmp #CANVAS_Y0
        beq _ssm_done
        cmp #CANVAS_Y1
        beq _ssm_done
        ; m1 = mix(left, right)
        sec
        lda sm_cx
        sbc #1
        sta plot_x
        lda sm_cx+1
        sbc #0
        sta plot_x+1
        lda sm_cy
        sta plot_y
        jsr get_pixel
        sta sm_n1
        clc
        lda sm_cx
        adc #1
        sta plot_x
        lda sm_cx+1
        adc #0
        sta plot_x+1
        jsr get_pixel
        sta sm_tmp
        lda sm_n1
        jsr mix_lookup
        sta sm_n1
        ; m2 = mix(up, down)
        lda sm_cx
        sta plot_x
        lda sm_cx+1
        sta plot_x+1
        lda sm_cy
        sec
        sbc #1
        sta plot_y
        jsr get_pixel
        sta sm_n2
        lda sm_cx               ; plot_x survives get_pixel, not mix_lookup - re-set
        sta plot_x
        lda sm_cx+1
        sta plot_x+1
        lda sm_cy
        clc
        adc #1
        sta plot_y
        jsr get_pixel
        sta sm_tmp
        lda sm_n2
        jsr mix_lookup
        sta sm_tmp
        ; P = mix(m1, m2)
        lda sm_n1
        jsr mix_lookup
        sta sm_col
        lda sm_cx
        sta plot_x
        lda sm_cx+1
        sta plot_x+1
        lda sm_cy
        sta plot_y
        lda sm_col
        sta plot_col
        jsr canvas_plot
_ssm_done:
        rts

;---------------------------------------------------------------------------------------
; mix_lookup - A = mixlut[A][sm_tmp] from the 64x64 Attic table (256-byte stride:
; entry address = ATTIC_MIXLUT_PHYS + a*256 + b). Borrows PTR, which every caller
; of plot_pixel/get_pixel rewrites anyway; callers must re-set plot coords after.
;---------------------------------------------------------------------------------------
mix_lookup:
        and #$3F
        sta PTR+1               ; a -> address bits 8..13
        lda sm_tmp
        and #$3F
        sta PTR                 ; b -> address bits 0..5
        lda #ATTIC_MIXLUT_BANK
        sta PTR+2
        lda #(ATTIC_MIXLUT_PHYS >> 24)
        sta PTR+3
        ldz #0
        lda [PTR],z
        rts

;=======================================================================================
; mixlut_build - 64x64 "nearest palette colour to the average of a and b" table in
; ATTIC RAM (the toolbar palette exposes 64 colours). Palette bytes at $D100-$D33F
; are nibble-duplicated ($VV), so AND #$0F yields the linear 4-bit channel. Brute
; force: 4096 pairs x 64 candidates, Manhattan distance - ~0.3s once at boot.
; Re-run after any palette change.
;=======================================================================================
mixlut_build:
        ldx #63
_mlb_pal:
        lda $D100,x
        and #$0F
        sta ml_r,x
        lda $D200,x
        and #$0F
        sta ml_g,x
        lda $D300,x
        and #$0F
        sta ml_b,x
        dex
        bpl _mlb_pal

        lda #ATTIC_MIXLUT_BANK  ; PTR high half stays on the Attic LUT bank
        sta PTR+2
        lda #(ATTIC_MIXLUT_PHYS >> 24)
        sta PTR+3
        lda #0
        sta PTR
        sta ml_a
_mlb_a:
        lda ml_a
        sta PTR+1               ; row a -> address bits 8..13
        lda #0
        sta ml_bcol
_mlb_b:
        ldx ml_a                ; target = per-channel average of a and b
        ldy ml_bcol
        clc
        lda ml_r,x
        adc ml_r,y
        adc #1                  ; round-to-nearest: repeated truncating averages
        lsr                     ; ratcheted every blend pass darker toward black
        sta ml_tr
        clc
        lda ml_g,x
        adc ml_g,y
        adc #1
        lsr
        sta ml_tg
        clc
        lda ml_b,x
        adc ml_b,y
        adc #1
        lsr
        sta ml_tb
        lda #$7F
        sta ml_best
        lda #0
        sta ml_c
_mlb_c:
        ldx ml_c
        lda ml_r,x
        sec
        sbc ml_tr
        bcs +
        eor #$FF
        adc #1
+       sta ml_d
        lda ml_g,x
        sec
        sbc ml_tg
        bcs +
        eor #$FF
        adc #1
+       clc
        adc ml_d
        sta ml_d
        lda ml_b,x
        sec
        sbc ml_tb
        bcs +
        eor #$FF
        adc #1
+       clc
        adc ml_d
        cmp ml_best
        bcs _mlb_next
        sta ml_best
        lda ml_c
        sta ml_pick
_mlb_next:
        inc ml_c
        lda ml_c
        cmp #64
        bne _mlb_c
        ldz ml_bcol             ; entry [a*256 + b] in the Attic table
        lda ml_pick
        sta [PTR],z
        inc ml_bcol
        lda ml_bcol
        cmp #64
        bne _mlb_b
        inc ml_a
        lda ml_a
        cmp #64
        bne _mlb_a
        rts

; (the 64x64 mix table itself lives in Attic RAM at ATTIC_MIXLUT_PHYS)
ml_r:           .fill 64, 0     ; linear 4-bit palette shadow (entries 0-63)
ml_g:           .fill 64, 0
ml_b:           .fill 64, 0
ml_a:           .byte 0
ml_bcol:        .byte 0
ml_c:           .byte 0
ml_tr:          .byte 0
ml_tg:          .byte 0
ml_tb:          .byte 0
ml_d:           .byte 0
ml_best:        .byte 0
ml_pick:        .byte 0
sm_mixcol:      .byte 0         ; Mix: the colour being mixed onto the page
sm_xs:          .word 0         ; footprint walk start/step (anti-cascade direction)
sm_ys:          .byte 0
sm_xstep:       .byte 0
sm_ystep:       .byte 0
cbr_lo:         .byte 0         ; custom-brush row data pointer
cbr_hi:         .byte 0
sm_n1:          .byte 0         ; Smooth scratch
sm_n2:          .byte 0
