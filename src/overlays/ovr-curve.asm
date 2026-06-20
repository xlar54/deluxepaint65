;=======================================================================================
; Curve tool overlay - the CURVE tool, evicted from the resident to reclaim space.
; Invoked TRANSIENTLY through the $A000 modal window: the resident th_curve gate
; (paint/tools.asm) DMAs this in only when there is work (mid-curve preview each
; frame, or a click to start) and RTSes back. Persistent curve state stays resident
; (cv_state, cv_p1x/y, anchor_x/y); this overlay holds only the logic, the Bezier
; primitive, and per-call scratch, and calls resident shape/clip/bbox helpers
; (tool_spaced_line, tool_clip_canvas, shape_outline_line, cbb_fold, ...) via main.lbl.
;
; Entry +0: oxc_handler - one frame of the curve state machine.
;=======================================================================================

        .cpu "45gs02"
        .include "../../target/main.lbl"

        * = OVR_WINDOW_ADDR

oxc_handler:
        lda cv_state
        beq _thc_idle
        cmp #1
        beq _thc_s1
        jmp _thc_s2

_thc_idle:
        lda mouse_left_click
        beq _thci_r
        lda cur_fg
        sta draw_color
        bra _thci_go
_thci_r:
        lda mouse_right_click
        beq _thci_done
        lda cur_bg
        sta draw_color
_thci_go:
        jsr tool_in_canvas
        bcc _thci_done
        jsr undo_capture
        jsr tool_clamp_cursor
        lda cur_cx
        sta anchor_x
        lda cur_cx+1
        sta anchor_x+1
        lda cur_cy
        sta anchor_y
        jsr tool_snapshot_page
        lda #1
        sta cv_state
_thci_done:
        rts

_thc_s1:
        ; rubber-band chord (line p0->cursor); click sets p1 -> state 2
        jsr tool_clip_canvas
        lda tool_has_prev
        beq _thc1_draw
        jsr tool_restore_prev
_thc1_draw:
        jsr tool_clamp_cursor
        jsr tool_calc_cur_cells         ; CURVE -> line/rect bbox path (min/max)
        jsr tool_curve_draw_chord
        jsr tool_save_cur_cells
        lda #1
        sta tool_has_prev
        jsr tool_clip_off
        lda mouse_left_click
        ora mouse_right_click
        beq _thc1_done
        jsr tool_in_canvas
        bcc _thc1_done
        jsr tool_clamp_cursor
        lda cur_cx
        sta cv_p1x
        lda cur_cx+1
        sta cv_p1x+1
        lda cur_cy
        sta cv_p1y
        lda #2
        sta cv_state
_thc1_done:
        rts

_thc_s2:
        ; rubber-band curve (p0,p1,control=cursor); click commits
        jsr tool_clip_canvas
        lda tool_has_prev
        beq _thc2_draw
        jsr tool_restore_prev
_thc2_draw:
        jsr tool_clamp_cursor
        jsr tool_curve_bbox3
        jsr tool_curve_draw_full
        jsr tool_save_cur_cells
        lda #1
        sta tool_has_prev
        jsr tool_clip_off
        lda mouse_left_click
        ora mouse_right_click
        beq _thc2_done
        jsr tool_in_canvas
        bcc _thc2_done
        ; commit final curve
        jsr tool_clip_canvas
        jsr tool_restore_prev
        jsr tool_clamp_cursor
        jsr tool_curve_draw_full
        jsr tool_clip_off
        lda #0
        sta cv_state
        sta tool_has_prev
_thc2_done:
        rts

; tool_curve_draw_chord - line anchor -> (cur_cx,cur_cy) in draw_color
tool_curve_draw_chord:
        lda anchor_x
        sta line_x0
        lda anchor_x+1
        sta line_x0+1
        lda anchor_y
        sta line_y0
        lda cur_cx
        sta line_x1
        lda cur_cx+1
        sta line_x1+1
        lda cur_cy
        sta line_y1
        lda draw_color
        sta line_col
        jmp tool_spaced_line

; tool_curve_draw_full - quadratic Bezier p0=anchor, p1=cv_p1, control=(cur_cx,cur_cy)
tool_curve_draw_full:
        lda anchor_x
        sta cv_x0
        lda anchor_x+1
        sta cv_x0+1
        lda anchor_y
        sta cv_y0
        lda cv_p1x
        sta cv_x1
        lda cv_p1x+1
        sta cv_x1+1
        lda cv_p1y
        sta cv_y1
        lda cur_cx
        sta cv_ctlx
        lda cur_cx+1
        sta cv_ctlx+1
        lda cur_cy
        sta cv_cty
        lda draw_color
        sta cv_col
        jsr tool_brush_outline_on
        jsr draw_curve
        jmp tool_brush_outline_off

; tool_curve_bbox3 - dirty cells covering anchor, cv_p1 and the control point
tool_curve_bbox3:
        lda anchor_x
        sta bx0
        sta bx1
        lda anchor_x+1
        sta bx0+1
        sta bx1+1
        lda anchor_y
        sta by0
        sta by1
        lda cv_p1x
        sta cbb_v
        lda cv_p1x+1
        sta cbb_v+1
        jsr cbb_fold
        lda cv_p1y
        jsr cbb_foldy
        lda cur_cx
        sta cbb_v
        lda cur_cx+1
        sta cbb_v+1
        jsr cbb_fold
        lda cur_cy
        jsr cbb_foldy
        jsr tool_bbox_margin
        jmp tool_bbox_to_cells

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

        .cerror * > OVR_WINDOW_ADDR + OVR_WINDOW_SIZE, "curve overlay exceeds OVR_WINDOW_SIZE"
        .fill OVR_WINDOW_ADDR + OVR_WINDOW_SIZE - *, 0
