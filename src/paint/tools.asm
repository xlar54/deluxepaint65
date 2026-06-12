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
        lda mag_on              ; sizing previews via the $50000 snapshot page,
        ora mag_pick            ; which is the live magnify source - refuse while
        beq +                   ; magnify owns it (spraying still works in the zoom)
        rts
+       lda #TOOL_AIRBRUSH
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
        lda #4                  ; white preview circle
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
        jsr tx_curs_hide        ; wipe the cursor at its OLD cell before moving it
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
        lda #0
        sta tx_curs_phase       ; show the cursor at the new cell right away

_tht_type:
        lda tx_active
        beq _tht_done
        lda KEY_ASCII
        beq _tht_done
        sta tx_key
        lda #0
        sta KEY_ASCII           ; acknowledge (advance keyboard queue)
        jsr tx_curs_hide        ; key may draw/move - take the cursor off screen first
        lda #0
        sta tx_curs_phase       ; restart blink ON so the cursor reappears promptly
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
        lda tx_active           ; blink the insertion cursor while text entry is live
        beq +
        jmp tx_curs_tick
+       rts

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
; Text insertion cursor - blinking 8x2 underscore at the bottom of cell
; (tx_col,tx_row), drawn in draw_color. Normal mode saves/restores the pixels
; beneath it; magnify mode reuses the rubber-band machinery (mag_preview draws the
; views only, mag_erase restores them from the source) so the cursor can never be
; baked into the picture. tool_clear_edit_state erases it before any state reset,
; which also runs before the magnify-entry page snapshot.
;=======================================================================================
TX_CURS_PERIOD = 32             ; blink cycle in frames (~0.64s PAL)

tx_curs_tick:
        inc tx_curs_phase
        lda tx_curs_phase
        and #(TX_CURS_PERIOD-1)
        cmp #(TX_CURS_PERIOD/2)
        bcs _tct_offhalf
        lda tx_curs_vis         ; ON half-cycle: draw once
        bne _tct_done
        jmp tx_curs_draw
_tct_offhalf:
        lda tx_curs_vis         ; OFF half-cycle: erase once
        beq _tct_done
        jmp tx_curs_erase
_tct_done:
        rts

tx_curs_hide:                   ; erase immediately if visible (before move/type)
        lda tx_curs_vis
        beq +
        jmp tx_curs_erase
+       rts

tx_curs_draw:
        ; pixel origin from the CURRENT cell - stored so the erase hits the same spot
        lda tx_col
        sta tx_curs_x
        lda #0
        sta tx_curs_x+1
        asl tx_curs_x
        rol tx_curs_x+1
        asl tx_curs_x
        rol tx_curs_x+1
        asl tx_curs_x
        rol tx_curs_x+1
        lda tx_row
        asl
        asl
        asl
        clc
        adc #6                  ; underscore rows 6..7 of the cell
        sta tx_curs_y
        lda mag_on
        bne _tcd_mag
        jsr tx_curs_save_under
        jsr tx_curs_bar
        bra _tcd_vis
_tcd_mag:
        lda #1
        sta mag_preview         ; both views only - never into the source page
        jsr tx_curs_bar
        lda #0
        sta mag_preview
_tcd_vis:
        lda #1
        sta tx_curs_vis
        rts

tx_curs_erase:
        lda mag_on
        bne _tce_mag
        jsr tx_curs_restore_under
        bra _tce_novis
_tce_mag:
        lda #1
        sta mag_erase           ; restore both views from the committed source
        jsr tx_curs_bar
        lda #0
        sta mag_erase
_tce_novis:
        lda #0
        sta tx_curs_vis
        rts

; tx_curs_bar - plot the 8x2 underscore at (tx_curs_x, tx_curs_y) in draw_color
tx_curs_bar:
        lda #0
        sta tx_ci
_tcb_row:
        lda #0
        sta tx_cj
_tcb_col:
        clc
        lda tx_curs_x
        adc tx_cj
        sta plot_x
        lda tx_curs_x+1
        adc #0
        sta plot_x+1
        clc
        lda tx_curs_y
        adc tx_ci
        sta plot_y
        lda draw_color
        sta plot_col
        jsr plot_pixel
        inc tx_cj
        lda tx_cj
        cmp #8
        bne _tcb_col
        inc tx_ci
        lda tx_ci
        cmp #2
        bne _tcb_row
        rts

; tx_curs_save_under / tx_curs_restore_under - the 16 pixels beneath the cursor
; (normal mode only; magnify erases from the source instead)
tx_curs_save_under:
        lda #0
        sta tx_ci
        sta tx_ck
_tcsu_row:
        lda #0
        sta tx_cj
_tcsu_col:
        jsr tx_curs_pixpos
        jsr get_pixel
        ldx tx_ck
        sta tx_curs_buf,x
        inc tx_ck
        inc tx_cj
        lda tx_cj
        cmp #8
        bne _tcsu_col
        inc tx_ci
        lda tx_ci
        cmp #2
        bne _tcsu_row
        rts

tx_curs_restore_under:
        lda #0
        sta tx_ci
        sta tx_ck
_tcru_row:
        lda #0
        sta tx_cj
_tcru_col:
        jsr tx_curs_pixpos
        ldx tx_ck
        lda tx_curs_buf,x
        sta plot_col
        jsr plot_pixel
        inc tx_ck
        inc tx_cj
        lda tx_cj
        cmp #8
        bne _tcru_col
        inc tx_ci
        lda tx_ci
        cmp #2
        bne _tcru_row
        rts

; tx_curs_pixpos - plot_x/plot_y = cursor origin + (tx_cj, tx_ci)
tx_curs_pixpos:
        clc
        lda tx_curs_x
        adc tx_cj
        sta plot_x
        lda tx_curs_x+1
        adc #0
        sta plot_x+1
        clc
        lda tx_curs_y
        adc tx_ci
        sta plot_y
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

;=======================================================================================
; MAGNIFY STUBS - the magnify subsystem lives in the ovr-mag MODE overlay at $B000
; (src/overlays/ovr-mag.asm). All magnify STATE stays resident (with the other tool
; state below) because overlay RAM resets on every re-DMA. These stubs keep every
; caller unchanged and route through the fixed entry table at OVR_MODE_WINDOW_ADDR.
; Invariant: while mag_on or mag_pick is set the overlay IS loaded - ovr_mag_ensure
; loads it on the arming entry points, and only ovr-file may trample $B000 (its
; invoker exits the mode and clears ovr_mag_loaded first).
;=======================================================================================
mag_toggle:
        jsr ovr_mag_ensure      ; MG icon: load the mode overlay on demand
        bcs +
        jmp OVR_MODE_WINDOW_ADDR+0
+       rts

mag_leave:
        lda ovr_mag_loaded      ; nothing loaded -> no magnify state to leave
        beq +
        jmp OVR_MODE_WINDOW_ADDR+3
+       rts

mag_handle:                     ; per-frame; only reached while mag_on=1 (loaded)
        jmp OVR_MODE_WINDOW_ADDR+6

mag_zoom_in:
        jsr ovr_mag_ensure      ; ZM icon also sets the level before magnifying
        bcs +
        jmp OVR_MODE_WINDOW_ADDR+9
+       rts

mag_zoom_out:
        jsr ovr_mag_ensure
        bcs +
        jmp OVR_MODE_WINDOW_ADDR+12
+       rts

mag_pick_handle:                ; per-frame; only reached while mag_pick=1 (loaded)
        jmp OVR_MODE_WINDOW_ADDR+15

magnify_plot:                   ; plot_pixel hook; only reached while mag_on=1
        jmp OVR_MODE_WINDOW_ADDR+18

magnify_peek:                   ; get_pixel hook; only reached while mag_on=1
        jmp OVR_MODE_WINDOW_ADDR+21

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
        lda #4                  ; white marquee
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
        sta brush_paint_mode    ; manual: "Matte is the default mode when you
                                ; create a custom brush using the Brush Selector"
        jsr tool_clip_off
        lda #TOOL_DFREEHAND
        sta cur_tool
        jsr ui_tools_all
        jsr ui_brush_bank
        lda #<s_matte           ; title status shows the painting mode
        ldx #>s_matte
        jmp menu_update_title_status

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
        lda #4                  ; white marquee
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
        lda #4                  ; white crosshair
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
        lda mag_on              ; inside magnify the float rides the rubber-band
        beq _tbf_normal         ; machinery instead of the $50000 snapshot (which
        jmp tbf_mag_handle      ; IS the magnify source page)
_tbf_normal:
        jsr tool_in_canvas
        bcs _tbf_in_canvas
        jsr tbf_end_stroke      ; a drag that wandered off the canvas ends here
        lda tool_has_prev
        beq _tbf_done
        jsr tool_restore_prev
        lda #0
        sta tool_has_prev
_tbf_done:
        rts

_tbf_in_canvas:
        jsr tool_clip_canvas
        lda mouse_buttons
        and #(MOUSE_BUTTON_LEFT | MOUSE_BUTTON_RIGHT)
        bne _tbf_paint
        jsr tbf_end_stroke      ; button released -> seal the painted trail

        ; --- hover: the captured brush follows the cursor as a preview ---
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

_tbf_paint:
        ; --- held: freehand-paint with the captured brush (DPaint: the pickup IS
        ; the current brush - a click leaves one copy, dragging paints a trail).
        ; brush_stroke interpolates; brush_dab dispatches BRUSH_CUSTOM. The float
        ; stays active until another brush or tool is selected (tool_cancel_edit).
        lda bsr_float_paint
        bne _tbf_paint_go
        lda tool_has_prev       ; stroke start: take the hover preview off screen
        beq _tbf_paint_undo
        jsr tool_restore_prev
        lda #0
        sta tool_has_prev
_tbf_paint_undo:
        lda bsr_float_cut
        bne _tbf_paint_arm      ; the cut already captured undo at pickup
        jsr undo_capture
_tbf_paint_arm:
        lda #0
        sta bsr_float_cut       ; later strokes are plain copies with their own undo
        sta stroke_active       ; fresh stroke: first dab stamps at the cursor
        lda #1
        sta bsr_float_paint
_tbf_paint_go:
        jsr brush_stroke
        jmp tool_clip_off

;---------------------------------------------------------------------------------------
; tbf_end_stroke - if a float paint-stroke was running, close it: stop the stroke and
; re-snapshot the page so the hover preview's restores preserve the painted trail.
;---------------------------------------------------------------------------------------
tbf_end_stroke:
        lda bsr_float_paint
        bne +
        rts
+       lda #0
        sta bsr_float_paint
        sta stroke_active
        jmp tool_snapshot_page  ; also clears tool_has_prev

;---------------------------------------------------------------------------------------
; tbf_mag_handle - floating brush inside magnify (mouse already remapped to SOURCE
; coords, plot redirect enabled by mag_handle). Hover draws the brush into both
; views only (mag_preview); the wipe redraws it at the previous spot in mag_erase
; mode, restoring exactly the (non-transparent) pixels it covered from the source.
; Held = freehand trail committed to source + views. NO snapshot use in here.
;---------------------------------------------------------------------------------------
tbf_mag_handle:
        jsr tool_clip_canvas
        lda mouse_buttons
        and #(MOUSE_BUTTON_LEFT | MOUSE_BUTTON_RIGHT)
        bne _tbm_paint
        ; release ends a stroke; the source already holds the trail (no snapshot)
        lda bsr_float_paint
        beq _tbm_hover
        lda #0
        sta bsr_float_paint
        sta stroke_active
_tbm_hover:
        jsr tbf_mag_wipe        ; take last frame's hover image off the views
        jsr tool_clamp_cursor
        lda #1
        sta mag_preview         ; both views only - never into the source
        jsr tool_brush_float_draw
        lda #0
        sta mag_preview
        lda cur_cx              ; remember the spot for the next wipe
        sta bsr_pvx
        lda cur_cx+1
        sta bsr_pvx+1
        lda cur_cy
        sta bsr_pvy
        lda #1
        sta bsr_pvhave
        jmp tool_clip_off
_tbm_paint:
        lda bsr_float_paint
        bne _tbm_paint_go
        jsr tbf_mag_wipe        ; stroke start: hover image off first
        lda bsr_float_cut
        bne _tbm_arm            ; the cut already captured undo at pickup
        jsr undo_capture        ; (undo is magnify-aware)
_tbm_arm:
        lda #0
        sta bsr_float_cut
        sta stroke_active
        lda #1
        sta bsr_float_paint
_tbm_paint_go:
        jsr brush_stroke        ; dabs commit to source + views via the redirect
        jmp tool_clip_off

; tbf_mag_wipe - erase the hover image: redraw the brush at its previous spot with
; mag_erase=1 (each plotted pixel is restored from the committed source).
tbf_mag_wipe:
        lda bsr_pvhave
        bne +
        rts
+       lda #0
        sta bsr_pvhave
        lda bsr_pvx
        sta dab_x
        lda bsr_pvx+1
        sta dab_x+1
        lda bsr_pvy
        sta dab_y
        lda #1
        sta mag_erase
        jsr custom_brush_dab
        lda #0
        sta mag_erase
        rts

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
        jsr tx_curs_hide        ; never leave (or snapshot) a text cursor on screen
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
        sta bsr_float_paint
        sta bsr_pvhave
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
bsr_float_paint:  .byte 0       ; 1 = float paint-stroke in progress (button held)
bsr_pvx:          .word 0       ; magnify hover image position (for the erase wipe)
bsr_pvy:          .byte 0
bsr_pvhave:       .byte 0       ; 1 = a hover image is on the magnify views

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
tx_curs_vis:      .byte 0       ; 1 = the blink cursor is currently on screen
tx_curs_phase:    .byte 0       ; frame counter driving the blink
tx_curs_x:        .word 0       ; pixel origin the cursor was DRAWN at (for the erase)
tx_curs_y:        .byte 0
tx_ci:            .byte 0       ; cursor blit loop counters
tx_cj:            .byte 0
tx_ck:            .byte 0
tx_curs_buf:      .fill 16, 0   ; pixels beneath the cursor (normal-mode restore)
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
mag_preview:      .byte 0       ; 1 = magnify_plot draws both views only (no source write)
mag_erase:        .byte 0       ; 1 = magnify_plot restores views from the source (rubber-band wipe)
mag_phave:        .byte 0       ; 1 = a rubber-band shape from the previous frame is on screen
mag_pcx:          .word 0       ; previous frame's rubber-band endpoint
mag_pcy:          .byte 0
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
