;=======================================================================================
; paint/tools.asm - Canvas tool interaction (freehand / shapes / fill).
;
; Called once per frame (tool_handle). Dispatches by tool class:
;   FREEHAND - stamp a stroke while held.
;   SHAPE (line/rect/circle/ellipse/polygon) - live previews with a SPATIALLY
;       BOUNDED snapshot restore (dirty-rect): press snapshots the whole page once;
;       each held frame restores only the previous preview's char-cell bbox from the
;       snapshot then draws the shape; release restores + draws the final shape.
;   POINT (fill) - single click floods the region under the cursor.
;
; The canvas is the full area left of the 24px toolbar (x 0..CANVAS_X1=295), so all
; X coordinates are 16-bit here. Circle/ellipse radii are clamped to 255 (the shape
; primitives store radius as a byte). All drawing is clipped to the canvas.
;=======================================================================================

SNAPSHOT_BASE = $50000          ; spare page holding the page snapshot (free in 40-col)

TC_NONE     = 0
TC_FREEHAND = 1
TC_SHAPE    = 2
TC_POINT    = 3
TC_AIRBRUSH = 4
TC_CURVE    = 5
TC_TEXT     = 6
TC_BRUSHSEL = 7

KEY_ASCII   = $D610            ; MEGA65 ASCII key register (read=key, write=dequeue)

PG_SIDES  = 5                 ; regular-polygon side count (PG tool)

tool_class:
        .byte TC_FREEHAND       ; 0  DFREEHAND
        .byte TC_FREEHAND       ; 1  CFREEHAND
        .byte TC_SHAPE          ; 2  LINE
        .byte TC_CURVE          ; 3  CURVE
        .byte TC_POINT          ; 4  FILL
        .byte TC_AIRBRUSH       ; 5  AIRBRUSH
        .byte TC_SHAPE          ; 6  RECT
        .byte TC_SHAPE          ; 7  CIRCLE
        .byte TC_SHAPE          ; 8  ELLIPSE
        .byte TC_SHAPE          ; 9  POLYGON
        .byte TC_BRUSHSEL       ; 10 BRUSHSEL
        .byte TC_TEXT           ; 11 TEXT
        .byte TC_NONE           ; 12 GRID
        .byte TC_NONE           ; 13 SYMMETRY
        .byte TC_NONE           ; 14 MAGNIFY
        .byte TC_NONE           ; 15 ZOOM

;---------------------------------------------------------------------------------------
tool_handle:
        lda mag_on
        beq _th_chkpick
        jmp mag_handle
_th_chkpick:
        lda mag_pick
        beq th_normal
        jmp mag_pick_handle
th_normal:
        lda air_size_active
        beq _th_chkfloat
        jmp air_size_handle
_th_chkfloat:
        lda bsr_float_active
        beq _th_dispatch
        jmp tool_brush_float_handle
_th_dispatch:
        ldx cur_tool
        lda tool_class,x
        cmp #TC_FREEHAND
        beq th_free
        cmp #TC_SHAPE
        beq th_shape
        cmp #TC_POINT
        beq th_point
        cmp #TC_AIRBRUSH
        beq th_air
        cmp #TC_CURVE
        beq th_curve
        cmp #TC_TEXT
        beq th_text
        cmp #TC_BRUSHSEL
        beq th_brushsel
        rts

;--- freehand (left = FG, right = BG) ---
th_free:
        lda cur_tool
        cmp #TOOL_CFREEHAND
        bne _thf_normal
        lda cfreehand_fill
        beq _thf_normal
        jmp th_filled_freehand

_thf_normal:
        lda mouse_buttons
        and #MOUSE_BUTTON_LEFT
        beq _thf_chkr
        lda cur_fg
        sta draw_color
        bra _thf_paint
_thf_chkr:
        lda mouse_buttons
        and #MOUSE_BUTTON_RIGHT
        beq _thf_reset
        lda cur_bg
        sta draw_color
_thf_paint:
        jsr tool_in_canvas
        bcc _thf_reset
        lda stroke_active
        bne _thf_have_undo
        jsr undo_capture
_thf_have_undo:
        jsr tool_clip_canvas
        lda cur_tool
        cmp #TOOL_DFREEHAND
        bne _thf_continuous
        jsr tool_clamp_cursor
        jsr brush_splat_cur
        jmp tool_clip_off
_thf_continuous:
        jsr brush_stroke
        jmp tool_clip_off
_thf_reset:
        lda #0
        sta stroke_active
        rts

;--- filled freehand shape: drag outline, release closes and fills it ---
th_filled_freehand:
        lda tool_drag_active
        bne _tff_active

        lda mouse_left_click
        beq _tff_chkr
        jsr tool_in_canvas
        bcc _tff_done
        lda #MOUSE_BUTTON_LEFT
        sta tool_btn
        lda cur_fg
        sta draw_color
        jmp tff_begin
_tff_chkr:
        lda mouse_right_click
        beq _tff_done
        jsr tool_in_canvas
        bcc _tff_done
        lda #MOUSE_BUTTON_RIGHT
        sta tool_btn
        lda cur_bg
        sta draw_color
        jmp tff_begin

_tff_active:
        lda mouse_buttons
        and tool_btn
        bne _tff_draw
        jmp tff_commit

_tff_draw:
        jsr tool_in_canvas
        bcc _tff_done
        jsr tool_clip_canvas
        jsr brush_stroke
        jsr tool_clamp_cursor
        jsr tff_fold_cur
        jmp tool_clip_off

_tff_done:
        rts

tff_begin:
        jsr undo_capture
        jsr tool_clip_canvas
        lda #1
        sta tool_drag_active
        lda #0
        sta stroke_active
        jsr tool_clamp_cursor
        lda cur_cx
        sta anchor_x
        sta tff_minx
        sta tff_maxx
        lda cur_cx+1
        sta anchor_x+1
        sta tff_minx+1
        sta tff_maxx+1
        lda cur_cy
        sta anchor_y
        sta tff_miny
        sta tff_maxy
        jsr brush_stroke
        jmp tool_clip_off

tff_commit:
        jsr tool_clip_canvas

        ; Close the outline from the last painted point back to the start.
        lda last_x
        sta line_x0
        lda last_x+1
        sta line_x0+1
        lda last_y
        sta line_y0
        lda anchor_x
        sta line_x1
        lda anchor_x+1
        sta line_x1+1
        lda anchor_y
        sta line_y1
        lda draw_color
        sta line_col
        jsr draw_line

        jsr tff_scanline_fill

        lda #0
        sta tool_drag_active
        sta stroke_active
        jmp tool_clip_off

tff_fold_cur:
        lda cur_cx+1
        cmp tff_minx+1
        bcc _tffc_setminx
        bne _tffc_chkmaxx
        lda cur_cx
        cmp tff_minx
        bcs _tffc_chkmaxx
_tffc_setminx:
        lda cur_cx
        sta tff_minx
        lda cur_cx+1
        sta tff_minx+1
_tffc_chkmaxx:
        lda tff_maxx+1
        cmp cur_cx+1
        bcc _tffc_setmaxx
        bne _tffc_y
        lda tff_maxx
        cmp cur_cx
        bcs _tffc_y
_tffc_setmaxx:
        lda cur_cx
        sta tff_maxx
        lda cur_cx+1
        sta tff_maxx+1
_tffc_y:
        lda cur_cy
        cmp tff_miny
        bcs _tffc_maxy
        sta tff_miny
_tffc_maxy:
        cmp tff_maxy
        bcc _tffc_done
        sta tff_maxy
_tffc_done:
        rts

; Fill a closed freehand outline without a seed flood.  For each row in the stroke bbox,
; find the outermost outline pixels and fill the interior span between them.
tff_scanline_fill:
        jsr tool_fill_type_on
        lda tff_miny
        sta tff_scany

_tsf_row:
        lda #0
        sta tff_hit
        lda tff_minx
        sta tff_scanx
        lda tff_minx+1
        sta tff_scanx+1

_tsf_col:
        lda tff_maxx+1
        cmp tff_scanx+1
        bcc _tsf_row_done
        bne _tsf_check
        lda tff_maxx
        cmp tff_scanx
        bcc _tsf_row_done

_tsf_check:
        lda tff_scanx
        sta plot_x
        lda tff_scanx+1
        sta plot_x+1
        lda tff_scany
        sta plot_y
        jsr canvas_get_pixel
        cmp draw_color
        bne _tsf_next_col

        lda tff_hit
        bne _tsf_store_right
        lda #1
        sta tff_hit
        lda tff_scanx
        sta tff_left
        lda tff_scanx+1
        sta tff_left+1

_tsf_store_right:
        lda tff_scanx
        sta tff_right
        lda tff_scanx+1
        sta tff_right+1

_tsf_next_col:
        inc tff_scanx
        bne _tsf_col
        inc tff_scanx+1
        bra _tsf_col

_tsf_row_done:
        lda tff_hit
        beq _tsf_next_row

        lda tff_left
        sta line_x0
        lda tff_left+1
        sta line_x0+1
        inc line_x0
        bne +
        inc line_x0+1
+
        lda tff_right
        sta line_x1
        lda tff_right+1
        sta line_x1+1
        lda line_x1
        bne +
        dec line_x1+1
+      dec line_x1

        lda line_x1+1
        cmp line_x0+1
        bcc _tsf_next_row
        bne _tsf_fill
        lda line_x1
        cmp line_x0
        bcc _tsf_next_row

_tsf_fill:
        lda tff_scany
        sta line_y0
        sta line_y1
        lda draw_color
        sta line_col
        jsr fill_hline

_tsf_next_row:
        lda tff_scany
        cmp tff_maxy
        beq _tsf_done
        inc tff_scany
        bra _tsf_row

_tsf_done:
        jmp tool_fill_type_off

;--- point: single-click flood fill (left = FG, right = BG) ---
th_point:
        lda mouse_left_click
        beq _thp_chkr
        lda cur_fg
        sta draw_color
        bra _thp_do
_thp_chkr:
        lda mouse_right_click
        beq _thp_done
        lda cur_bg
        sta draw_color
_thp_do:
        jsr tool_in_canvas
        bcc _thp_done
        jsr undo_capture
        lda mouse_x
        sta flood_x
        lda mouse_x+1
        sta flood_x+1
        lda mouse_y
        sta flood_y
        lda draw_color
        sta flood_color
        lda #0
        sta flood_mode
        jsr ovr_floodfill_invoke
_thp_done:
        rts

;--- airbrush: spray random brush dabs while held (left = FG, right = BG) ---
th_air:
        lda mouse_buttons
        and #MOUSE_BUTTON_LEFT
        beq _tha_chkr
        lda cur_fg
        sta draw_color
        bra _tha_spray
_tha_chkr:
        lda mouse_buttons
        and #MOUSE_BUTTON_RIGHT
        beq _tha_reset
        lda cur_bg
        sta draw_color
_tha_spray:
        jsr tool_in_canvas
        bcc _tha_done
        lda air_active
        bne _tha_have_undo
        jsr undo_capture
        lda #1
        sta air_active
_tha_have_undo:
        jsr tool_clip_canvas
        ldx air_dabs
_tha_loop:
        stx ab_cnt
        jsr ab_spray_one
        ldx ab_cnt
        dex
        bne _tha_loop
        jmp tool_clip_off
_tha_reset:
        lda #0
        sta air_active
_tha_done:
        rts

; ab_spray_one - stamp one random brush dab within +/-8px of the cursor
ab_spray_one:
        jsr ab_next             ; dx = (rng & mask) - radius
        and air_mask
        sec
        sbc air_radius
        sta ab_dx
        jsr ab_next             ; dy = (rng & mask) - radius
        and air_mask
        sec
        sbc air_radius
        sta ab_dy
        ; dab_x = mouse_x + sign-extend(ab_dx)
        ldx #0
        lda ab_dx
        bpl +
        ldx #$FF
+       clc
        adc mouse_x
        sta dab_x
        txa
        adc mouse_x+1
        sta dab_x+1
        ; dab_y = mouse_y + ab_dy (clip handles under/overflow)
        clc
        lda mouse_y
        adc ab_dy
        sta dab_y
        jmp brush_dab

; ab_next - 8-bit Galois LFSR -> A = next pseudo-random byte
ab_next:
        lda ab_rng
        asl
        bcc +
        eor #$1D
+       sta ab_rng
        rts

; air_cycle_nozzle - quick stand-in for the eventual Airbrush SIZE interaction.
; Cycles spread/density presets that the later requester can write directly.
air_cycle_nozzle:
        lda air_nozzle_idx
        clc
        adc #1
        cmp #4
        bcc +
        lda #0
+       sta air_nozzle_idx
        ; fall through

air_load_nozzle:
        ldx air_nozzle_idx
        lda air_radius_table,x
        sta air_radius
        lda air_mask_table,x
        sta air_mask
        lda air_dabs_table,x
        sta air_dabs
        rts

air_radius_table: .byte 4, 8, 16, 32
air_mask_table:   .byte $07, $0F, $1F, $3F
air_dabs_table:   .byte 4, 6, 8, 10

;---------------------------------------------------------------------------------------
; air_size_invoke / air_size_handle - DPaint-style Airbrush nozzle sizing.
; Right-click the Airbrush icon, move to the canvas, drag either button diagonally.
; The SIZE label is a hardware sprite; the solid circle is a temporary canvas preview.
;---------------------------------------------------------------------------------------
air_size_invoke:
        lda #TOOL_AIRBRUSH
        sta cur_tool
        lda #1
        sta air_size_active
        lda #0
        sta tool_has_prev
        sta tool_drag_active
        sta tool_btn
        rts

air_size_handle:
        lda air_size_active
        cmp #2
        beq _ash_drag

        jsr tool_in_canvas
        bcs _ash_armed_canvas
        lda tool_has_prev
        beq _ash_done
        jsr tool_restore_prev
        lda #0
        sta tool_has_prev
_ash_done:
        rts

_ash_armed_canvas:
        lda mouse_left_click
        beq _ash_chk_right
        lda #MOUSE_BUTTON_LEFT
        sta tool_btn
        bra _ash_start_drag
_ash_chk_right:
        lda mouse_right_click
        beq _ash_preview
        lda #MOUSE_BUTTON_RIGHT
        sta tool_btn
_ash_start_drag:
        jsr tool_clamp_cursor
        lda cur_cx
        sta anchor_x
        lda cur_cx+1
        sta anchor_x+1
        lda cur_cy
        sta anchor_y
        lda #2
        sta air_size_active
        bra _ash_preview

_ash_drag:
        lda mouse_buttons
        and tool_btn
        beq _ash_commit
        jsr tool_clamp_cursor
        jsr air_size_update_radius

_ash_preview:
        jsr tool_clip_canvas
        lda tool_has_prev
        beq _ash_snapshot
        jsr tool_restore_prev
        bra _ash_draw
_ash_snapshot:
        jsr tool_snapshot_page
_ash_draw:
        jsr tool_clamp_cursor
        jsr air_size_calc_cells
        jsr air_size_draw_circle
        jsr tool_save_cur_cells
        lda #1
        sta tool_has_prev
        jmp tool_clip_off

_ash_commit:
        lda tool_has_prev
        beq _ash_commit_clear
        jsr tool_restore_prev
_ash_commit_clear:
        lda #0
        sta tool_has_prev
        sta air_size_active
        sta tool_btn
        jmp tool_clip_off

air_size_update_radius:
        jsr tool_calc_dxdy
        lda tool_adx+1
        bne _asur_max
        lda tool_adx
        cmp tool_ady
        bcs _asur_have
        lda tool_ady
_asur_have:
        lsr                     ; slower sizing: 2px drag grows nozzle by 1px
        bne _asur_nonzero
        lda #1
_asur_nonzero:
        cmp #33
        bcc _asur_store
_asur_max:
        lda #32
_asur_store:
        sta air_radius
        jmp air_size_update_mask

air_size_update_mask:
        lda air_radius
        cmp #2
        bcs _asum_r2
        lda #$01
        ldx #2
        bra _asum_store
_asum_r2:
        cmp #3
        bcs _asum_r4
        lda #$03
        ldx #3
        bra _asum_store
_asum_r4:
        cmp #5
        bcs _asum_r8
        lda #$07
        ldx #4
        bra _asum_store
_asum_r8:
        cmp #9
        bcs _asum_r16
        lda #$0F
        ldx #6
        bra _asum_store
_asum_r16:
        cmp #17
        bcs _asum_r32
        lda #$1F
        ldx #8
        bra _asum_store
_asum_r32:
        lda #$3F
        ldx #10
_asum_store:
        sta air_mask
        stx air_dabs
        rts

air_size_calc_cells:
        ; bx0 = max(0, cur_cx - air_radius)
        sec
        lda cur_cx
        sbc air_radius
        sta bx0
        lda cur_cx+1
        sbc #0
        sta bx0+1
        bpl _ascc_x0ok
        lda #0
        sta bx0
        sta bx0+1
_ascc_x0ok:
        ; bx1 = min(CANVAS_X1, cur_cx + air_radius)
        clc
        lda cur_cx
        adc air_radius
        sta bx1
        lda cur_cx+1
        adc #0
        sta bx1+1
        lda bx1+1
        cmp #>CANVAS_X1
        bcc _ascc_y0
        bne _ascc_x1clamp
        lda bx1
        cmp #<CANVAS_X1
        bcc _ascc_y0
        beq _ascc_y0
_ascc_x1clamp:
        lda #<CANVAS_X1
        sta bx1
        lda #>CANVAS_X1
        sta bx1+1

_ascc_y0:
        sec
        lda cur_cy
        sbc air_radius
        bcs _ascc_y0cmp
        lda #CANVAS_Y0
        bra _ascc_y0store
_ascc_y0cmp:
        cmp #CANVAS_Y0
        bcs _ascc_y0store
        lda #CANVAS_Y0
_ascc_y0store:
        sta by0

        clc
        lda cur_cy
        adc air_radius
        bcs _ascc_y1clamp
        cmp #CANVAS_Y1
        bcc _ascc_y1store
        beq _ascc_y1store
_ascc_y1clamp:
        lda #CANVAS_Y1
_ascc_y1store:
        sta by1
        jmp tool_bbox_to_cells

air_size_draw_circle:
        lda cur_cx
        sta circ_cx
        lda cur_cx+1
        sta circ_cx+1
        lda cur_cy
        sta circ_cy
        lda air_radius
        sta circ_r
        lda #1
        sta circ_col
        lda #0
        sta circ_grad
        clc
        jmp draw_circle

; spacing_cycle - quick stand-in for the eventual Spacing requester.
; Presets control how often line/shape paths stamp the current brush.
spacing_cycle:
        lda spacing_idx
        clc
        adc #1
        cmp #4
        bcc +
        lda #0
+       sta spacing_idx
        lda #SPACING_MODE_EVERY
        sta spacing_mode
        ; fall through

spacing_load:
        ldx spacing_idx
        lda spacing_table,x
        sta spacing_every
        rts

spacing_table: .byte 1, 4, 8, 16

; tool_spaced_line - Bresenham line that stamps the current brush every spacing_every
; points. Inputs are line_x0/y0 -> line_x1/y1; draw_color is already selected.
tool_spaced_line:
        sec
        lda line_x1
        sbc line_x0
        sta sp_dx
        lda line_x1+1
        sbc line_x0+1
        sta sp_dx+1
        bpl _tsl_dx_pos

        lda #$FF
        sta sp_sx
        sec
        lda #0
        sbc sp_dx
        sta sp_dx
        lda #0
        sbc sp_dx+1
        sta sp_dx+1
        bra _tsl_do_dy

_tsl_dx_pos:
        lda #1
        sta sp_sx

_tsl_do_dy:
        lda #0
        sta sp_dy+1

        lda line_y1
        cmp line_y0
        bcs _tsl_dy_pos

        lda #$FF
        sta sp_sy
        sec
        lda line_y0
        sbc line_y1
        sta sp_dy
        bra _tsl_setup

_tsl_dy_pos:
        lda #1
        sta sp_sy
        sec
        lda line_y1
        sbc line_y0
        sta sp_dy

_tsl_setup:
        lda line_x0
        sta sp_x
        lda line_x0+1
        sta sp_x+1
        lda line_y0
        sta sp_y
        lda #0
        sta sp_tick
        sta sp_nt_acc
        sta sp_nt_acc+1
        lda spacing_mode
        sta sp_mode_runtime
        cmp #SPACING_MODE_CONT
        beq _tsl_run_cont
        cmp #SPACING_MODE_AIR
        beq _tsl_run_cont
        lda spacing_every
        bne _tsl_run_store
_tsl_run_cont:
        lda #1
_tsl_run_store:
        sta sp_run_every

        ; steps = max(dx, dy) + 1
        lda sp_dx+1
        bne _tsl_dx_bigger
        lda sp_dy
        cmp sp_dx
        bcc _tsl_dx_bigger
        beq _tsl_dx_bigger

        lda sp_dy
        sta sp_steps
        lda #0
        sta sp_steps+1
        bra _tsl_init_err

_tsl_dx_bigger:
        lda sp_dx
        sta sp_steps
        lda sp_dx+1
        sta sp_steps+1

_tsl_init_err:
        inc sp_steps
        bne _tsl_err_setup
        inc sp_steps+1

_tsl_err_setup:
        lda sp_steps
        sta sp_total_steps
        sec
        sbc #1
        sta sp_nt_denom
        lda sp_steps+1
        sta sp_total_steps+1
        sbc #0
        sta sp_nt_denom+1
        lda spacing_total
        cmp #2
        bcs _tsl_total_ok
        lda #2
_tsl_total_ok:
        sec
        sbc #1
        sta sp_nt_num

        sec
        lda sp_dx
        sbc sp_dy
        sta sp_err
        lda sp_dx+1
        sbc sp_dy+1
        sta sp_err+1

_tsl_loop:
        ; Always stamp start/end; inner points obey the spacing countdown.
        lda sp_mode_runtime
        cmp #SPACING_MODE_NTOTAL
        beq _tsl_ntotal_check
        lda sp_steps+1
        bne _tsl_tick_check
        lda sp_steps
        cmp #1
        beq _tsl_stamp
_tsl_tick_check:
        lda sp_tick
        beq _tsl_stamp
        dec sp_tick
        bra _tsl_after_stamp

_tsl_ntotal_check:
        lda sp_steps+1
        cmp sp_total_steps+1
        bne _tsl_ntotal_end
        lda sp_steps
        cmp sp_total_steps
        beq _tsl_stamp
_tsl_ntotal_end:
        lda sp_steps+1
        bne _tsl_ntotal_acc
        lda sp_steps
        cmp #1
        beq _tsl_stamp
_tsl_ntotal_acc:
        lda sp_nt_acc+1
        cmp sp_nt_denom+1
        bcc _tsl_after_stamp
        bne _tsl_ntotal_due
        lda sp_nt_acc
        cmp sp_nt_denom
        bcc _tsl_after_stamp
_tsl_ntotal_due:
        sec
        lda sp_nt_acc
        sbc sp_nt_denom
        sta sp_nt_acc
        lda sp_nt_acc+1
        sbc sp_nt_denom+1
        sta sp_nt_acc+1
        bra _tsl_stamp

_tsl_stamp:
        lda sp_x
        sta dab_x
        lda sp_x+1
        sta dab_x+1
        lda sp_y
        sta dab_y
        lda sp_mode_runtime
        cmp #SPACING_MODE_AIR
        bne _tsl_stamp_brush
        jsr sp_air_spray_current
        bra _tsl_stamp_done
_tsl_stamp_brush:
        jsr brush_dab
_tsl_stamp_done:
        lda sp_run_every
        sec
        sbc #1
        sta sp_tick

_tsl_after_stamp:
        lda sp_mode_runtime
        cmp #SPACING_MODE_NTOTAL
        bne _tsl_dec_steps_start
        clc
        lda sp_nt_acc
        adc sp_nt_num
        sta sp_nt_acc
        lda sp_nt_acc+1
        adc #0
        sta sp_nt_acc+1
_tsl_dec_steps_start:
        lda sp_steps
        bne _tsl_dec_steps
        dec sp_steps+1
_tsl_dec_steps:
        dec sp_steps

        lda sp_steps
        ora sp_steps+1
        beq _tsl_done

        lda sp_err
        asl
        sta sp_e2
        lda sp_err+1
        rol
        sta sp_e2+1

        clc
        lda sp_e2
        adc sp_dy
        sta sp_tmp
        lda sp_e2+1
        adc sp_dy+1
        bmi _tsl_skip_x
        ora sp_tmp
        beq _tsl_skip_x

        sec
        lda sp_err
        sbc sp_dy
        sta sp_err
        lda sp_err+1
        sbc sp_dy+1
        sta sp_err+1

        lda sp_sx
        bmi _tsl_x_dec
        inc sp_x
        bne _tsl_skip_x
        inc sp_x+1
        bra _tsl_skip_x
_tsl_x_dec:
        lda sp_x
        bne _tsl_x_dec2
        dec sp_x+1
_tsl_x_dec2:
        dec sp_x

_tsl_skip_x:
        sec
        lda sp_dx
        sbc sp_e2
        sta sp_tmp
        lda sp_dx+1
        sbc sp_e2+1
        bmi _tsl_loop
        ora sp_tmp
        beq _tsl_loop

        clc
        lda sp_err
        adc sp_dx
        sta sp_err
        lda sp_err+1
        adc sp_dx+1
        sta sp_err+1

        lda sp_sy
        bmi _tsl_y_dec
        inc sp_y
        bra _tsl_loop
_tsl_y_dec:
        dec sp_y
        bra _tsl_loop

_tsl_done:
        rts

sp_air_spray_current:
        ldx spacing_air_count
        bne _sasc_loop
        inx
_sasc_loop:
        stx ab_cnt
        jsr ab_next
        and air_mask
        sec
        sbc air_radius
        sta ab_dx
        jsr ab_next
        and air_mask
        sec
        sbc air_radius
        sta ab_dy

        ldx #0
        lda ab_dx
        bpl _sasc_xpos
        ldx #$FF
_sasc_xpos:
        clc
        adc sp_x
        sta dab_x
        txa
        adc sp_x+1
        sta dab_x+1

        clc
        lda sp_y
        adc ab_dy
        sta dab_y
        jsr brush_dab

        ldx ab_cnt
        dex
        bne _sasc_loop
        rts

;--- shape: rubber-band preview; drag with either button (tool_btn), left=FG right=BG ---
th_shape:
        lda cur_tool
        cmp #TOOL_POLYGON
        bne _ths_notpoly
        jmp th_polygon
_ths_notpoly:
        cmp #TOOL_ELLIPSE
        bne _ths_generic
        jmp th_ellipse
_ths_generic:
        lda tool_drag_active
        bne _ths_active
        ; idle: look for a press that started on the canvas
        lda mouse_left_click
        beq _ths_chkr
        jsr tool_in_canvas
        bcc _ths_done
        lda #MOUSE_BUTTON_LEFT
        sta tool_btn
        lda cur_fg
        sta draw_color
        jmp tool_shape_begin
_ths_chkr:
        lda mouse_right_click
        beq _ths_idle
        jsr tool_in_canvas
        bcc _ths_done
        lda #MOUSE_BUTTON_RIGHT
        sta tool_btn
        lda cur_bg
        sta draw_color
        jmp tool_shape_begin
_ths_idle:
        lda cur_tool
        cmp #TOOL_RECT
        beq _ths_shape_guide
        cmp #TOOL_CIRCLE
        beq _ths_shape_guide
        cmp #TOOL_ELLIPSE
        bne _ths_done
_ths_shape_guide:
        jmp tool_rect_idle
_ths_done:
        rts
_ths_active:
        ; dragging: commit when the starting button is released
        lda mouse_buttons
        and tool_btn
        bne _ths_preview
        jmp tool_shape_commit
_ths_preview:
        jmp tool_shape_preview

;--- ellipse: DPaint-style size phase, active resize phase, then rotation commit ---
th_ellipse:
        lda ell_state
        beq _te_idle
        cmp #1
        beq _te_sizing
        cmp #2
        beq _te_active
        jmp _te_rotating

_te_idle:
        lda mouse_left_click
        beq _te_chkr
        jsr tool_in_canvas
        bcc _te_done
        lda #MOUSE_BUTTON_LEFT
        sta tool_btn
        lda cur_fg
        sta draw_color
        jmp tool_ellipse_begin
_te_chkr:
        lda mouse_right_click
        beq _te_idle_guide
        jsr tool_in_canvas
        bcc _te_done
        lda #MOUSE_BUTTON_RIGHT
        sta tool_btn
        lda cur_bg
        sta draw_color
        jmp tool_ellipse_begin
_te_idle_guide:
        jmp tool_rect_idle
_te_done:
        rts

_te_sizing:
        lda mouse_buttons
        and tool_btn
        bne _te_size_preview
        lda #2
        sta ell_state
        jsr tool_ellipse_latch_radii
        jmp tool_shape_preview
_te_size_preview:
        jmp tool_shape_preview

_te_active:
        lda mouse_left_click
        beq _te_active_chkr
        jsr tool_in_canvas
        bcc _te_active_preview
        lda #MOUSE_BUTTON_LEFT
        sta tool_btn
        bra _te_begin_rotate
_te_active_chkr:
        lda mouse_right_click
        beq _te_active_preview
        jsr tool_in_canvas
        bcc _te_active_preview
        lda #MOUSE_BUTTON_RIGHT
        sta tool_btn
_te_begin_rotate:
        jsr tool_ellipse_latch_radii
        lda #3
        sta ell_state
        lda #$FF
        sta ell_last_deg
        sta ell_last_deg+1
        jsr tool_ellipse_update_angle
        lda ell_angle
        sta ell_start_angle
        lda #0
        sta ell_angle
        jsr tool_ellipse_show_angle
        jmp tool_shape_preview
_te_active_preview:
        jmp tool_shape_preview

_te_rotating:
        lda mouse_buttons
        and tool_btn
        beq _te_commit
        jsr tool_ellipse_update_rotation
        jsr tool_ellipse_show_angle
        jmp tool_shape_preview
_te_commit:
        jsr tool_ellipse_update_rotation
        jsr tool_shape_commit
        lda #0
        sta ell_state
        jmp tool_ellipse_clear_angle

tool_ellipse_begin:
        jsr tool_shape_begin
        lda #1
        sta ell_state
        lda #0
        sta ell_angle
        rts

;--- polygon: click corners; click near origin or Space closes back to origin ---
th_polygon:
        lda tool_drag_active
        bne _tpg_active

        lda mouse_left_click
        beq _tpg_chkr
        jsr tool_in_canvas
        bcc _tpg_done
        lda #MOUSE_BUTTON_LEFT
        sta tool_btn
        lda cur_fg
        sta draw_color
        jmp tool_polygon_begin
_tpg_chkr:
        lda mouse_right_click
        beq _tpg_done
        jsr tool_in_canvas
        bcc _tpg_done
        lda #MOUSE_BUTTON_RIGHT
        sta tool_btn
        lda cur_bg
        sta draw_color
        jmp tool_polygon_begin
_tpg_done:
        rts

_tpg_active:
        jsr tool_clip_canvas
        lda tool_has_prev
        beq _tpg_clean
        jsr tool_restore_prev
_tpg_clean:
        jsr tool_clamp_cursor

        lda KEY_ASCII
        beq _tpg_mouse
        cmp #$1B                ; ESC cancels the in-progress polygon
        beq _tpg_cancel_key
        cmp #$20                ; SPACE completes the polygon back to origin
        beq _tpg_space_key
        cmp #$A0                ; tolerate PETSCII shifted/nonbreaking space too
        bne _tpg_mouse
_tpg_space_key:
        lda #0
        sta KEY_ASCII
        lda pg_filled_mode
        beq _tpg_space_count
        lda cur_fg              ; filled polygon completes with FG fill
        sta draw_color
_tpg_space_count:
        lda pg_count
        cmp #3
        bcc _tpg_draw
        jmp tool_polygon_commit
_tpg_cancel_key:
        lda #0
        sta KEY_ASCII
        jmp tool_polygon_cancel

_tpg_mouse:
        lda mouse_left_click
        ora mouse_right_click
        beq _tpg_draw
        jsr tool_in_canvas
        bcc _tpg_draw
        jsr tool_clamp_cursor
        lda pg_count
        cmp #3
        bcc _tpg_add
        jsr tool_polygon_at_origin
        bcs _tpg_commit
_tpg_add:
        lda pg_count
        cmp #32
        bcs _tpg_commit
        jsr tool_polygon_add_cur
        bra _tpg_draw
_tpg_commit:
        lda pg_count
        cmp #3
        bcc _tpg_draw
        jmp tool_polygon_commit

_tpg_draw:
        jsr tool_polygon_calc_cells
        jsr tool_polygon_draw_preview
        jsr tool_save_cur_cells
        lda #1
        sta tool_has_prev
        jmp tool_clip_off

;--- brush selector: drag a rectangle to capture a custom brush ---
th_brushsel:
        lda brushsel_poly_mode
        beq _thb_rect
        jmp th_brushpoly
_thb_rect:
        lda tool_drag_active
        bne _thb_active

        lda mouse_left_click
        beq _thb_chkr
        jsr tool_in_canvas
        bcc _thb_done
        lda #MOUSE_BUTTON_LEFT
        sta tool_btn
        jmp tool_brushsel_begin
_thb_chkr:
        lda mouse_right_click
        beq _thb_done
        jsr tool_in_canvas
        bcc _thb_done
        lda #MOUSE_BUTTON_RIGHT
        sta tool_btn
        jmp tool_brushsel_begin
_thb_active:
        lda mouse_buttons
        and tool_btn
        bne _thb_preview
        jmp tool_brushsel_commit
_thb_preview:
        jmp tool_brushsel_preview
_thb_done:
        jmp tool_brushsel_idle

;--- polygonal brush selector: click vertices like Polygon; Space closes selection ---
th_brushpoly:
        lda tool_drag_active
        bne _thbp_active

        lda mouse_left_click
        beq _thbp_chkr
        jsr tool_in_canvas
        bcc _thbp_done
        lda #MOUSE_BUTTON_LEFT
        sta tool_btn
        jmp tool_brushpoly_begin
_thbp_chkr:
        lda mouse_right_click
        beq _thbp_done
        jsr tool_in_canvas
        bcc _thbp_done
        lda #MOUSE_BUTTON_RIGHT
        sta tool_btn
        jmp tool_brushpoly_begin
_thbp_done:
        rts

_thbp_active:
        jsr tool_clip_canvas
        lda tool_has_prev
        beq _thbp_clean
        jsr tool_restore_prev
_thbp_clean:
        jsr tool_clamp_cursor

        lda KEY_ASCII
        beq _thbp_mouse
        cmp #$1B                ; ESC cancels the in-progress polygon selector
        beq _thbp_cancel_key
        cmp #$20                ; SPACE closes back to origin and captures
        beq _thbp_space_key
        cmp #$A0
        bne _thbp_mouse
_thbp_space_key:
        lda #0
        sta KEY_ASCII
        lda pg_count
        cmp #3
        bcc _thbp_draw
        jmp tool_brushpoly_commit
_thbp_cancel_key:
        lda #0
        sta KEY_ASCII
        jmp tool_polygon_cancel

_thbp_mouse:
        lda mouse_left_click
        ora mouse_right_click
        beq _thbp_draw
        jsr tool_in_canvas
        bcc _thbp_draw
        jsr tool_clamp_cursor
        lda pg_count
        cmp #3
        bcc _thbp_add
        jsr tool_polygon_at_origin
        bcs _thbp_commit
_thbp_add:
        lda pg_count
        cmp #32
        bcs _thbp_commit
        jsr tool_polygon_add_cur
        bra _thbp_draw
_thbp_commit:
        lda pg_count
        cmp #3
        bcc _thbp_draw
        jmp tool_brushpoly_commit

_thbp_draw:
        jsr tool_polygon_calc_cells
        jsr tool_brushpoly_draw_preview
        jsr tool_save_cur_cells
        lda #1
        sta tool_has_prev
        jmp tool_clip_off

;--- curve: 3 clicks (p0, p1, then move-to-bend + click commits); preview between ---
th_curve:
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

; cbb_fold - fold 16-bit cbb_v into bx0(min)/bx1(max)
cbb_fold:
        lda cbb_v+1
        cmp bx0+1
        bcc _cf_setlo
        bne _cf_chkhi
        lda cbb_v
        cmp bx0
        bcs _cf_chkhi
_cf_setlo:
        lda cbb_v
        sta bx0
        lda cbb_v+1
        sta bx0+1
_cf_chkhi:
        lda bx1+1
        cmp cbb_v+1
        bcc _cf_sethi
        bne _cf_done
        lda bx1
        cmp cbb_v
        bcs _cf_done
_cf_sethi:
        lda cbb_v
        sta bx1
        lda cbb_v+1
        sta bx1+1
_cf_done:
        rts

; cbb_foldy - fold A into by0(min)/by1(max)
cbb_foldy:
        cmp by0
        bcs _cfy_hi
        sta by0
_cfy_hi:
        cmp by1
        bcc _cfy_done
        sta by1
_cfy_done:
        rts

;--- text: click places a char cursor, then type via the keyboard ($D610) ---
; Chars are rendered as bitmap pixels on the 8px character grid.
; Enter -> next line at the start column, DEL -> back a cell, Esc -> finish.
th_text:
        ; left/right click in the canvas (re)places the text cursor
        lda mouse_left_click
        beq _tht_chkr
        lda cur_fg
        sta draw_color
        bra _tht_place
_tht_chkr:
        lda mouse_right_click
        beq _tht_type
        lda cur_bg
        sta draw_color
_tht_place:
        jsr tool_in_canvas
        bcc _tht_type
        jsr tool_clamp_cursor
        ; tx_col = snapped/clamped x / 8, tx_row = snapped/clamped y / 8
        lda cur_cx+1
        sta tx_tmp
        lda cur_cx
        lsr tx_tmp
        ror
        lsr tx_tmp
        ror
        lsr tx_tmp
        ror
        cmp #(CANVAS_X1/8)+1
        bcc _tht_colok
        lda #(CANVAS_X1/8)
_tht_colok:
        sta tx_col
        sta tx_start_col
        lda cur_cy
        lsr
        lsr
        lsr
        sta tx_row
        lda #1
        sta tx_active

_tht_type:
        lda tx_active
        beq _tht_done
        lda KEY_ASCII
        beq _tht_done
        sta tx_key
        lda #0
        sta KEY_ASCII           ; acknowledge (advance keyboard queue)
        lda tx_key
        cmp #$0D                ; RETURN
        beq _tht_enter
        cmp #$14                ; DEL
        beq _tht_back
        cmp #$1B                ; ESC -> finish
        beq _tht_esc
        cmp #$20
        bcc _tht_done           ; control chars: ignore
        cmp #$7B
        bcs _tht_done           ; >= '{' : ignore
        ; printable - case preserved (shift -> uppercase via $D610), drawn as pixels
        sta tx_key
        jsr undo_capture
        jsr tool_text_drawchar
        inc tx_col
        lda tx_col
        cmp #(CANVAS_X1/8)+1
        bcc _tht_done
        ; hit the toolbar edge -> wrap to next line at start column
        lda tx_start_col
        sta tx_col
        inc tx_row
        bra _tht_clamprow
_tht_enter:
        lda tx_start_col
        sta tx_col
        inc tx_row
_tht_clamprow:
        lda tx_row
        cmp #25
        bcc _tht_done
        lda #24
        sta tx_row
        bra _tht_done
_tht_back:
        lda tx_col
        beq _tht_done
        dec tx_col
        bra _tht_done
_tht_esc:
        lda #0
        sta tx_active
_tht_done:
        rts

;---------------------------------------------------------------------------------------
; tool_text_drawchar - render tx_key as PIXELS at char cell (tx_col,tx_row) in draw_color.
; Reads the 8x8 1bpp glyph from the MEGA65 char ROM mixed-case set ($FF7E800), so both
; lowercase (a-z) and uppercase (A-Z, shifted) print. Only lit pixels are plotted, so
; text overlays the existing image and becomes part of the bitmap.
;---------------------------------------------------------------------------------------
tool_text_drawchar:
        jsr tool_clip_canvas
        ; charset offset: a-z ($61-$7A) -> 1..26; everything else as-is (A-Z=65..90, etc.)
        lda tx_key
        cmp #$61
        bcc _tdc_off
        cmp #$7B
        bcs _tdc_off
        sec
        sbc #$60
_tdc_off:
        jsr tool_glyph_load             ; A = offset -> glyph_buf[0..7]
        ; base pixel x = tx_col*8 (16-bit) -> gl_tmp ; base y = tx_row*8 -> gl_basey
        lda tx_col
        sta gl_tmp
        lda #0
        sta gl_tmp+1
        asl gl_tmp
        rol gl_tmp+1
        asl gl_tmp
        rol gl_tmp+1
        asl gl_tmp
        rol gl_tmp+1
        lda tx_row
        asl
        asl
        asl
        sta gl_basey
        lda #0
        sta gl_row
_tdc_row:
        ldx gl_row
        lda glyph_buf,x
        sta gl_bits
        lda #0
        sta gl_col
_tdc_col:
        asl gl_bits                     ; bit7 (leftmost) -> carry
        bcc _tdc_skip
        lda gl_tmp                      ; plot_x = base x + col
        clc
        adc gl_col
        sta plot_x
        lda gl_tmp+1
        adc #0
        sta plot_x+1
        lda gl_basey                    ; plot_y = base y + row
        clc
        adc gl_row
        sta plot_y
        lda draw_color
        sta plot_col
        jsr plot_pixel
_tdc_skip:
        inc gl_col
        lda gl_col
        cmp #8
        bne _tdc_col
        inc gl_row
        lda gl_row
        cmp #8
        bne _tdc_row
        jmp tool_clip_off


;---------------------------------------------------------------------------------------
; tool_glyph_load - A = charset offset; DMA the 8-byte glyph from char ROM to glyph_buf.
; Char ROM mixed-case set is at $FF7E800 (= MB $FF, bank $07, addr $E800).
;---------------------------------------------------------------------------------------
tool_glyph_load:
        sta gl_tmp                      ; offset * 8
        lda #0
        sta gl_tmp+1
        asl gl_tmp
        rol gl_tmp+1
        asl gl_tmp
        rol gl_tmp+1
        asl gl_tmp
        rol gl_tmp+1
        clc
        lda gl_tmp
        adc #<$E800
        sta gl_src
        lda gl_tmp+1
        adc #>$E800
        sta gl_src+1
        lda #$00
        sta $D707
        .byte $80, $FF                  ; source megabyte = $FF
        .byte $81, $00                  ; dest megabyte = 0
        .byte $00                       ; end of options
        .byte $00                       ; command = COPY
        .word 8                         ; count
gl_src:
        .word 0                         ; source address (self-modified)
        .byte $07                       ; source bank ($FF7xxxx)
        .word glyph_buf                 ; dest address (bank 0)
        .byte $00                       ; dest bank
        .byte $00                       ; command high
        .word $0000                     ; modulo
        rts

;=======================================================================================
; MAGNIFY (fat bits) - modal zoomed pixel editor.
;
; DeluxePaint-style SPLIT view: the LEFT of the canvas keeps showing the normal 1x
; image; the RIGHT half (x >= MAG_SPLIT_X) shows a MAG_Z x magnified region. On enter:
; snapshot the page to SNAPSHOT_BASE (editable source), render the zoom into the right
; half. While active, painting in the right half maps the cursor to a source pixel,
; pokes it in the snapshot, redraws that Z x Z block, and (if the pixel is visible in the
; left 1x view) updates it there too. On exit: copy the edited snapshot to the canvas.
; The snapshot page is $50000 = $40000 + $10000, same FCM cell layout, so a source byte
; address is just the canvas offset in bank $05.
;=======================================================================================
MAG_SPLIT_X = 152               ; left = normal (x 0..151), right = zoom (x 152..295)
MAG_RIGHTW  = 144               ; zoom area width on screen (296 - 152)
MAG_VY_MIN  = CANVAS_Y0         ; 10
MAG_PAN     = 4                 ; source pixels scrolled per arrow-key press
MAG_ZSH_MIN = 1                 ; zoom shift range: 1=2x .. 4=16x
MAG_ZSH_MAX = 4
MAG_ZSH_DEF = 2                 ; default 4x

; mag_set_zoom - A = zoom shift (1..4); set mag_z, view dims, and origin clamps
mag_set_zoom:
        sta mag_zsh
        lda #1                  ; mag_z = 1 << zsh
        ldx mag_zsh
_msz_zl:
        asl
        dex
        bne _msz_zl
        sta mag_z
        lda #MAG_RIGHTW         ; mag_vieww = MAG_RIGHTW >> zsh
        ldx mag_zsh
_msz_wl:
        lsr
        dex
        bne _msz_wl
        sta mag_vieww
        lda #(SCREEN_H-CANVAS_Y0)   ; mag_viewh = 190 >> zsh
        ldx mag_zsh
_msz_hl:
        lsr
        dex
        bne _msz_hl
        sta mag_viewh
        ; mag_vxmax = CANVAS_X1 - mag_vieww + 1  (16-bit)
        sec
        lda #<(CANVAS_X1+1)
        sbc mag_vieww
        sta mag_vxmax
        lda #>(CANVAS_X1+1)
        sbc #0
        sta mag_vxmax+1
        ; mag_vymax = CANVAS_Y1 - mag_viewh + 1
        sec
        lda #(CANVAS_Y1+1)
        sbc mag_viewh
        sta mag_vymax
        ; mag_amask = 256 - mag_z  (align a screen coord down to a zoom block)
        lda #0
        sec
        sbc mag_z
        sta mag_amask
        rts

; mag_zoom_in/out - toolbar Zoom button handlers. Outside magnify they only set the
; pending scale used by the next magnify pick; inside magnify they re-render at scale.
mag_zoom_in:
        lda mag_zsh
        bne _mzi_have
        lda #MAG_ZSH_DEF
_mzi_have:
        cmp #MAG_ZSH_MAX
        bcs mz_done
        clc
        adc #1
        bra mag_zoom_apply

mag_zoom_out:
        lda mag_zsh
        bne _mzo_have
        lda #MAG_ZSH_DEF
_mzo_have:
        cmp #MAG_ZSH_MIN+1
        bcc mz_done
        sec
        sbc #1

mag_zoom_apply:
        pha
        lda mag_on
        bne mza_active
        pla
        jsr mag_set_zoom
mz_done:
        rts
mza_active:
        pla
        jmp mag_rezoom

;---------------------------------------------------------------------------------------
; mag_enter - toggle: enter magnify (or exit if already on)
;---------------------------------------------------------------------------------------
; mag_toggle - MG icon click: exit if on, cancel pick if armed, else arm region-pick
mag_toggle:
        lda mag_on
        beq _mt_chkpick
        jmp mag_exit
_mt_chkpick:
        lda mag_pick
        beq _mt_arm
        ; cancel an armed pick (erase the rectangle)
        lda tool_has_prev
        beq _mt_cancel
        jsr tool_restore_prev
_mt_cancel:
        lda #0
        sta mag_pick
        jsr tool_clear_edit_state
        jmp ui_tools_all
_mt_arm:
        lda tool_has_prev
        beq _mt_arm_clean
        jsr tool_restore_prev
_mt_arm_clean:
        jsr tool_clear_edit_state
        lda mag_zsh             ; first time? set default zoom
        bne _mt_arm_z
        lda #MAG_ZSH_DEF
_mt_arm_z:
        jsr mag_set_zoom        ; (re)derive view dims for current zoom
        jsr tool_snapshot_page  ; snapshot clean canvas -> $50000 (has_prev=0)
        lda #1
        sta mag_pick
        jmp ui_tools_all

; mag_leave - exit magnify / cancel pick (used when another tool is selected)
mag_leave:
        lda mag_on
        beq _mlv_chkpick
        jmp mag_exit
_mlv_chkpick:
        lda mag_pick
        beq _mlv_done
        lda tool_has_prev
        beq _mlv_clr
        jsr tool_restore_prev
_mlv_clr:
        lda #0
        sta mag_pick
        jsr tool_clear_edit_state
_mlv_done:
        rts

; mag_divider - vertical line between the normal and zoom views
mag_divider:
        lda #<(MAG_SPLIT_X-1)
        sta rect_x
        lda #>(MAG_SPLIT_X-1)
        sta rect_x+1
        lda #CANVAS_Y0
        sta rect_y
        lda #1
        sta rect_w
        lda #0
        sta rect_w+1
        lda #(SCREEN_H-CANVAS_Y0)
        sta rect_h
        lda #1
        sta rect_col
        lda #0
        sta rect_grad
        sec
        jmp draw_rect

;---------------------------------------------------------------------------------------
; mag_exit - copy the edited source back to the canvas, leave magnify
;---------------------------------------------------------------------------------------
mag_exit:
        lda #<SNAPSHOT_BASE
        sta cv_copy_src
        lda #>SNAPSHOT_BASE
        sta cv_copy_src+1
        lda #`SNAPSHOT_BASE
        sta cv_copy_src+2
        lda #<CHAR_DATA
        sta cv_copy_dst
        lda #>CHAR_DATA
        sta cv_copy_dst+1
        lda #`CHAR_DATA
        sta cv_copy_dst+2
        jsr canvas_copy_page
        jsr tool_clear_edit_state
        lda #0
        sta mag_on
        sta mag_pick
        jmp ui_draw             ; restore chrome + button states

;---------------------------------------------------------------------------------------
; mag_pick_handle - armed: show a rubber rectangle of the region to magnify; click chooses
;---------------------------------------------------------------------------------------
mag_pick_handle:
        jsr tool_clip_canvas
        lda tool_has_prev
        beq _mp_nores
        jsr tool_restore_prev
_mp_nores:
        jsr mag_pick_origin     ; candidate origin -> mag_cvx/cvy, bbox -> bx0/bx1/by0/by1
        ; draw the rectangle outline (white) at the candidate region
        lda bx0
        sta rect_x
        lda bx0+1
        sta rect_x+1
        lda by0
        sta rect_y
        lda mag_vieww
        sta rect_w
        lda #0
        sta rect_w+1
        lda mag_viewh
        sta rect_h
        lda #1
        sta rect_col
        lda #0
        sta rect_grad
        clc                     ; outline
        jsr draw_rect
        jsr tool_bbox_to_cells
        jsr tool_save_cur_cells
        lda #1
        sta tool_has_prev
        jsr tool_clip_off
        ; click chooses the region and enters magnify
        lda mouse_left_click
        ora mouse_right_click
        beq _mp_done
        jsr tool_in_canvas
        bcc _mp_done
        jsr tool_restore_prev   ; erase the pick rectangle (clean canvas from snapshot)
        jsr undo_capture        ; undo returns to the pre-magnify canvas after edits/exit
        lda mag_cvx
        sta mag_vx
        lda mag_cvx+1
        sta mag_vx+1
        lda mag_cvy
        sta mag_vy
        lda #0
        sta mag_pick
        ; Clear any tool drag/edit state that may have leaked in from the normal
        ; canvas (an interrupted line/shape drag would otherwise make the first
        ; click in the zoom commit a line from the stale anchor instead of a dot).
        jsr tool_clear_edit_state
        lda #1
        sta mag_on
        sta mag_suppress        ; view-render mode (the draw redirect is off until a tool runs)
        jsr mag_render          ; snapshot ($50000) is already the clean source
        jsr mag_divider
        jsr ui_tools_all
_mp_done:
        rts

;---------------------------------------------------------------------------------------
; mag_pick_origin - candidate view origin = cursor - half view, clamped to the canvas.
; Sets mag_cvx(w)/mag_cvy and the pixel bbox bx0/bx1/by0/by1 of the region rectangle.
;---------------------------------------------------------------------------------------
mag_pick_origin:
        lda mag_vieww
        lsr
        sta mag_hw              ; half view width
        lda mag_viewh
        lsr
        sta mag_hh
        ; cvx = mouse_x - hw  (clamp 0 .. mag_vxmax)
        sec
        lda mouse_x
        sbc mag_hw
        sta mag_cvx
        lda mouse_x+1
        sbc #0
        sta mag_cvx+1
        bpl _mpo_xlo
        lda #0
        sta mag_cvx
        sta mag_cvx+1
_mpo_xlo:
        lda mag_cvx+1
        cmp mag_vxmax+1
        bcc _mpo_xok
        bne _mpo_xmax
        lda mag_cvx
        cmp mag_vxmax
        bcc _mpo_xok
        beq _mpo_xok
_mpo_xmax:
        lda mag_vxmax
        sta mag_cvx
        lda mag_vxmax+1
        sta mag_cvx+1
_mpo_xok:
        ; cvy = mouse_y - hh  (clamp MAG_VY_MIN .. mag_vymax)
        lda mouse_y
        sec
        sbc mag_hh
        bcs _mpo_ypos
        lda #MAG_VY_MIN
        bra _mpo_ystore
_mpo_ypos:
        cmp #MAG_VY_MIN
        bcs _mpo_ychk
        lda #MAG_VY_MIN
        bra _mpo_ystore
_mpo_ychk:
        cmp mag_vymax
        bcc _mpo_ystore
        beq _mpo_ystore
        lda mag_vymax
_mpo_ystore:
        sta mag_cvy
        ; pixel bbox of the rectangle: bx0=cvx, bx1=cvx+vieww-1, by0=cvy, by1=cvy+viewh-1
        lda mag_cvx
        sta bx0
        lda mag_cvx+1
        sta bx0+1
        clc
        lda mag_cvx
        adc mag_vieww
        sta bx1
        lda mag_cvx+1
        adc #0
        sta bx1+1
        lda bx1
        bne _mpo_bx1
        dec bx1+1
_mpo_bx1:
        dec bx1
        lda mag_cvy
        sta by0
        clc
        adc mag_viewh
        sta by1
        dec by1
        rts

;---------------------------------------------------------------------------------------
; mag_check_pan - arrow keys scroll the magnified region (then re-render)
;---------------------------------------------------------------------------------------
mag_check_pan:
        lda KEY_ASCII
        bne _mcp_key
        rts
_mcp_key:
        sta mag_key
        lda #0
        sta KEY_ASCII           ; acknowledge
        lda mag_key
        cmp #$1D                ; CRSR right
        beq _mcp_right
        cmp #$9D                ; CRSR left
        beq _mcp_left
        cmp #$11                ; CRSR down
        beq _mcp_down
        cmp #$91                ; CRSR up
        beq _mcp_up
        cmp #$3E                ; '>' zoom in
        beq _mcp_zin
        cmp #$2B                ; '+' zoom in (alt)
        beq _mcp_zin
        cmp #$3C                ; '<' zoom out
        beq _mcp_zout
        cmp #$2D                ; '-' zoom out (alt)
        beq _mcp_zout
        rts
_mcp_right:
        clc
        lda mag_vx
        adc #MAG_PAN
        sta mag_vx
        lda mag_vx+1
        adc #0
        sta mag_vx+1
        lda mag_vx+1            ; clamp <= mag_vxmax
        cmp mag_vxmax+1
        bcc _mcp_render
        bne _mcp_vxmax
        lda mag_vx
        cmp mag_vxmax
        bcc _mcp_render
        beq _mcp_render
_mcp_vxmax:
        lda mag_vxmax
        sta mag_vx
        lda mag_vxmax+1
        sta mag_vx+1
        bra _mcp_render
_mcp_left:
        sec
        lda mag_vx
        sbc #MAG_PAN
        sta mag_vx
        lda mag_vx+1
        sbc #0
        sta mag_vx+1
        bpl _mcp_render
        lda #0                  ; underflow -> 0
        sta mag_vx
        sta mag_vx+1
        bra _mcp_render
_mcp_down:
        lda mag_vy
        clc
        adc #MAG_PAN
        cmp mag_vymax
        bcc _mcp_vyok
        beq _mcp_vyok
        lda mag_vymax
_mcp_vyok:
        sta mag_vy
        bra _mcp_render
_mcp_up:
        lda mag_vy
        sec
        sbc #MAG_PAN
        cmp #MAG_VY_MIN
        bcs _mcp_vyset
        lda #MAG_VY_MIN
_mcp_vyset:
        sta mag_vy
        bra _mcp_render
_mcp_zin:
        lda mag_zsh
        cmp #MAG_ZSH_MAX
        bcs _mcp_render         ; already max
        clc
        adc #1
        jmp mag_rezoom
_mcp_zout:
        lda mag_zsh
        cmp #MAG_ZSH_MIN+1
        bcc _mcp_render         ; already min
        sec
        sbc #1
        jmp mag_rezoom
_mcp_render:
        jmp mag_render

;---------------------------------------------------------------------------------------
; mag_rezoom - A = new zoom shift; recentre the view, re-derive dims, re-render
;---------------------------------------------------------------------------------------
mag_rezoom:
        pha
        ; current view centre: cx = mag_vx + mag_vieww/2, cy = mag_vy + mag_viewh/2
        lda mag_vieww
        lsr
        clc
        adc mag_vx
        sta mag_cvx
        lda #0
        adc mag_vx+1
        sta mag_cvx+1
        lda mag_viewh
        lsr
        clc
        adc mag_vy
        sta mag_cvy
        pla
        jsr mag_set_zoom        ; new dims for the new zoom
        ; new origin = centre - new half view, clamp
        lda mag_vieww
        lsr
        sta mag_hw
        lda mag_viewh
        lsr
        sta mag_hh
        sec
        lda mag_cvx
        sbc mag_hw
        sta mag_vx
        lda mag_cvx+1
        sbc #0
        sta mag_vx+1
        bpl _mrz_xlo
        lda #0
        sta mag_vx
        sta mag_vx+1
_mrz_xlo:
        lda mag_vx+1            ; clamp <= mag_vxmax
        cmp mag_vxmax+1
        bcc _mrz_xok
        bne _mrz_xmax
        lda mag_vx
        cmp mag_vxmax
        bcc _mrz_xok
        beq _mrz_xok
_mrz_xmax:
        lda mag_vxmax
        sta mag_vx
        lda mag_vxmax+1
        sta mag_vx+1
_mrz_xok:
        sec
        lda mag_cvy
        sbc mag_hh
        bcs _mrz_ypos
        lda #MAG_VY_MIN
_mrz_ypos:
        cmp #MAG_VY_MIN
        bcs _mrz_ychk
        lda #MAG_VY_MIN
_mrz_ychk:
        cmp mag_vymax
        bcc _mrz_ystore
        beq _mrz_ystore
        lda mag_vymax
_mrz_ystore:
        sta mag_vy
        jmp mag_render

;---------------------------------------------------------------------------------------
; mag_handle - per-frame magnify interaction. Pan/zoom keys, then run the selected tool
; with the mouse remapped to SOURCE coordinates (drawing redirects to source + both views
; through plot_pixel's magnify hook). Tools work on EITHER side of the split.
;---------------------------------------------------------------------------------------
mag_handle:
        jsr mag_check_pan       ; arrow keys pan, '>'/'<' zoom
        jsr tool_in_canvas      ; real mouse over the canvas?
        bcc _mh_outside
        jsr mag_mouse_to_source ; -> msrc_x/msrc_y
        lda mouse_x             ; save real mouse, override with source coords
        sta msave_x
        lda mouse_x+1
        sta msave_x+1
        lda mouse_y
        sta msave_y
        lda msrc_x
        sta mouse_x
        lda msrc_x+1
        sta mouse_x+1
        lda msrc_y
        sta mouse_y
        lda #0
        sta mag_suppress        ; ENABLE the draw redirect for the tool only
        ; dispatch the selected tool (shapes commit-only; curve unsupported here)
        ldx cur_tool
        lda tool_class,x
        cmp #TC_SHAPE
        beq _mh_shape
        cmp #TC_CURVE
        beq _mh_restore
        jsr th_normal
        bra _mh_restore
_mh_shape:
        jsr th_shape_mag
_mh_restore:
        lda #1
        sta mag_suppress        ; back to view-render mode (no redirect)
        lda msave_x
        sta mouse_x
        lda msave_x+1
        sta mouse_x+1
        lda msave_y
        sta mouse_y
_mh_done:
        rts
_mh_outside:
        ; If a magnify shape drag releases outside the canvas, cancel it here.
        ; Otherwise the next in-canvas click can commit from a stale anchor.
        lda tool_drag_active
        beq _mh_done
        lda mouse_buttons
        and tool_btn
        bne _mh_done
        jsr tool_clear_edit_state
        rts

;---------------------------------------------------------------------------------------
; mag_mouse_to_source - real mouse -> source pixel (msrc_x 16-bit, msrc_y)
;   left half  (x < MAG_SPLIT_X): source = mouse (1x view shows source x 0..151)
;   right half (zoom)           : source = mag_v + (mouse - split)/zoom
;---------------------------------------------------------------------------------------
mag_mouse_to_source:
        lda mouse_x+1
        bne _mms_right
        lda mouse_x
        cmp #MAG_SPLIT_X
        bcs _mms_right
        lda mouse_x
        sta msrc_x
        lda mouse_x+1
        sta msrc_x+1
        lda mouse_y
        sta msrc_y
        rts
_mms_right:
        sec
        lda mouse_x
        sbc #<MAG_SPLIT_X
        sta msp_tmp
        lda mouse_x+1
        sbc #>MAG_SPLIT_X
        sta msp_tmp+1
        ldx mag_zsh
_mms_xd:
        lsr msp_tmp+1
        ror msp_tmp
        dex
        bne _mms_xd
        clc
        lda mag_vx
        adc msp_tmp
        sta msrc_x
        lda mag_vx+1
        adc msp_tmp+1
        sta msrc_x+1
        lda mouse_y
        sec
        sbc #CANVAS_Y0
        ldx mag_zsh
_mms_yd:
        lsr
        dex
        bne _mms_yd
        clc
        adc mag_vy
        sta msrc_y
        rts

;---------------------------------------------------------------------------------------
; magnify_plot - plot_pixel hook: plot_x/plot_y are SOURCE coords. Writes are DIRECT
; pokes only (NEVER calls plot_pixel/draw_rect) - this is invoked per-pixel from inside
; draw_line/draw_circle/fill_hline, so it must not touch their line_*/rect_* state.
; Updates: source image ($50000), the left 1x view (if visible), and the zoom block.
;---------------------------------------------------------------------------------------
magnify_plot:
        lda plot_x
        sta mag_x
        lda plot_x+1
        sta mag_x+1
        lda plot_y
        sta mag_y
        lda plot_col
        sta mag_col
        ; Preview mode (shape rubber-band): draw the zoom block ONLY, leaving the
        ; source page ($50000) and the 1x left view untouched so the preview can be
        ; erased by re-rendering the zoom from the (still-clean) source.
        lda mag_preview
        bne _mgp_zoom
        ; 1) source image ($50000)  (mag_setptr -> PTR = $05:offset)
        jsr mag_setptr
        ldz #0
        lda mag_col
        sta [PTR],z
        ; 2) left 1x view: if source x < MAG_SPLIT_X, write the same offset in bank 4
        lda plot_x+1
        bne _mgp_zoom
        lda plot_x
        cmp #MAG_SPLIT_X
        bcs _mgp_zoom
        lda #`CHAR_DATA         ; bank $04 ($40000)
        sta PTR+2
        ldz #0
        lda mag_col
        sta [PTR],z
_mgp_zoom:
        ; 3) zoom block (if the source pixel is within the view region)
        jsr mag_src_to_screen
        bcc _mgp_done
        jsr mag_pokeblock       ; direct Z x Z pokes to $40000 (no draw_rect)
_mgp_done:
        rts

;---------------------------------------------------------------------------------------
; mag_pokeblock - poke a mag_z x mag_z block at (mag_bx, mag_by) directly into $40000
;---------------------------------------------------------------------------------------
mag_pokeblock:
        lda #0
        sta mpb_j
_mpb_row:
        lda #0
        sta mpb_i
_mpb_col:
        clc
        lda mag_bx
        adc mpb_i
        sta mag_x
        lda mag_bx+1
        adc #0
        sta mag_x+1
        clc
        lda mag_by
        adc mpb_j
        sta mag_y
        jsr mag_setptr
        lda #`CHAR_DATA         ; bank $04 instead of $05
        sta PTR+2
        ldz #0
        lda mag_col
        sta [PTR],z
        inc mpb_i
        lda mpb_i
        cmp mag_z
        bne _mpb_col
        inc mpb_j
        lda mpb_j
        cmp mag_z
        bne _mpb_row
        rts

;---------------------------------------------------------------------------------------
; magnify_peek - get_pixel hook: read the source image at (plot_x,plot_y) -> A
;---------------------------------------------------------------------------------------
magnify_peek:
        lda plot_x
        sta mag_x
        lda plot_x+1
        sta mag_x+1
        lda plot_y
        sta mag_y
        jmp mag_peek

;---------------------------------------------------------------------------------------
; mag_src_to_screen - if (plot_x,plot_y) is in the zoom region, set rect_x/rect_y to the
; zoom block's screen origin and return carry set; else carry clear.
;---------------------------------------------------------------------------------------
mag_src_to_screen:
        ; x >= mag_vx ?
        lda plot_x+1
        cmp mag_vx+1
        bcc _mss_no
        bne _mss_xok
        lda plot_x
        cmp mag_vx
        bcc _mss_no
_mss_xok:
        ; dx = plot_x - mag_vx (< mag_vieww)
        sec
        lda plot_x
        sbc mag_vx
        sta msp_tmp
        lda plot_x+1
        sbc mag_vx+1
        bne _mss_no
        lda msp_tmp
        cmp mag_vieww
        bcs _mss_no
        ; dy = plot_y - mag_vy (in [0,mag_viewh))
        lda plot_y
        cmp mag_vy
        bcc _mss_no
        sec
        sbc mag_vy
        cmp mag_viewh
        bcs _mss_no
        sta mag_hh              ; dy
        ; screen x = MAG_SPLIT_X + dx*mag_z
        lda #0
        sta msp_tmp+1
        ldx mag_zsh
_mss_xsh:
        asl msp_tmp
        rol msp_tmp+1
        dex
        bne _mss_xsh
        clc
        lda msp_tmp
        adc #<MAG_SPLIT_X
        sta mag_bx
        lda msp_tmp+1
        adc #>MAG_SPLIT_X
        sta mag_bx+1
        ; screen y = CANVAS_Y0 + dy*mag_z
        lda mag_hh
        ldx mag_zsh
_mss_ysh:
        asl
        dex
        bne _mss_ysh
        clc
        adc #CANVAS_Y0
        sta mag_by
        sec
        rts
_mss_no:
        clc
        rts

;---------------------------------------------------------------------------------------
; th_shape_mag - shape tool inside magnify. Anchor on press; while held, show a live
; rubber-band preview in the zoom (rebuild the zoom from the clean source each frame,
; then overlay the shape zoom-only via mag_preview); on release, commit into source+views.
;---------------------------------------------------------------------------------------
th_shape_mag:
        lda tool_drag_active
        bne _tsm_active
        lda mouse_left_click
        beq _tsm_chkr
        lda cur_fg
        sta draw_color
        lda #MOUSE_BUTTON_LEFT
        sta tool_btn
        bra _tsm_begin
_tsm_chkr:
        lda mouse_right_click
        beq _tsm_done
        lda cur_bg
        sta draw_color
        lda #MOUSE_BUTTON_RIGHT
        sta tool_btn
_tsm_begin:
        jsr tool_clamp_cursor
        lda cur_cx
        sta anchor_x
        lda cur_cx+1
        sta anchor_x+1
        lda cur_cy
        sta anchor_y
        lda #1
        sta tool_drag_active
_tsm_done:
        rts
_tsm_active:
        lda mouse_buttons
        and tool_btn
        beq _tsm_commit         ; button released -> commit the final shape
        ; --- HELD: live rubber-band preview, drawn into the zoom only ---
        ; Rebuild the zoom from the (still clean) source to wipe the previous preview,
        ; then overlay the shape with mag_preview=1 so nothing touches the source page.
        lda #1
        sta mag_suppress        ; mag_render must draw normally (no magnify_plot redirect)
        jsr mag_render
        lda #0
        sta mag_suppress
        lda #1
        sta mag_preview         ; shape draw -> zoom block only
        jsr tool_clip_canvas
        jsr tool_clamp_cursor
        jsr tool_draw_shape_at
        jsr tool_clip_off
        lda #0
        sta mag_preview
        rts
_tsm_commit:
        ; Erase the last preview (rebuild zoom from source), then commit the shape
        ; into the source + both views.
        lda #1
        sta mag_suppress
        jsr mag_render
        lda #0
        sta mag_suppress
        jsr tool_clip_canvas
        jsr tool_clamp_cursor
        jsr tool_draw_shape_at
        jsr tool_clip_off
        lda #0
        sta tool_drag_active
        rts

;---------------------------------------------------------------------------------------
; mag_render - draw the whole zoomed view from the snapshot into the canvas
;---------------------------------------------------------------------------------------
mag_render:
        lda #0
        sta mag_vrow
_mr_row:
        clc
        lda mag_vy
        adc mag_vrow
        sta mag_y               ; source row
        lda mag_vrow            ; screen y = CANVAS_Y0 + mag_vrow * mag_z
        ldx mag_zsh
_mr_ysh:
        asl
        dex
        bne _mr_ysh
        clc
        adc #CANVAS_Y0
        sta mag_scry
        lda #0
        sta mag_vcol
_mr_col:
        clc
        lda mag_vx
        adc mag_vcol
        sta mag_x
        lda mag_vx+1
        adc #0
        sta mag_x+1
        jsr mag_peek            ; A = source colour
        sta mag_col
        ; screen x = MAG_SPLIT_X + mag_vcol * mag_z
        lda mag_vcol
        sta msp_tmp
        lda #0
        sta msp_tmp+1
        ldx mag_zsh
_mr_xsh:
        asl msp_tmp
        rol msp_tmp+1
        dex
        bne _mr_xsh
        clc
        lda msp_tmp
        adc #<MAG_SPLIT_X
        sta rect_x
        lda msp_tmp+1
        adc #>MAG_SPLIT_X
        sta rect_x+1
        lda mag_scry
        sta rect_y
        lda mag_z
        sta rect_w
        lda #0
        sta rect_w+1
        lda mag_z
        sta rect_h
        lda mag_col
        sta rect_col
        lda #0
        sta rect_grad
        sec
        jsr draw_rect
        inc mag_vcol
        lda mag_vcol
        cmp mag_vieww
        bne _mr_col
        inc mag_vrow
        lda mag_vrow
        cmp mag_viewh
        bne _mr_row
        rts

;---------------------------------------------------------------------------------------
; mag_peek / mag_poke - read/write the source pixel (mag_x 16-bit, mag_y) in $50000
;---------------------------------------------------------------------------------------
mag_peek:
        jsr mag_setptr
        ldz #0
        lda [PTR],z
        rts
mag_poke:
        jsr mag_setptr
        ldz #0
        lda mag_col
        sta [PTR],z
        rts

; mag_setptr - PTR = SNAPSHOT_BASE + fcm_offset(mag_x, mag_y)
mag_setptr:
        lda mag_x               ; char_col = x / 8
        sta msp_cc
        lda mag_x+1
        sta msp_cc+1
        lsr msp_cc+1
        ror msp_cc
        lsr msp_cc+1
        ror msp_cc
        lsr msp_cc+1
        ror msp_cc
        lda mag_y               ; char_row = y / 8
        lsr
        lsr
        lsr
        sta MULTINA
        lda #0
        sta MULTINA+1
        sta MULTINA+2
        sta MULTINA+3
        lda #40
        sta MULTINB
        lda #0
        sta MULTINB+1
        sta MULTINB+2
        sta MULTINB+3
        clc
        lda MULTOUT             ; cell = char_row*40 + char_col
        adc msp_cc
        sta msp_off
        lda MULTOUT+1
        adc msp_cc+1
        sta msp_off+1
        ldx #6                  ; off = cell * 64
_msp_sh:
        asl msp_off
        rol msp_off+1
        dex
        bne _msp_sh
        lda mag_y               ; + (y&7)*8 + (x&7)
        and #7
        asl
        asl
        asl
        sta msp_tmp
        lda mag_x
        and #7
        clc
        adc msp_tmp
        clc
        adc msp_off
        sta PTR
        lda msp_off+1
        adc #0
        sta PTR+1
        lda #`SNAPSHOT_BASE     ; bank 5
        sta PTR+2
        lda #0
        sta PTR+3
        rts

;---------------------------------------------------------------------------------------
; tool_in_canvas - carry set if the pointer is over the canvas
; (TITLEBAR_H <= y <= CANVAS_Y1, 0 <= x < TOOLBOX_X)
;---------------------------------------------------------------------------------------
tool_in_canvas:
        lda mouse_y
        cmp #TITLEBAR_H
        bcc _tic_no
        cmp #(CANVAS_Y1+1)
        bcs _tic_no
        lda mouse_x+1
        cmp #>TOOLBOX_X
        bcc _tic_yes            ; x_hi < 1 -> x < 256 -> canvas
        bne _tic_no             ; x_hi > 1 -> not canvas
        lda mouse_x
        cmp #<TOOLBOX_X
        bcc _tic_yes            ; x < TOOLBOX_X -> canvas
_tic_no:
        clc
        rts
_tic_yes:
        sec
        rts

;---------------------------------------------------------------------------------------
; tool_shape_begin - record the anchor and snapshot the whole page once.
;---------------------------------------------------------------------------------------
tool_shape_begin:
        lda tool_has_prev
        beq _tsb_clean
        jsr tool_restore_prev
        lda #0
        sta tool_has_prev
_tsb_clean:
        jsr undo_capture
        lda #1
        sta tool_drag_active
        jsr tool_clamp_cursor
        lda cur_cx
        sta anchor_x
        lda cur_cx+1
        sta anchor_x+1
        lda cur_cy
        sta anchor_y
        jmp tool_snapshot_page

tool_rect_idle:
        jmp tool_brushsel_idle

; tool_snapshot_page - snapshot the whole visible page to SNAPSHOT_BASE; clear has_prev
tool_snapshot_page:
        lda #0
        sta tool_has_prev
        lda #<CHAR_DATA
        sta cv_copy_src
        lda #>CHAR_DATA
        sta cv_copy_src+1
        lda #`CHAR_DATA
        sta cv_copy_src+2
        lda #<SNAPSHOT_BASE
        sta cv_copy_dst
        lda #>SNAPSHOT_BASE
        sta cv_copy_dst+1
        lda #`SNAPSHOT_BASE
        sta cv_copy_dst+2
        jmp canvas_copy_page

;---------------------------------------------------------------------------------------
tool_shape_preview:
        jsr tool_clip_canvas
        lda tool_has_prev
        beq _tsp_norestore
        jsr tool_restore_prev
_tsp_norestore:
        jsr tool_clamp_cursor
        jsr tool_calc_cur_cells
        lda #1
        sta tool_preview_outline
        jsr tool_draw_shape_at
        lda #0
        sta tool_preview_outline
        jsr tool_save_cur_cells
        lda #1
        sta tool_has_prev
        jmp tool_clip_off

;---------------------------------------------------------------------------------------
tool_shape_commit:
        jsr tool_clip_canvas
        lda tool_has_prev
        beq _tsc_draw
        jsr tool_restore_prev
_tsc_draw:
        jsr tool_clamp_cursor
        lda #0
        sta tool_preview_outline
        jsr tool_draw_shape_at
        lda #0
        sta tool_drag_active
        sta tool_has_prev
        jmp tool_clip_off

;---------------------------------------------------------------------------------------
; Polygon tool helpers. The active vertex list lives in graphics/polygon.asm's
; poly_vx/poly_vy buffer so commit can hand it straight to draw_polygon_vertices.
;---------------------------------------------------------------------------------------
tool_polygon_begin:
        jsr undo_capture
        jsr tool_clamp_cursor
        ldx #TOOL_POLYGON
        lda shape_fill,x
        sta pg_filled_mode

        lda cur_cx
        sta anchor_x
        sta poly_vx
        lda cur_cx+1
        sta anchor_x+1
        sta poly_vx+1
        lda cur_cy
        sta anchor_y
        sta poly_vy

        lda #1
        sta tool_drag_active
        sta pg_count
        jmp tool_snapshot_page

tool_polygon_add_cur:
        ldx pg_count
        txa
        asl
        tax
        lda cur_cx
        sta poly_vx,x
        lda cur_cx+1
        sta poly_vx+1,x
        ldx pg_count
        lda cur_cy
        sta poly_vy,x
        inc pg_count
        rts

tool_brushpoly_begin:
        lda tool_has_prev
        beq _tbpb_clean
        jsr tool_restore_prev
        lda #0
        sta tool_has_prev
_tbpb_clean:
        jsr tool_clamp_cursor
        lda cur_cx
        sta anchor_x
        sta poly_vx
        lda cur_cx+1
        sta anchor_x+1
        sta poly_vx+1
        lda cur_cy
        sta anchor_y
        sta poly_vy
        lda #1
        sta tool_drag_active
        sta pg_count
        sta draw_color
        jmp tool_snapshot_page

tool_polygon_at_origin:
        jsr tool_calc_dxdy
        lda tool_adx+1
        bne _tpa_no
        lda tool_adx
        cmp #5
        bcs _tpa_no
        lda tool_ady
        cmp #5
        bcs _tpa_no
        sec
        rts
_tpa_no:
        clc
        rts

tool_polygon_cancel:
        lda #0
        sta tool_drag_active
        sta tool_has_prev
        sta pg_count
        sta pg_filled_mode
        jmp tool_clip_off

tool_polygon_commit:
        lda pg_count
        cmp #3
        bcc tool_polygon_cancel

        lda pg_count
        sta poly_sides
        lda draw_color
        sta poly_col
        lda #0
        sta poly_grad

        lda pg_filled_mode
        bne _tpc_filled

        jsr tool_brush_outline_on
        clc
        jsr draw_polygon_vertices
        jsr tool_brush_outline_off
        bra _tpc_done

_tpc_filled:
        jsr tool_fill_type_on
        sec
        jsr draw_polygon_vertices
        jsr tool_fill_type_off

_tpc_done:
        lda #0
        sta tool_drag_active
        sta tool_has_prev
        sta pg_count
        sta pg_filled_mode
        jmp tool_clip_off

tool_polygon_draw_preview:
        lda draw_color
        sta line_col

        lda pg_count
        cmp #2
        bcc _tpdp_rubber

        lda #0
        sta pg_i
_tpdp_loop:
        lda pg_i
        clc
        adc #1
        cmp pg_count
        bcs _tpdp_rubber
        sta pg_j

        ldx pg_i
        txa
        asl
        tax
        lda poly_vx,x
        sta line_x0
        lda poly_vx+1,x
        sta line_x0+1
        ldx pg_i
        lda poly_vy,x
        sta line_y0

        ldx pg_j
        txa
        asl
        tax
        lda poly_vx,x
        sta line_x1
        lda poly_vx+1,x
        sta line_x1+1
        ldx pg_j
        lda poly_vy,x
        sta line_y1
        jsr tool_spaced_line

        inc pg_i
        bra _tpdp_loop

_tpdp_rubber:
        lda pg_count
        sec
        sbc #1
        sta pg_i

        ldx pg_i
        txa
        asl
        tax
        lda poly_vx,x
        sta line_x0
        lda poly_vx+1,x
        sta line_x0+1
        ldx pg_i
        lda poly_vy,x
        sta line_y0

        lda cur_cx
        sta line_x1
        lda cur_cx+1
        sta line_x1+1
        lda cur_cy
        sta line_y1
        jmp tool_spaced_line

tool_brushpoly_draw_preview:
        lda #1
        sta line_col

        lda pg_count
        cmp #2
        bcc _tbpdp_rubber

        lda #0
        sta pg_i
_tbpdp_loop:
        lda pg_i
        clc
        adc #1
        cmp pg_count
        bcs _tbpdp_rubber
        sta pg_j

        ldx pg_i
        txa
        asl
        tax
        lda poly_vx,x
        sta line_x0
        lda poly_vx+1,x
        sta line_x0+1
        ldx pg_i
        lda poly_vy,x
        sta line_y0

        ldx pg_j
        txa
        asl
        tax
        lda poly_vx,x
        sta line_x1
        lda poly_vx+1,x
        sta line_x1+1
        ldx pg_j
        lda poly_vy,x
        sta line_y1
        jsr draw_line

        inc pg_i
        bra _tbpdp_loop

_tbpdp_rubber:
        lda pg_count
        sec
        sbc #1
        sta pg_i

        ldx pg_i
        txa
        asl
        tax
        lda poly_vx,x
        sta line_x0
        lda poly_vx+1,x
        sta line_x0+1
        ldx pg_i
        lda poly_vy,x
        sta line_y0

        lda cur_cx
        sta line_x1
        lda cur_cx+1
        sta line_x1+1
        lda cur_cy
        sta line_y1
        jmp draw_line

tool_polygon_calc_cells:
        lda poly_vx
        sta bx0
        sta bx1
        lda poly_vx+1
        sta bx0+1
        sta bx1+1
        lda poly_vy
        sta by0
        sta by1

        lda #1
        sta pg_i
_tpcc_loop:
        lda pg_i
        cmp pg_count
        bcs _tpcc_cursor

        ldx pg_i
        txa
        asl
        tax
        lda poly_vx,x
        sta cbb_v
        lda poly_vx+1,x
        sta cbb_v+1
        jsr cbb_fold
        ldx pg_i
        lda poly_vy,x
        jsr cbb_foldy

        inc pg_i
        bra _tpcc_loop

_tpcc_cursor:
        lda cur_cx
        sta cbb_v
        lda cur_cx+1
        sta cbb_v+1
        jsr cbb_fold
        lda cur_cy
        jsr cbb_foldy
        jsr tool_bbox_margin
        jmp tool_bbox_to_cells

;---------------------------------------------------------------------------------------
; Brush Selector: rectangular pickup. Left drag copies the image into a custom brush;
; right drag lifts it by clearing the source rectangle to the current background colour.
;---------------------------------------------------------------------------------------
tool_brushsel_begin:
        lda tool_has_prev       ; remove the full-screen crosshair before anchoring
        beq _tbb_clean
        jsr tool_restore_prev
        lda #0
        sta tool_has_prev
_tbb_clean:
        lda #1
        sta tool_drag_active
        jsr tool_clamp_cursor
        lda cur_cx
        sta anchor_x
        lda cur_cx+1
        sta anchor_x+1
        lda cur_cy
        sta anchor_y
        jmp tool_snapshot_page

tool_brushsel_idle:
        jsr tool_in_canvas
        bcs _tbsi_in
        lda tool_has_prev
        beq _tbsi_done
        jsr tool_restore_prev
        lda #0
        sta tool_has_prev
_tbsi_done:
        rts

_tbsi_in:
        jsr tool_clip_canvas
        lda tool_has_prev
        bne _tbsi_restore
        jsr tool_snapshot_page
        bra _tbsi_draw
_tbsi_restore:
        jsr tool_restore_prev
_tbsi_draw:
        jsr tool_clamp_cursor
        jsr tool_brushsel_crosshair_cells
        jsr tool_brushsel_draw_crosshair
        jsr tool_save_cur_cells
        lda #1
        sta tool_has_prev
        jmp tool_clip_off

tool_brushsel_preview:
        jsr tool_clip_canvas
        lda tool_has_prev
        beq _tbp_draw
        jsr tool_restore_prev
_tbp_draw:
        jsr tool_clamp_cursor
        jsr tool_calc_cur_cells
        jsr tool_brushsel_draw_outline
        jsr tool_save_cur_cells
        lda #1
        sta tool_has_prev
        jmp tool_clip_off

tool_brushsel_commit:
        jsr tool_clip_canvas
        lda tool_has_prev
        beq _tbc_capture
        jsr tool_restore_prev
_tbc_capture:
        jsr tool_clamp_cursor
        jsr tool_brushsel_capture

        lda #0
        sta bsr_float_cut
        lda #1
        sta bsr_float_active

        lda tool_btn
        cmp #MOUSE_BUTTON_RIGHT
        bne _tbc_finish
        jsr undo_capture
        jsr tool_brushsel_lift_rect
        jsr tool_snapshot_page
        lda #1
        sta bsr_float_cut
        lda #1
        sta bsr_float_active

_tbc_finish:
        lda #0
        sta tool_drag_active
        sta tool_has_prev
        jsr tool_clip_off
        lda #TOOL_DFREEHAND
        sta cur_tool
        jsr ui_tools_all
        jmp ui_brush_bank

tool_brushsel_draw_outline:
        jsr tool_brushsel_bounds
        lda bsr_x0
        sta rect_x
        lda bsr_x0+1
        sta rect_x+1
        lda bsr_y0
        sta rect_y
        lda bsr_w
        sta rect_w
        lda bsr_w+1
        sta rect_w+1
        lda bsr_h
        sta rect_h
        lda #1
        sta rect_col
        lda #0
        sta rect_grad
        clc
        jmp draw_rect

tool_brushsel_crosshair_cells:
        lda #0
        sta bx0
        sta bx0+1
        lda #<CANVAS_X1
        sta bx1
        lda #>CANVAS_X1
        sta bx1+1
        lda #CANVAS_Y0
        sta by0
        lda #CANVAS_Y1
        sta by1
        jmp tool_bbox_to_cells

tool_brushsel_draw_crosshair:
        lda #1
        sta line_col

        lda #0
        sta line_x0
        sta line_x0+1
        lda cur_cy
        sta line_y0
        lda #<CANVAS_X1
        sta line_x1
        lda #>CANVAS_X1
        sta line_x1+1
        lda cur_cy
        sta line_y1
        jsr draw_line

        lda cur_cx
        sta line_x0
        sta line_x1
        lda cur_cx+1
        sta line_x0+1
        sta line_x1+1
        lda #CANVAS_Y0
        sta line_y0
        lda #CANVAS_Y1
        sta line_y1
        jmp draw_line

tool_brushsel_capture:
        jsr tool_brushsel_bounds
        jsr tool_brushsel_prepare_custom
        jsr tool_brushsel_copy_pixels
        jmp tool_brushsel_mark_valid

tool_brushsel_prepare_custom:
        lda bsr_w
        sta custom_brush_w
        lda bsr_w+1
        sta custom_brush_w+1
        lda bsr_h
        sta custom_brush_h
        lda cur_bg
        sta custom_brush_trans

        lda custom_brush_w
        sta custom_brush_hx
        lda custom_brush_w+1
        sta custom_brush_hx+1
        lsr custom_brush_hx+1
        ror custom_brush_hx
        lda custom_brush_h
        lsr
        sta custom_brush_hy
        rts

tool_brushsel_copy_pixels:
        jsr cb_set_ptr
        lda bsr_h
        sta bsr_rows
        lda bsr_y0
        sta bsr_py
_tbcap_row:
        lda bsr_x0
        sta bsr_px
        lda bsr_x0+1
        sta bsr_px+1
        lda bsr_w
        sta cb_cols
        lda bsr_w+1
        sta cb_cols+1
_tbcap_col:
        lda bsr_px
        sta plot_x
        lda bsr_px+1
        sta plot_x+1
        lda bsr_py
        sta plot_y
        jsr canvas_get_pixel
        ldz #0
        sta [CB_PTR],z
        jsr cb_ptr_inc
        inc bsr_px
        bne +
        inc bsr_px+1
+       jsr cb_dec_cols
        bne _tbcap_col
        inc bsr_py
        dec bsr_rows
        bne _tbcap_row
        rts

tool_brushsel_mark_valid:
        lda #1
        sta custom_brush_valid
        lda #BRUSH_CUSTOM
        sta brush_shape
        rts

tool_brushsel_lift_rect:
        lda bsr_x0
        sta rect_x
        lda bsr_x0+1
        sta rect_x+1
        lda bsr_y0
        sta rect_y
        lda bsr_w
        sta rect_w
        lda bsr_w+1
        sta rect_w+1
        lda bsr_h
        sta rect_h
        lda cur_bg
        sta rect_col
        lda #0
        sta rect_grad
        sec
        jmp draw_rect

tool_brushpoly_commit:
        lda pg_count
        cmp #3
        bcs _tbpc_go
        jmp tool_polygon_cancel
_tbpc_go:
        jsr tool_brushpoly_capture

        lda #0
        sta bsr_float_cut
        lda #1
        sta bsr_float_active

        lda tool_btn
        cmp #MOUSE_BUTTON_RIGHT
        bne _tbpc_finish
        jsr undo_capture
        jsr tool_brushpoly_lift
        jsr tool_snapshot_page
        lda #1
        sta bsr_float_cut
        lda #1
        sta bsr_float_active

_tbpc_finish:
        lda #0
        sta tool_drag_active
        sta tool_has_prev
        sta pg_count
        sta brushsel_poly_mode
        jsr tool_clip_off
        lda #TOOL_DFREEHAND
        sta cur_tool
        jsr ui_tools_all
        jmp ui_brush_bank

tool_brushpoly_capture:
        jsr tool_brushpoly_bounds
        jsr tool_brushsel_prepare_custom
        jsr tool_brushsel_copy_pixels
        jsr tool_brushpoly_apply_mask
        jsr tool_brushpoly_restore_snapshot
        jmp tool_brushsel_mark_valid

tool_brushpoly_bounds:
        lda poly_vx
        sta bx0
        sta bx1
        lda poly_vx+1
        sta bx0+1
        sta bx1+1
        lda poly_vy
        sta by0
        sta by1

        lda #1
        sta pg_i
_tbpb_loop:
        lda pg_i
        cmp pg_count
        bcs _tbpb_store
        ldx pg_i
        txa
        asl
        tax
        lda poly_vx,x
        sta cbb_v
        lda poly_vx+1,x
        sta cbb_v+1
        jsr cbb_fold
        ldx pg_i
        lda poly_vy,x
        jsr cbb_foldy
        inc pg_i
        bra _tbpb_loop
_tbpb_store:
        lda bx0
        sta bsr_x0
        lda bx0+1
        sta bsr_x0+1
        lda bx1
        sta bsr_x1
        lda bx1+1
        sta bsr_x1+1
        lda by0
        sta bsr_y0
        lda by1
        sta bsr_y1
        sec
        lda bsr_x1
        sbc bsr_x0
        sta bsr_w
        lda bsr_x1+1
        sbc bsr_x0+1
        sta bsr_w+1
        inc bsr_w
        bne +
        inc bsr_w+1
+       sec
        lda bsr_y1
        sbc bsr_y0
        clc
        adc #1
        sta bsr_h
        rts

tool_brushpoly_apply_mask:
        lda bsr_x0
        sta rect_x
        lda bsr_x0+1
        sta rect_x+1
        lda bsr_y0
        sta rect_y
        lda bsr_w
        sta rect_w
        lda bsr_w+1
        sta rect_w+1
        lda bsr_h
        sta rect_h
        lda #0
        sta rect_col
        sta rect_grad
        sec
        jsr draw_rect

        lda pg_count
        sta poly_sides
        lda #1
        sta poly_col
        lda #0
        sta poly_grad
        sec
        jsr draw_polygon_vertices

        jsr cb_set_ptr
        lda bsr_h
        sta bsr_rows
        lda bsr_y0
        sta bsr_py
_tbpam_row:
        lda bsr_x0
        sta bsr_px
        lda bsr_x0+1
        sta bsr_px+1
        lda bsr_w
        sta cb_cols
        lda bsr_w+1
        sta cb_cols+1
_tbpam_col:
        lda bsr_px
        sta plot_x
        lda bsr_px+1
        sta plot_x+1
        lda bsr_py
        sta plot_y
        jsr canvas_get_pixel
        cmp #1
        beq _tbpam_keep
        lda custom_brush_trans
        ldz #0
        sta [CB_PTR],z
_tbpam_keep:
        jsr cb_ptr_inc
        inc bsr_px
        bne +
        inc bsr_px+1
+       jsr cb_dec_cols
        bne _tbpam_col
        inc bsr_py
        dec bsr_rows
        bne _tbpam_row
        rts

tool_brushpoly_restore_snapshot:
        lda #<SNAPSHOT_BASE
        sta cv_copy_src
        lda #>SNAPSHOT_BASE
        sta cv_copy_src+1
        lda #`SNAPSHOT_BASE
        sta cv_copy_src+2
        lda #0
        sta cv_copy_src_mb
        lda #<CHAR_DATA
        sta cv_copy_dst
        lda #>CHAR_DATA
        sta cv_copy_dst+1
        lda #`CHAR_DATA
        sta cv_copy_dst+2
        lda #0
        sta cv_copy_dst_mb
        jmp canvas_copy_page

tool_brushpoly_lift:
        lda pg_count
        sta poly_sides
        lda cur_bg
        sta poly_col
        lda #0
        sta poly_grad
        sec
        jmp draw_polygon_vertices

tool_brush_float_handle:
        jsr tool_in_canvas
        bcs _tbf_in_canvas
        lda tool_has_prev
        beq _tbf_done
        jsr tool_restore_prev
        lda #0
        sta tool_has_prev
_tbf_done:
        rts

_tbf_in_canvas:
        jsr tool_clip_canvas
        lda mouse_left_click
        ora mouse_right_click
        bne _tbf_drop

        lda tool_has_prev
        beq _tbf_preview_clean
        jsr tool_restore_prev
_tbf_preview_clean:
        jsr tool_clamp_cursor
        jsr tool_brush_float_cells
        jsr tool_brush_float_draw
        jsr tool_save_cur_cells
        lda #1
        sta tool_has_prev
        jmp tool_clip_off

_tbf_drop:
        lda tool_has_prev
        beq _tbf_drop_clean
        jsr tool_restore_prev
_tbf_drop_clean:
        jsr tool_clamp_cursor
        lda bsr_float_cut
        bne _tbf_drop_draw
        jsr undo_capture
_tbf_drop_draw:
        jsr tool_brush_float_draw
        lda #0
        sta tool_has_prev
        sta bsr_float_active
        sta bsr_float_cut
        jmp tool_clip_off

tool_brush_float_draw:
        lda cur_cx
        sta dab_x
        lda cur_cx+1
        sta dab_x+1
        lda cur_cy
        sta dab_y
        jmp custom_brush_dab

tool_brush_float_cells:
        ; x0 = max(0, cur_cx - custom_brush_hx)
        sec
        lda cur_cx
        sbc custom_brush_hx
        sta bx0
        lda cur_cx+1
        sbc custom_brush_hx+1
        sta bx0+1
        bpl _tbfc_x0_ok
        lda #0
        sta bx0
        sta bx0+1
_tbfc_x0_ok:
        ; x1 = min(CANVAS_X1, x0 + custom_brush_w - 1)
        clc
        lda bx0
        adc custom_brush_w
        sta bx1
        lda bx0+1
        adc custom_brush_w+1
        sta bx1+1
        sec
        lda bx1
        sbc #1
        sta bx1
        lda bx1+1
        sbc #0
        sta bx1+1
        lda bx1+1
        cmp #>CANVAS_X1
        bcc _tbfc_y0
        bne _tbfc_x1_clamp
        lda bx1
        cmp #<CANVAS_X1
        bcc _tbfc_y0
        beq _tbfc_y0
_tbfc_x1_clamp:
        lda #<CANVAS_X1
        sta bx1
        lda #>CANVAS_X1
        sta bx1+1

_tbfc_y0:
        ; y0 = max(CANVAS_Y0, cur_cy - custom_brush_hy)
        sec
        lda cur_cy
        sbc custom_brush_hy
        bcs _tbfc_y0_cmp
        lda #CANVAS_Y0
        bra _tbfc_y0_store
_tbfc_y0_cmp:
        cmp #CANVAS_Y0
        bcs _tbfc_y0_store
        lda #CANVAS_Y0
_tbfc_y0_store:
        sta by0

        ; y1 = min(CANVAS_Y1, y0 + custom_brush_h - 1)
        clc
        adc custom_brush_h
        bcs _tbfc_y1_clamp
        sec
        sbc #1
        bcs _tbfc_y1_cmp
        lda by0
        bra _tbfc_y1_store
_tbfc_y1_cmp:
        cmp #CANVAS_Y1
        bcc _tbfc_y1_store
        beq _tbfc_y1_store
_tbfc_y1_clamp:
        lda #CANVAS_Y1
_tbfc_y1_store:
        sta by1
        jmp tool_bbox_to_cells

tool_brushsel_bounds:
        lda anchor_x+1
        cmp cur_cx+1
        bcc _tbb_ancxlo
        bne _tbb_curxlo
        lda anchor_x
        cmp cur_cx
        bcc _tbb_ancxlo
_tbb_curxlo:
        lda cur_cx
        sta bsr_x0
        lda cur_cx+1
        sta bsr_x0+1
        lda anchor_x
        sta bsr_x1
        lda anchor_x+1
        sta bsr_x1+1
        bra _tbb_y
_tbb_ancxlo:
        lda anchor_x
        sta bsr_x0
        lda anchor_x+1
        sta bsr_x0+1
        lda cur_cx
        sta bsr_x1
        lda cur_cx+1
        sta bsr_x1+1
_tbb_y:
        lda anchor_y
        cmp cur_cy
        bcc _tbb_ancylo
        lda cur_cy
        sta bsr_y0
        lda anchor_y
        sta bsr_y1
        bra _tbb_dims
_tbb_ancylo:
        lda anchor_y
        sta bsr_y0
        lda cur_cy
        sta bsr_y1
_tbb_dims:
        sec
        lda bsr_x1
        sbc bsr_x0
        sta bsr_w
        lda bsr_x1+1
        sbc bsr_x0+1
        sta bsr_w+1
        inc bsr_w
        bne +
        inc bsr_w+1
+      sec
        lda bsr_y1
        sbc bsr_y0
        clc
        adc #1
        sta bsr_h
        rts

;---------------------------------------------------------------------------------------
; tool_clamp_cursor - clamp the mouse to the canvas -> cur_cx (16-bit), cur_cy
;---------------------------------------------------------------------------------------
tool_clamp_cursor:
        lda mouse_x+1
        cmp #>CANVAS_X1
        bcc _tcc_xok            ; x_hi < hi -> ok
        bne _tcc_xclamp         ; x_hi > hi -> clamp
        lda mouse_x
        cmp #<CANVAS_X1
        bcc _tcc_xok
        beq _tcc_xok
_tcc_xclamp:
        lda #<CANVAS_X1
        sta cur_cx
        lda #>CANVAS_X1
        sta cur_cx+1
        bra _tcc_y
_tcc_xok:
        lda mouse_x
        sta cur_cx
        lda mouse_x+1
        sta cur_cx+1
_tcc_y:
        lda mouse_y
        cmp #CANVAS_Y0
        bcs _tcc_ymax
        lda #CANVAS_Y0
        bra _tcc_yok
_tcc_ymax:
        cmp #(CANVAS_Y1+1)
        bcc _tcc_yok
        lda #CANVAS_Y1
_tcc_yok:
        sta cur_cy
        jsr tool_grid_applies
        bcc _tcc_done
        jsr tool_grid_snap_cur
_tcc_done:
        rts

;---------------------------------------------------------------------------------------
; tool_grid_applies - carry set when the active tool should snap to the grid.
; DPaint IV manual p.186-ish lists: Dotted Freehand, Straight Line, Rectangle,
; Circle, Ellipse, Brush Selector, and Text.
;---------------------------------------------------------------------------------------
tool_grid_applies:
        lda grid_on
        beq _tga_no
        lda cur_tool
        cmp #TOOL_DFREEHAND
        beq _tga_yes
        cmp #TOOL_LINE
        beq _tga_yes
        cmp #TOOL_RECT
        beq _tga_yes
        cmp #TOOL_CIRCLE
        beq _tga_yes
        cmp #TOOL_ELLIPSE
        beq _tga_yes
        cmp #TOOL_BRUSHSEL
        beq _tga_yes
        cmp #TOOL_TEXT
        beq _tga_yes
_tga_no:
        clc
        rts
_tga_yes:
        sec
        rts

;---------------------------------------------------------------------------------------
; grid_cycle_spacing - quick stand-in for the eventual Grid requester.
; Cycles both X and Y spacing through 4, 8, 16, 32 pixels.
;---------------------------------------------------------------------------------------
grid_cycle_spacing:
        lda grid_spacing_idx
        clc
        adc #1
        cmp #4
        bcc +
        lda #0
+       sta grid_spacing_idx
        ; fall through

grid_load_spacing:
        ldx grid_spacing_idx
        lda grid_spacing_table,x
        sta grid_x_spacing
        sta grid_y_spacing
        lda grid_half_table,x
        sta grid_x_half
        sta grid_y_half
        lda grid_mask_table,x
        sta grid_x_mask
        sta grid_y_mask
        lda grid_x_max_lo,x
        sta grid_x_max
        lda grid_x_max_hi,x
        sta grid_x_max+1
        lda grid_y_max_table,x
        sta grid_y_max
        rts

;---------------------------------------------------------------------------------------
; tool_grid_snap_cur - snap cur_cx/cur_cy to the nearest current grid point.
; Grid origin is canvas/page origin for now; the future requester can add origin state.
;---------------------------------------------------------------------------------------
tool_grid_snap_cur:
        ; X = round(x / spacing) * spacing, clamped to last grid point.
        clc
        lda cur_cx
        adc grid_x_half
        sta cur_cx
        lda cur_cx+1
        adc #0
        sta cur_cx+1
        lda cur_cx
        and grid_x_mask
        sta cur_cx
        lda cur_cx+1
        cmp grid_x_max+1
        bcc _tgs_y
        bne _tgs_xmax
        lda cur_cx
        cmp grid_x_max
        bcc _tgs_y
        beq _tgs_y
_tgs_xmax:
        lda grid_x_max
        sta cur_cx
        lda grid_x_max+1
        sta cur_cx+1

_tgs_y:
        ; Y = round((y - CANVAS_Y0) / spacing) * spacing + CANVAS_Y0.
        sec
        lda cur_cy
        sbc #CANVAS_Y0
        clc
        adc grid_y_half
        and grid_y_mask
        clc
        adc #CANVAS_Y0
        sta cur_cy
        cmp grid_y_max
        bcc _tgs_done
        beq _tgs_done
        lda grid_y_max
        sta cur_cy
_tgs_done:
        rts

grid_spacing_table: .byte 4, 8, 16, 32
grid_half_table:    .byte 2, 4, 8, 16
grid_mask_table:    .byte $FC, $F8, $F0, $E0
grid_x_max_lo:      .byte <292, <288, <288, <288
grid_x_max_hi:      .byte >292, >288, >288, >288
grid_y_max_table:   .byte 198, 194, 186, 170

;---------------------------------------------------------------------------------------
; tool_calc_cur_cells - current shape's dirty rect in char cells (bbox / 8)
;---------------------------------------------------------------------------------------
tool_calc_cur_cells:
        jsr tool_pixel_bbox
        ; fall through to tool_bbox_to_cells

; tool_bbox_to_cells - convert clamped pixel bbox (bx0/bx1/by0/by1) -> cur_cc*/cr*
tool_bbox_to_cells:
        jsr tool_bbox_apply_symmetry
        ; cc0 = bx0 >> 3
        lda bx0+1
        sta pb_tmp
        lda bx0
        lsr pb_tmp
        ror
        lsr pb_tmp
        ror
        lsr pb_tmp
        ror
        sta cur_cc0
        ; cc1 = bx1 >> 3
        lda bx1+1
        sta pb_tmp
        lda bx1
        lsr pb_tmp
        ror
        lsr pb_tmp
        ror
        lsr pb_tmp
        ror
        sta cur_cc1
        ; cr0 = by0 >> 3, cr1 = by1 >> 3
        lda by0
        lsr
        lsr
        lsr
        sta cur_cr0
        lda by1
        lsr
        lsr
        lsr
        sta cur_cr1
        rts

tool_bbox_apply_symmetry:
        lda sym_on
        bne _tbas_go
        rts
_tbas_go:
        lda bx0
        sta pb_sym_x
        lda bx0+1
        sta pb_sym_x+1

        ; mirrored low edge = CANVAS_X1 - current high edge
        sec
        lda #<CANVAS_X1
        sbc bx1
        sta cbb_v
        lda #>CANVAS_X1
        sbc bx1+1
        sta cbb_v+1
        lda cbb_v+1
        cmp bx0+1
        bcc _tbas_setlo
        bne _tbas_high
        lda cbb_v
        cmp bx0
        bcs _tbas_high
_tbas_setlo:
        lda cbb_v
        sta bx0
        lda cbb_v+1
        sta bx0+1

_tbas_high:
        ; mirrored high edge = CANVAS_X1 - original low edge
        sec
        lda #<CANVAS_X1
        sbc pb_sym_x
        sta cbb_v
        lda #>CANVAS_X1
        sbc pb_sym_x+1
        sta cbb_v+1
        lda bx1+1
        cmp cbb_v+1
        bcc _tbas_sethi
        bne _tbas_done
        lda bx1
        cmp cbb_v
        bcs _tbas_done
_tbas_sethi:
        lda cbb_v
        sta bx1
        lda cbb_v+1
        sta bx1+1
_tbas_done:
        rts

tool_save_cur_cells:
        lda cur_cc0
        sta prev_cc0
        lda cur_cr0
        sta prev_cr0
        lda cur_cc1
        sta prev_cc1
        lda cur_cr1
        sta prev_cr1
        rts

;---------------------------------------------------------------------------------------
; tool_pixel_bbox - clamped pixel bounding box of the current shape.
; bx0/bx1 are 16-bit; by0/by1 are 8-bit. +1px margin, clipped to canvas.
;---------------------------------------------------------------------------------------
tool_pixel_bbox:
        lda cur_tool
        cmp #TOOL_CIRCLE
        beq _pb_circ
        cmp #TOOL_POLYGON
        beq _pb_circ            ; polygon bbox = centre +/- max(|dx|,|dy|), like circle
        cmp #TOOL_ELLIPSE
        beq _pb_elip

        ; line/rect: x min/max (16-bit) of anchor_x & cur_cx
        lda anchor_x+1
        cmp cur_cx+1
        bcc _pb_anc_lo
        bne _pb_anc_hi
        lda anchor_x
        cmp cur_cx
        bcc _pb_anc_lo
_pb_anc_hi:
        lda cur_cx
        sta bx0
        lda cur_cx+1
        sta bx0+1
        lda anchor_x
        sta bx1
        lda anchor_x+1
        sta bx1+1
        bra _pb_yaxis
_pb_anc_lo:
        lda anchor_x
        sta bx0
        lda anchor_x+1
        sta bx0+1
        lda cur_cx
        sta bx1
        lda cur_cx+1
        sta bx1+1
_pb_yaxis:
        lda anchor_y
        cmp cur_cy
        bcc _pb_yanchorlo
        lda cur_cy
        sta by0
        lda anchor_y
        sta by1
        bra tool_bbox_margin
_pb_yanchorlo:
        lda anchor_y
        sta by0
        lda cur_cy
        sta by1
        bra tool_bbox_margin

_pb_circ:
        jsr tool_calc_dxdy
        ; r = max(|dx|,|dy|) clamped to 255
        lda tool_adx+1
        bne _pb_c_r255
        lda tool_adx
        cmp tool_ady
        bcs _pb_c_rset
        lda tool_ady
        bra _pb_c_rset
_pb_c_r255:
        lda #255
_pb_c_rset:
        sta pb_rx
        sta pb_ry
        bra _pb_centerbox
_pb_elip:
        lda ell_state
        cmp #3
        bne _pb_elip_size
        lda ell_rx
        sta pb_tmp
        lda screen_mode
        cmp #80
        bne _pb_elip_cmpmax
        asl pb_tmp
        bcc _pb_elip_cmpmax
        lda #255
        sta pb_tmp
_pb_elip_cmpmax:
        lda pb_tmp
        cmp ell_ry
        bcs _pb_elip_max
        lda ell_ry
_pb_elip_max:
        sta pb_rx
        sta pb_ry
        bra _pb_centerbox
_pb_elip_size:
        jsr tool_calc_dxdy
        lda tool_adx+1
        beq _pb_e_rx
        lda #255
        bra _pb_e_rxset
_pb_e_rx:
        lda tool_adx
_pb_e_rxset:
        sta pb_rx
        lda tool_ady
        sta pb_ry
_pb_centerbox:
        ; bx0 = anchor_x - pb_rx (16-bit, clamp >=0)
        sec
        lda anchor_x
        sbc pb_rx
        sta bx0
        lda anchor_x+1
        sbc #0
        sta bx0+1
        bpl _pb_bx0ok
        lda #0
        sta bx0
        sta bx0+1
_pb_bx0ok:
        ; bx1 = anchor_x + pb_rx (16-bit)
        clc
        lda anchor_x
        adc pb_rx
        sta bx1
        lda anchor_x+1
        adc #0
        sta bx1+1
        ; by0 = anchor_y - pb_ry (clamp >=0)
        sec
        lda anchor_y
        sbc pb_ry
        bcs _pb_by0ok
        lda #0
_pb_by0ok:
        sta by0
        ; by1 = anchor_y + pb_ry (clamp <=255)
        clc
        lda anchor_y
        adc pb_ry
        bcc _pb_by1ok
        lda #255
_pb_by1ok:
        sta by1

tool_bbox_margin:
        jsr tool_bbox_margin_load

        ; bx0 = max(0, bx0-pb_margin) (16-bit)
        sec
        lda bx0
        sbc pb_margin
        sta bx0
        lda bx0+1
        sbc #0
        sta bx0+1
        bpl _pb_m_by0
        lda #0
        sta bx0
        sta bx0+1
_pb_m_by0:
        ; by0 = max(CANVAS_Y0, by0-pb_margin)
        sec
        lda by0
        sbc pb_margin
        bcs +
        lda #0
+       sta by0
        cmp #CANVAS_Y0
        bcs _pb_m_bx1
        lda #CANVAS_Y0
        sta by0
_pb_m_bx1:
        ; bx1 = min(CANVAS_X1, bx1+pb_margin) (16-bit)
        clc
        lda bx1
        adc pb_margin
        sta bx1
        lda bx1+1
        adc #0
        sta bx1+1
        cmp #>CANVAS_X1
        bcc _pb_m_by1
        bne _pb_clampx1
        lda bx1
        cmp #<CANVAS_X1
        bcc _pb_m_by1
        beq _pb_m_by1
_pb_clampx1:
        lda #<CANVAS_X1
        sta bx1
        lda #>CANVAS_X1
        sta bx1+1
_pb_m_by1:
        ; by1 = min(CANVAS_Y1, by1+pb_margin)
        clc
        lda by1
        adc pb_margin
        bcc +
        lda #255
+       sta by1
        cmp #CANVAS_Y1+1
        bcc _pb_done
        lda #CANVAS_Y1
        sta by1
_pb_done:
        rts

tool_bbox_margin_load:
        lda brush_shape
        cmp #BRUSH_CUSTOM
        bne _tbml_builtin
        lda custom_brush_valid
        beq _tbml_builtin
        lda custom_brush_w+1
        bne _tbml_255
        lda custom_brush_w
        sta pb_margin
        lda custom_brush_h
        cmp pb_margin
        bcc _tbml_done
        sta pb_margin
        bra _tbml_done
_tbml_builtin:
        clc
        lda brush_size
        adc #2                  ; pad radius/offset plus a little erase slack
        sta pb_margin
_tbml_done:
        rts
_tbml_255:
        lda #255
        sta pb_margin
        rts

;---------------------------------------------------------------------------------------
; tool_restore_prev - DMA the previous dirty rect (whole char cells) snapshot->visible.
;   offset(cell-row) = (prev_cr0*40 + prev_cc0)*64, +2560 per row
;   count            = (prev_cc1 - prev_cc0 + 1)*64
;---------------------------------------------------------------------------------------
tool_restore_prev:
        lda prev_cc1
        sec
        sbc prev_cc0
        clc
        adc #1
        sta rr_tmp
        lda #0
        sta rr_tmp+1
        ldx #6
_trp_w: asl rr_tmp
        rol rr_tmp+1
        dex
        bne _trp_w
        lda rr_tmp
        sta _tdr_count
        lda rr_tmp+1
        sta _tdr_count+1

        lda prev_cr0
        sta MULTINA
        lda #0
        sta MULTINA+1
        sta MULTINA+2
        sta MULTINA+3
        lda #40
        sta MULTINB
        lda #0
        sta MULTINB+1
        sta MULTINB+2
        sta MULTINB+3
        clc
        lda MULTOUT
        adc prev_cc0
        sta rr_off
        lda MULTOUT+1
        adc #0
        sta rr_off+1
        ldx #6
_trp_o: asl rr_off
        rol rr_off+1
        dex
        bne _trp_o

        lda prev_cr1
        sec
        sbc prev_cr0
        clc
        adc #1
        sta rr_rows
_trp_loop:
        jsr _tool_dma_row
        clc
        lda rr_off
        adc #<2560
        sta rr_off
        lda rr_off+1
        adc #>2560
        sta rr_off+1
        dec rr_rows
        bne _trp_loop
        rts

_tool_dma_row:
        lda rr_off
        sta _tdr_src
        sta _tdr_dst
        lda rr_off+1
        sta _tdr_src+1
        sta _tdr_dst+1
        lda #$00
        sta $D707
        .byte $80, $00
        .byte $81, $00
        .byte $00
        .byte $00               ; copy
_tdr_count:
        .word 0
_tdr_src:
        .word 0
        .byte $05               ; src bank = snapshot
_tdr_dst:
        .word 0
        .byte $04               ; dst bank = visible
        .byte $00
        .word $0000
        rts

;---------------------------------------------------------------------------------------
; tool_draw_shape_at - draw the active shape anchor->(cur_cx,cur_cy), solid.
;---------------------------------------------------------------------------------------
tool_draw_shape_at:
        lda cur_tool
        cmp #TOOL_LINE
        beq _tds_line
        cmp #TOOL_RECT
        beq _tds_rect
        cmp #TOOL_CIRCLE
        beq _tds_circle
        cmp #TOOL_ELLIPSE
        beq _tds_ellipse
        cmp #TOOL_POLYGON
        beq _tds_polygon
        rts

_tds_line:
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

_tds_rect:
        ; X: rect_x = min, rect_w = |dx|+1 (16-bit)
        lda anchor_x+1
        cmp cur_cx+1
        bcc _tdr_xa
        bne _tdr_xb
        lda anchor_x
        cmp cur_cx
        bcc _tdr_xa
_tdr_xb:
        lda cur_cx
        sta rect_x
        lda cur_cx+1
        sta rect_x+1
        sec
        lda anchor_x
        sbc cur_cx
        sta rect_w
        lda anchor_x+1
        sbc cur_cx+1
        sta rect_w+1
        bra _tdr_xw
_tdr_xa:
        lda anchor_x
        sta rect_x
        lda anchor_x+1
        sta rect_x+1
        sec
        lda cur_cx
        sbc anchor_x
        sta rect_w
        lda cur_cx+1
        sbc anchor_x+1
        sta rect_w+1
_tdr_xw:
        inc rect_w
        bne +
        inc rect_w+1
+
        ; Y: rect_y = min, rect_h = |dy|+1 (8-bit)
        lda anchor_y
        cmp cur_cy
        bcc _tdr_ya
        lda cur_cy
        sta rect_y
        lda anchor_y
        sec
        sbc cur_cy
        bra _tdr_yh
_tdr_ya:
        lda anchor_y
        sta rect_y
        lda cur_cy
        sec
        sbc anchor_y
_tdr_yh:
        sta rect_h
        inc rect_h
        lda draw_color
        sta rect_col
        lda #0
        sta rect_grad
        jsr tool_shape_fill_carry
        bcs _tdr_filled
        jmp tool_spaced_rect_outline
_tdr_filled:
        jsr tool_fill_type_on
        sec
        jsr draw_rect
        jmp tool_fill_type_off

_tds_circle:
        jsr tool_calc_dxdy
        lda tool_adx+1
        bne _tdc_r255
        lda tool_adx
        cmp tool_ady
        bcs _tdc_rset
        lda tool_ady
        bra _tdc_rset
_tdc_r255:
        lda #255
_tdc_rset:
        sta circ_r
        lda anchor_x
        sta circ_cx
        lda anchor_x+1
        sta circ_cx+1
        lda anchor_y
        sta circ_cy
        lda draw_color
        sta circ_col
        lda #0
        sta circ_grad
        jsr tool_shape_fill_carry
        bcs _tdc_filled
        lda circ_cx
        sta elip_cx
        lda circ_cx+1
        sta elip_cx+1
        lda circ_cy
        sta elip_cy
        lda circ_r
        sta elip_rx
        sta elip_ry
        lda circ_col
        sta elip_col
        lda circ_grad
        sta elip_grad
        jsr tool_brush_outline_on
        clc
        jsr draw_ellipse
        jmp tool_brush_outline_off
_tdc_filled:
        jsr tool_fill_type_on
        sec
        jsr draw_circle
        jmp tool_fill_type_off

_tds_ellipse:
        lda ell_state
        cmp #3
        beq _tde_fixed
        jsr tool_calc_dxdy
        lda tool_adx+1
        beq _tde_rx
        lda #255
        bra _tde_rxset
_tde_rx:
        lda tool_adx
_tde_rxset:
        sta elip_rx
        lda tool_ady
        sta elip_ry
        lda #0
        sta elip_angle
        bra _tde_common
_tde_fixed:
        lda ell_rx
        sta elip_rx
        lda ell_ry
        sta elip_ry
        lda ell_angle
        sta elip_angle
_tde_common:
        lda anchor_x
        sta elip_cx
        lda anchor_x+1
        sta elip_cx+1
        lda anchor_y
        sta elip_cy
        lda draw_color
        sta elip_col
        lda #0
        sta elip_grad
        jsr tool_shape_fill_carry
        bcs _tde_filled
        jsr tool_brush_outline_on
        clc
        jsr _tde_draw_current
        jmp tool_brush_outline_off
_tde_filled:
        jsr tool_fill_type_on
        sec
        jsr _tde_draw_current
        jmp tool_fill_type_off

_tde_draw_current:
        lda elip_angle
        beq _ted_axis
        jmp draw_ellipse_rotated
_ted_axis:
        jmp draw_ellipse

_tds_polygon:
        ; regular polygon: centre = anchor, radius = max(|dx|,|dy|) clamped 255
        jsr tool_calc_dxdy
        lda tool_adx+1
        bne _tdpg_r255
        lda tool_adx
        cmp tool_ady
        bcs _tdpg_rset
        lda tool_ady
        bra _tdpg_rset
_tdpg_r255:
        lda #255
_tdpg_rset:
        sta poly_r
        lda anchor_x
        sta poly_cx
        lda anchor_x+1
        sta poly_cx+1
        lda anchor_y
        sta poly_cy
        lda #PG_SIDES
        sta poly_sides
        lda #0
        sta poly_angle
        lda draw_color
        sta poly_col
        lda #0
        sta poly_grad
        jsr tool_shape_fill_carry
        bcs _tdpg_filled
        jsr tool_brush_outline_on
        clc
        jsr draw_polygon
        jmp tool_brush_outline_off
_tdpg_filled:
        jsr tool_fill_type_on
        sec
        jsr draw_polygon
        jmp tool_fill_type_off

;---------------------------------------------------------------------------------------
; shape_outline_line - graphics-library outline hook.
; Defaults to one-pixel lines, but paint tools can enable brush-stamped outlines.
;---------------------------------------------------------------------------------------
shape_outline_line:
        lda tool_brush_outline
        beq _sol_plain
        jmp tool_spaced_line
_sol_plain:
        jmp draw_line

tool_brush_outline_on:
        lda #1
        sta tool_brush_outline
        rts

tool_brush_outline_off:
        lda #0
        sta tool_brush_outline
        rts

tool_fill_type_on:
        lda #1
        sta fill_type_apply
        rts

tool_fill_type_off:
        lda #0
        sta fill_type_apply
        rts

;---------------------------------------------------------------------------------------
; tool_spaced_rect_outline - draw rect outline with the current brush + spacing.
; Uses rect_x/y/w/h already prepared by _tds_rect.
;---------------------------------------------------------------------------------------
tool_spaced_rect_outline:
        ; sro_x1 = rect_x + rect_w - 1
        clc
        lda rect_x
        adc rect_w
        sta sro_x1
        lda rect_x+1
        adc rect_w+1
        sta sro_x1+1
        lda sro_x1
        bne +
        dec sro_x1+1
+       dec sro_x1

        ; sro_y1 = rect_y + rect_h - 1
        clc
        lda rect_y
        adc rect_h
        sec
        sbc #1
        sta sro_y1

        lda draw_color
        sta line_col

        ; top
        lda rect_x
        sta line_x0
        lda rect_x+1
        sta line_x0+1
        lda rect_y
        sta line_y0
        lda sro_x1
        sta line_x1
        lda sro_x1+1
        sta line_x1+1
        lda rect_y
        sta line_y1
        jsr tool_spaced_line

        ; bottom
        lda sro_y1
        cmp rect_y
        beq _sro_sides
        lda rect_x
        sta line_x0
        lda rect_x+1
        sta line_x0+1
        lda sro_y1
        sta line_y0
        lda sro_x1
        sta line_x1
        lda sro_x1+1
        sta line_x1+1
        lda sro_y1
        sta line_y1
        jsr tool_spaced_line

_sro_sides:
        ; left
        lda sro_y1
        cmp rect_y
        beq _sro_done
        lda rect_x
        sta line_x0
        sta line_x1
        lda rect_x+1
        sta line_x0+1
        sta line_x1+1
        lda rect_y
        sta line_y0
        lda sro_y1
        sta line_y1
        jsr tool_spaced_line

        ; right
        lda sro_x1+1
        cmp rect_x+1
        bne _sro_right
        lda sro_x1
        cmp rect_x
        beq _sro_done
_sro_right:
        lda sro_x1
        sta line_x0
        sta line_x1
        lda sro_x1+1
        sta line_x0+1
        sta line_x1+1
        lda rect_y
        sta line_y0
        lda sro_y1
        sta line_y1
        jsr tool_spaced_line

_sro_done:
        rts

;---------------------------------------------------------------------------------------
; tool_shape_fill_carry - carry set for filled, clear for outline.
; Filled-shape previews draw as outlines to avoid live-canvas fill flicker.
;---------------------------------------------------------------------------------------
tool_shape_fill_carry:
        lda tool_preview_outline
        beq _tsfc_state
        clc
        rts
_tsfc_state:
        ldx cur_tool
        lda shape_fill,x
        lsr                     ; bit0 -> carry: 1=filled, 0=outline
        rts

;---------------------------------------------------------------------------------------
; tool_calc_dxdy - tool_adx (word) = |cur_cx - anchor_x|, tool_ady (byte) = |cur_cy-anchor_y|
;---------------------------------------------------------------------------------------
tool_calc_dxdy:
        sec
        lda cur_cx
        sbc anchor_x
        sta tool_adx
        lda cur_cx+1
        sbc anchor_x+1
        sta tool_adx+1
        bpl _tcd_dxpos
        sec
        lda #0
        sbc tool_adx
        sta tool_adx
        lda #0
        sbc tool_adx+1
        sta tool_adx+1
_tcd_dxpos:
        sec
        lda cur_cy
        sbc anchor_y
        bcs _tcd_dypos
        eor #$FF
        clc
        adc #1
_tcd_dypos:
        sta tool_ady
        rts

;---------------------------------------------------------------------------------------
; Ellipse special mode helpers.
;---------------------------------------------------------------------------------------
tool_ellipse_latch_radii:
        jsr tool_clamp_cursor
        jsr tool_calc_dxdy
        lda tool_adx+1
        beq _telr_rxlo
        lda #255
        bra _telr_rxset
_telr_rxlo:
        lda tool_adx
_telr_rxset:
        sta ell_rx
        lda tool_ady
        sta ell_ry
        rts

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

;---------------------------------------------------------------------------------------
; tool_clip_canvas / tool_clip_off - bound plot_pixel to the canvas (16-bit right edge)
;---------------------------------------------------------------------------------------
tool_clip_canvas:
        lda #<CANVAS_X1
        sta clip_x1
        lda #>CANVAS_X1
        sta clip_x1+1
        lda #CANVAS_Y0
        sta clip_y0
        lda #CANVAS_Y1
        sta clip_y1
        lda #1
        sta clip_enable
        rts

tool_clip_off:
        lda #0
        sta clip_enable
        rts

;---------------------------------------------------------------------------------------
; tool_clear_edit_state - cancel transient drag/edit state when switching modal tools.
;---------------------------------------------------------------------------------------
tool_cancel_edit:
        lda tool_has_prev
        beq _tce_clear
        jsr tool_restore_prev
_tce_clear:
        lda ell_state
        cmp #3
        bne _tce_clear_state
        jsr tool_ellipse_clear_angle
_tce_clear_state:
        jmp tool_clear_edit_state

tool_clear_edit_state:
        lda #0
        sta tool_drag_active
        sta tool_has_prev
        sta tool_btn
        sta tool_preview_outline
        sta tool_brush_outline
        sta cv_state
        sta pg_count
        sta pg_filled_mode
        sta bsr_float_active
        sta bsr_float_cut
        sta tx_active
        sta stroke_active
        sta air_active
        sta air_size_active
        sta ell_state
        sta brushsel_poly_mode
        rts

;---------------------------------------------------------------------------------------
; State
;---------------------------------------------------------------------------------------
tool_drag_active: .byte 0
tool_has_prev:    .byte 0
tool_btn:         .byte 0       ; which button started the current drag (LEFT/RIGHT mask)
tool_preview_outline: .byte 0   ; 1 = rubber-band filled shapes as outlines only
tool_brush_outline: .byte 0     ; 1 = graphics outlines call tool_spaced_line
air_active:       .byte 0       ; airbrush stroke has already captured undo
air_size_active:  .byte 0       ; 1=armed, 2=drag-sizing the airbrush nozzle
anchor_x:         .word 0
anchor_y:         .byte 0
cur_cx:           .word 0
cur_cy:           .byte 0
tool_adx:         .word 0
tool_ady:         .byte 0
ell_state:        .byte 0       ; 0 idle, 1 sizing drag, 2 active resize, 3 rotate drag
ell_rx:           .byte 0
ell_ry:           .byte 0
ell_angle:        .byte 0       ; 0-255, 64=90 degrees clockwise
ell_start_angle:  .byte 0       ; absolute cursor angle captured when rotate phase starts
ell_dx:           .word 0
ell_absx:         .byte 0
ell_absy:         .byte 0
ell_xneg:         .byte 0
ell_yneg:         .byte 0
ell_minor:        .byte 0
ell_major:        .byte 0
ell_q:            .byte 0
ell_num:          .word 0
ell_deg:          .word 0
ell_last_deg:     .word $FFFF
s_ellipse_angle:  .text "000*", 0

tff_minx:         .word 0
tff_maxx:         .word 0
tff_miny:         .byte 0
tff_maxy:         .byte 0
tff_scanx:        .word 0
tff_scany:        .byte 0
tff_left:         .word 0
tff_right:        .word 0
tff_hit:          .byte 0

bx0:              .word 0
by0:              .byte 0
bx1:              .word 0
by1:              .byte 0
pb_rx:            .byte 0
pb_ry:            .byte 0
pb_tmp:           .byte 0
pb_margin:        .byte 0
pb_sym_x:         .word 0

cur_cc0:          .byte 0
cur_cr0:          .byte 0
cur_cc1:          .byte 0
cur_cr1:          .byte 0
prev_cc0:         .byte 0
prev_cr0:         .byte 0
prev_cc1:         .byte 0
prev_cr1:         .byte 0

rr_off:           .word 0
rr_rows:          .byte 0
rr_tmp:           .word 0

bsr_x0:           .word 0
bsr_x1:           .word 0
bsr_y0:           .byte 0
bsr_y1:           .byte 0
bsr_w:            .word 0
bsr_h:            .byte 0
bsr_px:           .word 0
bsr_py:           .byte 0
bsr_rows:         .byte 0
bsr_float_active: .byte 0       ; 1 = picked-up brush is floating under the cursor until drop
bsr_float_cut:    .byte 0       ; 1 = floating brush already captured undo before source clear

ab_rng:           .byte $A5     ; airbrush LFSR seed
ab_dx:            .byte 0
ab_dy:            .byte 0
ab_cnt:           .byte 0

sp_e2:            .word 0
sp_tmp:           .word 0
sp_dx:            .word 0
sp_dy:            .word 0
sp_sx:            .byte 0
sp_sy:            .byte 0
sp_err:           .word 0
sp_x:             .word 0
sp_y:             .byte 0
sp_steps:         .word 0
sp_tick:          .byte 0
sp_run_every:     .byte 1
sp_mode_runtime:  .byte 0
sp_total_steps:   .word 0
sp_nt_denom:      .word 0
sp_nt_acc:        .word 0
sp_nt_num:        .byte 0
sro_x1:           .word 0
sro_y1:           .byte 0

cv_state:         .byte 0       ; curve tool: 0 idle, 1 chord, 2 bend
cv_p1x:           .word 0       ; curve endpoint p1
cv_p1y:           .byte 0
cbb_v:            .word 0       ; curve bbox fold scratch
pg_count:         .byte 0       ; polygon tool vertex count (1..32 while active)
pg_filled_mode:   .byte 0       ; polygon mode latched at start: 0=outline, 1=filled
pg_i:             .byte 0
pg_j:             .byte 0

tx_active:        .byte 0       ; text tool: 1 = cursor placed / typing
tx_col:           .byte 0
tx_row:           .byte 0
tx_start_col:     .byte 0
tx_key:           .byte 0
tx_tmp:           .byte 0
glyph_buf:        .byte 0,0,0,0,0,0,0,0   ; 8x8 glyph (1bpp) read from char ROM
gl_tmp:           .word 0
gl_basey:         .byte 0
gl_row:           .byte 0
gl_col:           .byte 0
gl_bits:          .byte 0

mag_pick:         .byte 0       ; 1 = armed, choosing the region to magnify
mag_cvx:          .word 0       ; candidate view origin during pick / rezoom centre
mag_cvy:          .byte 0
mag_key:          .byte 0       ; pan/zoom keypress
mag_z:            .byte 4       ; current zoom factor (2/4/8/16)
mag_zsh:          .byte 0       ; log2(mag_z); 0 = uninitialised
mag_vieww:        .byte 36      ; source pixels across the zoom view
mag_viewh:        .byte 47      ; source pixels down
mag_vxmax:        .word 0       ; max view origin x (CANVAS_X1-vieww+1)
mag_vymax:        .byte 0       ; max view origin y
mag_amask:        .byte 0       ; block align-down mask (256 - mag_z)
mag_hw:           .byte 0       ; half view width/height (scratch)
mag_hh:           .byte 0
mag_suppress:     .byte 0       ; 1 = plot_pixel/get_pixel bypass the magnify hook
mag_preview:      .byte 0       ; 1 = magnify_plot draws the zoom block only (shape preview)
msrc_x:           .word 0       ; mouse remapped to source coords
msrc_y:           .byte 0
msave_x:          .word 0       ; saved real mouse during override
msave_y:          .byte 0
mag_bx:           .word 0       ; zoom block screen origin (from mag_src_to_screen)
mag_by:           .byte 0
mpb_i:            .byte 0       ; mag_pokeblock loop counters
mpb_j:            .byte 0
mag_vx:           .word 0       ; magnify source view origin
mag_vy:           .byte 0
mag_vrow:         .byte 0
mag_vcol:         .byte 0
mag_scry:         .byte 0
mag_x:            .word 0       ; source pixel under edit
mag_y:            .byte 0
mag_col:          .byte 0
msp_cc:           .word 0       ; mag_setptr scratch
msp_off:          .word 0
msp_tmp:          .word 0
