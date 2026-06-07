;=======================================================================================
; paint/canvas.asm - Drawing onto the 320x200 bitmap canvas.
;
; Freehand paints a continuous stroke: every frame the brush is stamped along a
; line from the previous mouse position to the current one (Bresenham), so a
; fast drag (up to the mouse's per-frame clamp) leaves an unbroken trail instead
; of spaced dots.
;=======================================================================================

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
; brush_dab - lay the selected built-in brush at (dab_x, dab_y) in draw_color.
;---------------------------------------------------------------------------------------
brush_dab:
        lda brush_shape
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

bd_sparse0_dx:  .byte $FF, $01, $00             ; three-dot brush
bd_sparse0_dy:  .byte $00, $FF, $02
bd_sparse1_dx:  .byte $FE, $01, $FF, $03        ; four scattered dots
bd_sparse1_dy:  .byte $FF, $00, $02, $01
bd_plus_dx:     .byte $00, $FF, $01, $00, $00
bd_plus_dy:     .byte $00, $00, $00, $FF, $01
