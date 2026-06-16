;=======================================================================================
; Magnify mode overlay (MODE window, $B000).
;
; The whole magnify subsystem: split-view fat-bits editing (left 1x / right zoomed),
; region pick, arrow-key pan, zoom levels, the per-pixel plot/peek redirects, and the
; commit-on-exit copy. Code only - all magnify STATE lives resident in paint/tools.asm
; (mag_*, msrc_*, msave_*, msp_*, mpb_*) because overlay RAM is reset on every re-DMA.
;
; Loaded on demand by ovr_mag_ensure and stays in the $B000 window for the whole
; magnify session; modal overlays at $A000 (flood fill, menus, requesters) run
; concurrently without touching it. Only the 8KB ovr-file tramples $B000 - its
; invoker exits the mode and clears ovr_mag_loaded first.
;
; Entry table (fixed offsets; the resident stubs in paint/tools.asm call these):
;=======================================================================================

        .cpu "45gs02"
        .include "../../target/main.lbl"

        * = OVR_MODE_WINDOW_ADDR

        jmp mag_toggle_impl      ; +0  MG icon: arm region pick / exit
        jmp mag_leave_impl       ; +3  cancel pick / leave magnify
        jmp mag_handle_impl      ; +6  per-frame interaction while mag_on
        jmp mag_zoom_in_impl     ; +9  ZM icon: increase zoom
        jmp mag_zoom_out_impl    ; +12 ZM icon: decrease zoom
        jmp mag_pick_handle_impl ; +15 per-frame region pick while armed
        jmp magnify_plot_impl    ; +18 plot_pixel redirect (SOURCE coords)
        jmp magnify_peek_impl    ; +21 get_pixel redirect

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
mag_zoom_in_impl:
        lda mag_zsh
        bne _mzi_have
        lda #MAG_ZSH_DEF
_mzi_have:
        cmp #MAG_ZSH_MAX
        bcs mz_done
        clc
        adc #1
        bra mag_zoom_apply

mag_zoom_out_impl:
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
mag_toggle_impl:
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
        jsr mag_clear_edit_keep_float
        jmp ui_tools_all
_mt_arm:
        lda tool_has_prev
        beq _mt_arm_clean
        jsr tool_restore_prev
_mt_arm_clean:
        jsr mag_clear_edit_keep_float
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
mag_leave_impl:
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
        jsr mag_clear_edit_keep_float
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
        lda #UI_WHITE           ; white divider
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
        jsr mag_clear_edit_keep_float
        lda #0
        sta mag_on
        sta mag_pick
        jmp ui_draw             ; restore chrome + button states

;---------------------------------------------------------------------------------------
; mag_pick_handle - armed: show a rubber rectangle of the region to magnify; click chooses
;---------------------------------------------------------------------------------------
mag_pick_handle_impl:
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
        lda #UI_WHITE           ; white pick rectangle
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
        jsr mag_clear_edit_keep_float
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
        ; While the text cursor is active every keystroke belongs to the text tool -
        ; otherwise '<' '>' '+' '-' would zoom instead of typing (manual: text works
        ; in Magnify mode; ESC or a tool click ends text entry).
        lda cur_tool
        cmp #TOOL_TEXT
        bne _mcp_chkkey
        lda tx_active
        beq _mcp_chkkey
        rts
_mcp_chkkey:
        lda KEY_ASCII
        bne _mcp_key
        rts
_mcp_key:
        sta mag_key
        cmp #$1D                ; is it one of OUR keys? (pan / zoom)
        beq _mcp_eat
        cmp #$9D
        beq _mcp_eat
        cmp #$11
        beq _mcp_eat
        cmp #$91
        beq _mcp_eat
        cmp #$3E
        beq _mcp_eat
        cmp #$3C
        beq _mcp_eat
        cmp #$2B
        beq _mcp_eat
        cmp #$2D
        beq _mcp_eat
        rts                     ; not ours: leave it for menu_shortcut_update
                                ; (F9/F10 panel toggles, mode keys, Q, ? ...) -
                                ; eating every key made those dead in magnify
_mcp_eat:
        lda #0
        sta KEY_ASCII           ; acknowledge only what we handle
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
mag_handle_impl:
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
        ; dispatch the selected tool (shapes commit-only; curve unsupported here;
        ; brushsel's marquee owns the $50000 snapshot = the magnify source - skip it)
        ldx cur_tool
        lda tool_class,x
        cmp #TC_SHAPE
        beq _mh_shape
        cmp #TC_CURVE
        beq _mh_restore
        cmp #TC_BRUSHSEL
        beq _mh_restore
        jsr th_normal
        bra _mh_restore
_mh_shape:
        lda cur_tool            ; the polygon is a multi-click vertex tool, not an
        cmp #TOOL_POLYGON       ; anchor-drag shape - give it its own magnify flow
        bne _mh_shape2
        jsr th_poly_mag
        bra _mh_restore
_mh_shape2:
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
        ; If a magnify shape drag releases outside the canvas, erase its rubber
        ; band and cancel it here. Otherwise the next in-canvas click can commit
        ; from a stale anchor. The multi-click polygon is exempt: no button is
        ; held between its clicks, so off-canvas trips must not cancel it.
        lda tool_drag_active
        beq _mh_done
        lda cur_tool
        cmp #TOOL_POLYGON
        beq _mh_done
        lda mouse_buttons
        and tool_btn
        bne _mh_done
        lda #0
        sta mag_suppress        ; the erase must draw through the magnify redirect
        jsr mag_prev_erase
        lda #1
        sta mag_suppress
        jsr mag_clear_edit_keep_float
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
magnify_plot_impl:
        lda plot_x
        sta mag_x
        lda plot_x+1
        sta mag_x+1
        lda plot_y
        sta mag_y
        lda plot_col
        sta mag_col
        ; Three modes:
        ;   commit (default)       : write the source + both views in mag_col
        ;   preview (mag_preview=1): both views only; the source stays clean
        ;   erase   (mag_erase=1)  : both views restored FROM the committed source
        ;                            pixel - redrawing the previous rubber-band shape
        ;                            in this mode wipes it in O(shape pixels).
        lda mag_erase
        beq _mgp_chkprev
        jsr mag_setptr          ; PTR -> source byte
        ldz #0
        lda [PTR],z             ; erase colour = committed source pixel
        sta mag_col
        bra _mgp_left
_mgp_chkprev:
        lda mag_preview
        beq _mgp_commit
        jsr mag_setptr          ; address only - no source write
        bra _mgp_left
_mgp_commit:
        ; 1) source image ($50000)  (mag_setptr -> PTR = $05:offset)
        jsr mag_setptr
        ldz #0
        lda mag_col
        sta [PTR],z
_mgp_left:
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
magnify_peek_impl:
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
        lda #0
        sta mag_phave           ; no rubber band drawn yet this drag
_tsm_done:
        rts
_tsm_active:
        lda mouse_buttons
        and tool_btn
        beq _tsm_commit         ; button released -> commit the final shape
        ; --- HELD: live rubber band in BOTH views, O(shape pixels) per frame ---
        ; Erase last frame's shape by redrawing it in mag_erase mode (each pixel is
        ; restored from the clean source), then draw this frame's shape with
        ; mag_preview=1 (both views, source untouched). No full-view re-render.
        jsr tool_clip_canvas
        jsr mag_prev_erase
        jsr tool_clamp_cursor
        lda #1
        sta mag_preview
        jsr tool_draw_shape_at
        lda #0
        sta mag_preview
        jsr tool_clip_off
        lda cur_cx              ; remember the endpoint for the next erase
        sta mag_pcx
        lda cur_cx+1
        sta mag_pcx+1
        lda cur_cy
        sta mag_pcy
        lda #1
        sta mag_phave
        rts
_tsm_commit:
        ; Erase the last preview, then commit the shape into the source + both views.
        jsr tool_clip_canvas
        jsr mag_prev_erase
        jsr tool_clamp_cursor
        jsr tool_draw_shape_at
        jsr tool_clip_off
        lda #0
        sta tool_drag_active
        rts

;---------------------------------------------------------------------------------------
; mag_prev_erase - wipe the previous frame's rubber band: redraw the same shape
; (current anchor -> saved mag_pcx/mag_pcy) with mag_erase=1, so every pixel it
; touched is restored from the committed source in both views.
;---------------------------------------------------------------------------------------
mag_prev_erase:
        lda mag_phave
        bne +
        rts
+       lda #0
        sta mag_phave
        lda mag_pcx
        sta cur_cx
        lda mag_pcx+1
        sta cur_cx+1
        lda mag_pcy
        sta cur_cy
        lda #1
        sta mag_erase
        jsr tool_draw_shape_at
        lda #0
        sta mag_erase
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
; th_poly_mag - the multi-click vertex polygon inside magnify. Mirrors th_polygon
; (click adds vertices; click near the origin or SPACE with >= 3 closes; ESC
; cancels; 32-vertex cap) but the preview rides the rubber-band machinery: every
; frame last frame's chords+rubber are wiped in mag_erase mode and redrawn with
; mag_preview, so NOTHING touches the source until the polygon closes. The close
; goes through the normal tool_polygon_commit, whose draws commit through the
; magnify redirect into the source and both views.
;---------------------------------------------------------------------------------------
th_poly_mag:
        lda tool_drag_active
        bne _tpm_active
        lda mouse_left_click
        beq _tpm_chkr
        lda #MOUSE_BUTTON_LEFT
        sta tool_btn
        lda cur_fg
        sta draw_color
        bra _tpm_begin
_tpm_chkr:
        lda mouse_right_click
        beq _tpm_done
        lda #MOUSE_BUTTON_RIGHT
        sta tool_btn
        lda cur_bg
        sta draw_color
_tpm_begin:
        ; tool_polygon_begin minus the page snapshot ($50000 is the magnify
        ; source) and minus undo_capture (a no-op while mag_on anyway)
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
        lda #0
        sta mag_phave
_tpm_done:
        rts

_tpm_active:
        jsr tool_clip_canvas
        jsr tpm_wipe            ; last frame's chords+rubber off the views
        jsr tool_clamp_cursor

        lda KEY_ASCII
        beq _tpm_mouse
        cmp #$1B                ; ESC cancels - nothing was committed
        beq _tpm_esc
        cmp #$20                ; SPACE completes the polygon back to origin
        beq _tpm_space
        cmp #$A0
        bne _tpm_mouse
_tpm_space:
        lda #0
        sta KEY_ASCII
        lda pg_filled_mode
        beq _tpm_spc2
        lda cur_fg              ; filled polygon completes with FG fill
        sta draw_color
_tpm_spc2:
        lda pg_count
        cmp #3
        bcc _tpm_draw
        jmp tool_polygon_commit
_tpm_esc:
        lda #0
        sta KEY_ASCII
        sta tool_drag_active
        sta pg_count
        sta pg_filled_mode
        jmp tool_clip_off

_tpm_mouse:
        lda mouse_left_click
        ora mouse_right_click
        beq _tpm_draw
        lda pg_count
        cmp #3
        bcc _tpm_add
        jsr tool_polygon_at_origin
        bcs _tpm_commit
_tpm_add:
        lda pg_count
        cmp #32
        bcs _tpm_commit
        jsr tool_polygon_add_cur
        bra _tpm_draw
_tpm_commit:
        lda pg_count
        cmp #3
        bcc _tpm_draw
        jmp tool_polygon_commit

_tpm_draw:
        lda #1
        sta mag_preview         ; chords live in the views only until the close
        jsr tool_polygon_draw_preview
        lda #0
        sta mag_preview
        lda cur_cx              ; remember the rubber endpoint for the next wipe
        sta mag_pcx
        lda cur_cx+1
        sta mag_pcx+1
        lda cur_cy
        sta mag_pcy
        lda #1
        sta mag_phave
        jmp tool_clip_off

; tpm_wipe - redraw last frame's preview in erase mode (rubber endpoint = the
; saved cursor) so every pixel it touched is restored from the source.
tpm_wipe:
        lda mag_phave
        bne +
        rts
+       lda #0
        sta mag_phave
        lda mag_pcx
        sta cur_cx
        lda mag_pcx+1
        sta cur_cx+1
        lda mag_pcy
        sta cur_cy
        lda #1
        sta mag_erase
        jsr tool_polygon_draw_preview
        lda #0
        sta mag_erase
        rts

;---------------------------------------------------------------------------------------
; mag_clear_edit_keep_float - tool_clear_edit_state, but a floating picked-up brush
; SURVIVES magnify transitions (DPaint: the brush stays attached to the pointer on
; either side of the split). The float still ends on brush/tool selection, which
; goes through the resident tool_cancel_edit instead.
;---------------------------------------------------------------------------------------
mag_clear_edit_keep_float:
        lda bsr_float_active
        pha
        lda bsr_float_cut
        pha
        jsr tool_clear_edit_state
        pla
        sta bsr_float_cut
        pla
        sta bsr_float_active
        rts

        .cerror * > OVR_MODE_WINDOW_ADDR + OVR_MODE_WINDOW_SIZE, "magnify overlay exceeds OVR_MODE_WINDOW_SIZE"

        .fill OVR_MODE_WINDOW_ADDR + OVR_MODE_WINDOW_SIZE - *, 0
