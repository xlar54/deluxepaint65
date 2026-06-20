;=======================================================================================
; Rotated-ellipse overlay - draw_ellipse_rotated's 32-vertex renderer, evicted
; from the resident (~1.6KB). Called TRANSIENTLY through the $A000 modal window
; by the resident draw_ellipse_rotated stub (paint/overlays.asm) for every
; rotated preview frame / commit, then RTSes straight back. Inputs are the
; resident elip_* block plus the carry (clear=outline / set=filled), which the
; stub passes through untouched. draw_polygon_vertices stays resident (the
; shape web shares it); this file carries private copies of the pure sine and
; multiply helpers so the resident ellipse keeps its own.
;=======================================================================================

        .cpu "45gs02"
        .include "../../target/main.lbl"

        * = OVR_WINDOW_ADDR

        jmp ovr_shape_main      ; +0  rotated-ellipse render
        jmp oxs_angle           ; +3  ellipse angle UI dispatch

;---------------------------------------------------------------------------------------
; oxs_angle - ellipse rotate-phase angle UI, evicted here from the resident. The
; resident ellipse_angle_op stub sets ell_ang_op (ELL_ANG_*) and DMAs us in. State
; (ell_angle/start_angle/last_deg, anchor, s_ellipse_angle) and the readout drawer
; (menu_update_title_status) stay resident; we reference them via main.lbl.
;---------------------------------------------------------------------------------------
oxs_angle:
        lda ell_ang_op
        bne _oxa_n0
        jsr tool_ellipse_update_angle   ; BEGIN: capture start, show 0
        lda ell_angle
        sta ell_start_angle
        lda #0
        sta ell_angle
        jmp tool_ellipse_show_angle
_oxa_n0:
        cmp #ELL_ANG_UPDSHOW
        bne _oxa_n1
        jsr tool_ellipse_update_rotation
        jmp tool_ellipse_show_angle
_oxa_n1:
        cmp #ELL_ANG_UPD
        bne _oxa_clear
        jmp tool_ellipse_update_rotation
_oxa_clear:
        jmp tool_ellipse_clear_angle

ovr_shape_main:
_el_draw_rotated:
        lda #0
        rol
        sta _el_fill

        jsr _el_build_rot_poly
        lda _el_fill
        bne _el_rot_filled
        clc
        jmp draw_polygon_vertices
_el_rot_filled:
        sec
        jmp draw_polygon_vertices

;---------------------------------------------------------------------------------------
; _el_build_rot_poly - Fill poly_vx/poly_vy with a 32-point rotated ellipse.
;---------------------------------------------------------------------------------------
_el_build_rot_poly:
        lda #32
        sta poly_sides
        lda elip_col
        sta poly_col
        lda elip_grad
        sta poly_grad

        clc
        lda elip_angle
        adc #64
        jsr _el_get_sin
        sta _el_rot_cos
        lda _el_sin_neg
        sta _el_rot_cos_neg

        lda elip_angle
        jsr _el_get_sin
        sta _el_rot_sin
        lda _el_sin_neg
        sta _el_rot_sin_neg

        lda #0
        sta _el_vertex_idx
        sta _el_angle
_el_rot_poly_loop:
        jsr _el_compute_rot_point

        ldx _el_vertex_idx
        txa
        asl
        tax
        lda _el_px
        sta poly_vx,x
        lda _el_px+1
        sta poly_vx+1,x

        ldx _el_vertex_idx
        lda _el_py
        sta poly_vy,x

        clc
        lda _el_angle
        adc #8
        sta _el_angle
        inc _el_vertex_idx
        lda _el_vertex_idx
        cmp #32
        bne _el_rot_poly_loop
        rts

;---------------------------------------------------------------------------------------
; _el_compute_rot_point - Convert current parametric _el_angle to rotated screen point.
;---------------------------------------------------------------------------------------
_el_compute_rot_point:
        ; local x = rx * cos(theta)
        clc
        lda _el_angle
        adc #64
        jsr _el_get_sin
        sta _el_trig
        lda _el_sin_neg
        sta _el_loc_x_neg
        lda _el_trig
        ldx elip_rx
        jsr _el_mul8x8_hw
        lda _el_mul_result+1
        sta _el_loc_x
        lda #0
        sta _el_loc_x+1

        lda screen_mode
        cmp #80
        bne +
        asl _el_loc_x
        rol _el_loc_x+1
+

        ; local y = ry * sin(theta)
        lda _el_angle
        jsr _el_get_sin
        sta _el_trig
        lda _el_sin_neg
        sta _el_loc_y_neg
        lda _el_trig
        ldx elip_ry
        jsr _el_mul8x8_hw
        lda _el_mul_result+1
        sta _el_loc_y
        lda #0
        sta _el_loc_y+1

        ; x offset = local_x*cos(rot) - local_y*sin(rot)
        lda #0
        sta _el_acc
        sta _el_acc+1
        lda _el_loc_x
        sta _el_mulw
        lda _el_loc_x+1
        sta _el_mulw+1
        lda _el_rot_cos
        sta _el_trig
        jsr _el_term_from_mulw
        lda _el_loc_x_neg
        eor _el_rot_cos_neg
        sta _el_term_neg
        jsr _el_acc_add_signed

        lda _el_loc_y
        sta _el_mulw
        lda _el_loc_y+1
        sta _el_mulw+1
        lda _el_rot_sin
        sta _el_trig
        jsr _el_term_from_mulw
        lda _el_loc_y_neg
        eor _el_rot_sin_neg
        eor #$FF
        sta _el_term_neg
        jsr _el_acc_add_signed
        jsr _el_acc_to_px

        ; y offset = local_x*sin(rot) + local_y*cos(rot)
        lda #0
        sta _el_acc
        sta _el_acc+1
        lda _el_loc_x
        sta _el_mulw
        lda _el_loc_x+1
        sta _el_mulw+1
        lda _el_rot_sin
        sta _el_trig
        jsr _el_term_from_mulw
        lda _el_loc_x_neg
        eor _el_rot_sin_neg
        sta _el_term_neg
        jsr _el_acc_add_signed

        lda _el_loc_y
        sta _el_mulw
        lda _el_loc_y+1
        sta _el_mulw+1
        lda _el_rot_cos
        sta _el_trig
        jsr _el_term_from_mulw
        lda _el_loc_y_neg
        eor _el_rot_cos_neg
        sta _el_term_neg
        jsr _el_acc_add_signed
        jmp _el_acc_to_py

_el_term_from_mulw:
        lda _el_mulw
        ldx _el_trig
        jsr _el_mul8x8_hw
        lda _el_mul_result+1
        sta _el_term
        lda _el_mulw+1
        ldx _el_trig
        jsr _el_mul8x8_hw
        clc
        lda _el_term
        adc _el_mul_result
        sta _el_term
        lda _el_mul_result+1
        adc #0
        sta _el_term+1
        rts

_el_acc_add_signed:
        lda _el_term_neg
        bne _el_acc_sub_term
        clc
        lda _el_acc
        adc _el_term
        sta _el_acc
        lda _el_acc+1
        adc _el_term+1
        sta _el_acc+1
        rts
_el_acc_sub_term:
        sec
        lda _el_acc
        sbc _el_term
        sta _el_acc
        lda _el_acc+1
        sbc _el_term+1
        sta _el_acc+1
        rts

_el_acc_to_px:
        clc
        lda elip_cx
        adc _el_acc
        sta _el_px
        lda elip_cx+1
        adc _el_acc+1
        sta _el_px+1
        bpl +
        lda #0
        sta _el_px
        sta _el_px+1
+
        rts

_el_acc_to_py:
        clc
        lda elip_cy
        adc _el_acc
        sta _el_tmp_y
        lda #0
        adc _el_acc+1
        bmi _el_py_low
        bne _el_py_high
        lda _el_tmp_y
        cmp #200
        bcc _el_py_store
_el_py_high:
        lda #199
        bra _el_py_store
_el_py_low:
        lda #0
_el_py_store:
        sta _el_py
        rts

; --- private copies of the pure helpers shared with the resident ellipse ---
_el_get_sin:
        sta _el_sin_angle
        lda #0
        sta _el_sin_neg

        lda _el_sin_angle
        cmp #128
        bcc _el_sin_pos_half

        lda #$FF
        sta _el_sin_neg
        lda _el_sin_angle
        and #$7F
        sta _el_sin_angle

_el_sin_pos_half:
        lda _el_sin_angle
        cmp #64
        bcc _el_sin_q1

        lda #128
        sec
        sbc _el_sin_angle
        tax
        lda _el_sin_table,x
        rts

_el_sin_q1:
        tax
        lda _el_sin_table,x
        rts

;---- hardware accelerated
_el_mul8x8_hw:
        ; Input: A = multiplicand, X = multiplier
        sta MULTINA
        lda #0
        sta MULTINA+1
        sta MULTINA+2
        sta MULTINA+3
        
        stx MULTINB
        lda #0
        sta MULTINB+1
        sta MULTINB+2
        sta MULTINB+3
        
        ; No wait needed - multiplier is instant!
        ; (MULBUSY never sets according to docs)
        
        lda MULTOUT               ; Result low byte
        sta _el_mul_result
        lda MULTOUT+1               ; Result high byte
        sta _el_mul_result+1
        rts

_el_sin_table:
        .byte   0,   6,  13,  19,  25,  31,  37,  44
        .byte  50,  56,  62,  68,  74,  80,  86,  92
        .byte  98, 103, 109, 115, 120, 126, 131, 136
        .byte 142, 147, 152, 157, 162, 167, 171, 176
        .byte 180, 185, 189, 193, 197, 201, 205, 208
        .byte 212, 215, 219, 222, 225, 228, 231, 233
        .byte 236, 238, 240, 242, 244, 246, 247, 249
        .byte 250, 251, 252, 253, 254, 254, 255, 255
        .byte 255

; --- scratch (transient within one draw call - safe in overlay RAM) ---
_el_fill:        .byte 0
_el_angle:       .byte 0
_el_vertex_idx:  .byte 0
_el_trig:        .byte 0
_el_sin_angle:   .byte 0
_el_sin_neg:     .byte 0
_el_loc_x:       .word 0
_el_loc_x_neg:   .byte 0
_el_loc_y:       .word 0
_el_loc_y_neg:   .byte 0
_el_rot_sin:     .byte 0
_el_rot_sin_neg: .byte 0
_el_rot_cos:     .byte 0
_el_rot_cos_neg: .byte 0
_el_mulw:        .word 0
_el_term:        .word 0
_el_term_neg:    .byte 0
_el_acc:         .word 0
_el_px:          .word 0
_el_py:          .byte 0
_el_tmp_y:       .byte 0
_el_mul_result:  .word 0

tool_ellipse_update_angle:
        jsr tool_clamp_cursor

        sec
        lda cur_cx
        sbc anchor_x
        sta ell_dx
        lda cur_cx+1
        sbc anchor_x+1
        sta ell_dx+1
        bpl _teua_dxpos
        lda #$FF
        sta ell_xneg
        sec
        lda #0
        sbc ell_dx
        sta ell_dx
        lda #0
        sbc ell_dx+1
        sta ell_dx+1
        bra _teua_dxabs
_teua_dxpos:
        lda #0
        sta ell_xneg
_teua_dxabs:
        lda ell_dx+1
        beq _teua_dxbyte
        lda #255
        bra _teua_dxstore
_teua_dxbyte:
        lda ell_dx
_teua_dxstore:
        sta ell_absx

        sec
        lda cur_cy
        sbc anchor_y
        bcc _teua_dyneg
        sta ell_absy
        lda #0
        sta ell_yneg
        bra _teua_have_abs
_teua_dyneg:
        eor #$FF
        clc
        adc #1
        sta ell_absy
        lda #$FF
        sta ell_yneg

_teua_have_abs:
        lda ell_absx
        ora ell_absy
        bne _teua_nonzero
        lda #0
        sta ell_angle
        rts

_teua_nonzero:
        lda ell_absx
        cmp ell_absy
        bcc _teua_ymajor

        lda ell_absy
        sta ell_minor
        lda ell_absx
        sta ell_major
        jsr tool_angle_ratio32

        lda ell_xneg
        bne _teua_xmaj_xneg
        lda ell_yneg
        bne _teua_xmaj_up
        lda ell_q
        bra _teua_store
_teua_xmaj_up:
        lda #0
        sec
        sbc ell_q
        bra _teua_store
_teua_xmaj_xneg:
        lda ell_yneg
        bne _teua_xmaj_leftup
        lda #128
        sec
        sbc ell_q
        bra _teua_store
_teua_xmaj_leftup:
        lda #128
        clc
        adc ell_q
        bra _teua_store

_teua_ymajor:
        lda ell_absx
        sta ell_minor
        lda ell_absy
        sta ell_major
        jsr tool_angle_ratio32

        lda ell_xneg
        bne _teua_ymaj_xneg
        lda ell_yneg
        bne _teua_ymaj_up
        lda #64
        sec
        sbc ell_q
        bra _teua_store
_teua_ymaj_up:
        lda #192
        clc
        adc ell_q
        bra _teua_store
_teua_ymaj_xneg:
        lda ell_yneg
        bne _teua_ymaj_leftup
        lda #64
        clc
        adc ell_q
        bra _teua_store
_teua_ymaj_leftup:
        lda #192
        sec
        sbc ell_q

_teua_store:
        sta ell_angle
        rts

tool_ellipse_update_rotation:
        jsr tool_ellipse_update_angle
        sec
        lda ell_angle
        sbc ell_start_angle
        sta ell_angle
        rts

tool_angle_ratio32:
        lda ell_major
        bne _tar_go
        lda #0
        sta ell_q
        rts
_tar_go:
        lda ell_minor
        sta ell_num
        lda #0
        sta ell_num+1
        ldx #5
_tar_sh:
        asl ell_num
        rol ell_num+1
        dex
        bne _tar_sh

        lda ell_num
        sta MULTINA
        lda ell_num+1
        sta MULTINA+1
        lda #0
        sta MULTINA+2
        sta MULTINA+3
        lda ell_major
        sta MULTINB
        lda #0
        sta MULTINB+1
        sta MULTINB+2
        sta MULTINB+3
_tar_wait:
        bit DIVBUSY
        bmi _tar_wait
        lda DIVOUT+4
        cmp #33
        bcc _tar_store
        lda #32
_tar_store:
        sta ell_q
        rts

tool_ellipse_show_angle:
        lda ell_angle
        sta MULTINA
        lda #0
        sta MULTINA+1
        sta MULTINA+2
        sta MULTINA+3
        lda #<360
        sta MULTINB
        lda #>360
        sta MULTINB+1
        lda #0
        sta MULTINB+2
        sta MULTINB+3
        lda MULTOUT+1
        sta ell_deg
        lda MULTOUT+2
        sta ell_deg+1
        lda ell_deg
        cmp ell_last_deg
        bne _tesa_store_last
        lda ell_deg+1
        cmp ell_last_deg+1
        bne _tesa_store_last
        rts
_tesa_store_last:
        lda ell_deg
        sta ell_last_deg
        lda ell_deg+1
        sta ell_last_deg+1

        lda #$30
        sta s_ellipse_angle
        sta s_ellipse_angle+1

_tesa_hund:
        lda ell_deg+1
        bne _tesa_sub100
        lda ell_deg
        cmp #100
        bcc _tesa_tens
_tesa_sub100:
        sec
        lda ell_deg
        sbc #100
        sta ell_deg
        lda ell_deg+1
        sbc #0
        sta ell_deg+1
        inc s_ellipse_angle
        bra _tesa_hund

_tesa_tens:
        lda ell_deg+1
        bne _tesa_sub10
        lda ell_deg
        cmp #10
        bcc _tesa_ones
_tesa_sub10:
        sec
        lda ell_deg
        sbc #10
        sta ell_deg
        lda ell_deg+1
        sbc #0
        sta ell_deg+1
        inc s_ellipse_angle+1
        bra _tesa_tens

_tesa_ones:
        lda ell_deg
        clc
        adc #$30
        sta s_ellipse_angle+2
        lda s_ellipse_angle
        cmp #$30
        bne _tesa_from_hund
        lda s_ellipse_angle+1
        cmp #$30
        bne _tesa_from_tens
        lda #<(s_ellipse_angle+2)
        ldx #>(s_ellipse_angle+2)
        bra _tesa_show
_tesa_from_tens:
        lda #<(s_ellipse_angle+1)
        ldx #>(s_ellipse_angle+1)
        bra _tesa_show
_tesa_from_hund:
        lda #<s_ellipse_angle
        ldx #>s_ellipse_angle
_tesa_show:
        jsr menu_update_title_status
        rts

tool_ellipse_clear_angle:
        lda #<s_color_mode
        ldx #>s_color_mode
        jmp menu_update_title_status

        .cerror * > OVR_WINDOW_ADDR + OVR_WINDOW_SIZE, "shape overlay exceeds OVR_WINDOW_SIZE"
        .fill OVR_WINDOW_ADDR + OVR_WINDOW_SIZE - *, 0
