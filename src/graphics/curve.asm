;=======================================================================================
; curve.asm - Quadratic Bezier curve for the paint CURVE tool.
;
; Draws a quadratic Bezier from (cv_x0,cv_y0) to (cv_x1,cv_y1) with control point
; (cv_ctlx,cv_cty), as 8 straight segments. Colour in cv_col.
;
;   B(t) = (1-t)^2*P0 + 2(1-t)t*C + t^2*P1,  sampled at t = i/8 for i=0..8.
;
; With N=8 the per-axis weights (w0,w1,w2) sum to 64, so a coordinate is
;   (w0*coord0 + w1*coordC + w2*coord1) >> 6
; and the running sum never exceeds 64*295 = 18880, i.e. fits 16 bits. X is 16-bit
; (canvas up to 295); Y is 8-bit but computed the same way (hi byte 0).
;=======================================================================================

cv_x0:   .word 0
cv_y0:   .byte 0
cv_x1:   .word 0
cv_y1:   .byte 0
cv_ctlx: .word 0
cv_cty:  .byte 0
cv_col:  .byte 0

; Bezier weight tables for i=0..8: w0=(8-i)^2, w1=2*(8-i)*i, w2=i^2
cv_bz_w0: .byte 64, 49, 36, 25, 16,  9,  4,  1,  0
cv_bz_w1: .byte  0, 14, 24, 30, 32, 30, 24, 14,  0
cv_bz_w2: .byte  0,  1,  4,  9, 16, 25, 36, 49, 64

draw_curve:
        ; prev point = P0
        lda cv_x0
        sta dc_px
        lda cv_x0+1
        sta dc_px+1
        lda cv_y0
        sta dc_py
        ldx #1
_dc_loop:
        stx dc_i
        jsr dc_point            ; -> dc_x (word), dc_y (byte) for segment i
        ; draw_line prev -> point
        lda dc_px
        sta line_x0
        lda dc_px+1
        sta line_x0+1
        lda dc_py
        sta line_y0
        lda dc_x
        sta line_x1
        lda dc_x+1
        sta line_x1+1
        lda dc_y
        sta line_y1
        lda cv_col
        sta line_col
        jsr shape_outline_line
        ; prev = point
        lda dc_x
        sta dc_px
        lda dc_x+1
        sta dc_px+1
        lda dc_y
        sta dc_py
        ldx dc_i
        inx
        cpx #9
        bne _dc_loop
        rts

;---------------------------------------------------------------------------------------
; dc_point - compute Bezier point for segment index dc_i -> dc_x (16-bit), dc_y (8-bit)
;---------------------------------------------------------------------------------------
dc_point:
        ; --- X = (w0*x0 + w1*ctlx + w2*x1) >> 6 ---
        ldx dc_i
        lda cv_x0
        sta cv_m_lo
        lda cv_x0+1
        sta cv_m_hi
        lda cv_bz_w0,x
        jsr cv_mul
        lda cv_m_res
        sta dc_acc
        lda cv_m_res+1
        sta dc_acc+1

        ldx dc_i
        lda cv_ctlx
        sta cv_m_lo
        lda cv_ctlx+1
        sta cv_m_hi
        lda cv_bz_w1,x
        jsr cv_mul
        clc
        lda dc_acc
        adc cv_m_res
        sta dc_acc
        lda dc_acc+1
        adc cv_m_res+1
        sta dc_acc+1

        ldx dc_i
        lda cv_x1
        sta cv_m_lo
        lda cv_x1+1
        sta cv_m_hi
        lda cv_bz_w2,x
        jsr cv_mul
        clc
        lda dc_acc
        adc cv_m_res
        sta dc_acc
        lda dc_acc+1
        adc cv_m_res+1
        sta dc_acc+1

        ldx #6
_dc_xsh:
        lsr dc_acc+1
        ror dc_acc
        dex
        bne _dc_xsh
        lda dc_acc
        sta dc_x
        lda dc_acc+1
        sta dc_x+1

        ; --- Y = (w0*y0 + w1*cty + w2*y1) >> 6 ---  (8-bit coords, hi=0)
        ldx dc_i
        lda cv_y0
        sta cv_m_lo
        lda #0
        sta cv_m_hi
        lda cv_bz_w0,x
        jsr cv_mul
        lda cv_m_res
        sta dc_acc
        lda cv_m_res+1
        sta dc_acc+1

        ldx dc_i
        lda cv_cty
        sta cv_m_lo
        lda #0
        sta cv_m_hi
        lda cv_bz_w1,x
        jsr cv_mul
        clc
        lda dc_acc
        adc cv_m_res
        sta dc_acc
        lda dc_acc+1
        adc cv_m_res+1
        sta dc_acc+1

        ldx dc_i
        lda cv_y1
        sta cv_m_lo
        lda #0
        sta cv_m_hi
        lda cv_bz_w2,x
        jsr cv_mul
        clc
        lda dc_acc
        adc cv_m_res
        sta dc_acc
        lda dc_acc+1
        adc cv_m_res+1
        sta dc_acc+1

        ldx #6
_dc_ysh:
        lsr dc_acc+1
        ror dc_acc
        dex
        bne _dc_ysh
        lda dc_acc
        sta dc_y
        rts

;---------------------------------------------------------------------------------------
; cv_mul - A = weight (8-bit), cv_m_lo/hi = coord (16-bit) -> cv_m_res = product (16-bit)
;---------------------------------------------------------------------------------------
cv_mul:
        sta MULTINB
        lda #0
        sta MULTINB+1
        sta MULTINB+2
        sta MULTINB+3
        lda cv_m_lo
        sta MULTINA
        lda cv_m_hi
        sta MULTINA+1
        lda #0
        sta MULTINA+2
        sta MULTINA+3
        lda MULTOUT
        sta cv_m_res
        lda MULTOUT+1
        sta cv_m_res+1
        rts

dc_i:     .byte 0
dc_px:    .word 0
dc_py:    .byte 0
dc_x:     .word 0
dc_y:     .byte 0
dc_acc:   .word 0
cv_m_lo:  .byte 0
cv_m_hi:  .byte 0
cv_m_res: .word 0
