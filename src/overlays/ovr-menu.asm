;=======================================================================================
; Pull-down menu overlay (MODAL window, $A000).
;
; Owns the drop-down panel: geometry tables, item tables, item strings, the modal
; open/highlight/select loop. The resident side (paint/menu.asm) keeps the per-frame
; hover bar, the bar hit-test, the command dispatcher, and the shared state bytes
; (mu_idx in, mu_cmd out) - so by the time a chosen command invokes another modal
; overlay (file/flip/quit/...), this one has already returned and the window is free.
;
; Contract:
;   in : mu_idx = menu index 0..MENU_COUNT-1 (set by menu_bar_click before invoking)
;   out: A = mu_cmd = chosen CMD_* id (CMD_NONE when dismissed)
;
; Entry table (fixed offsets; resident code never sees overlay-internal labels):
;   OVR_WINDOW_ADDR+0 : open the menu panel
;=======================================================================================

        .cpu "45gs02"
        .include "../../target/main.lbl"

        * = OVR_WINDOW_ADDR

        jmp menu_open                   ; +0 : mu_idx -> A = command id

;=======================================================================================
; Panel geometry (parallel to the resident mbar_* tables, indexed by mu_idx).
; Drop-down panels can be wider than the title and right-edge menus are pulled left.
;=======================================================================================
mpanel_x_lo:    .byte <2, <62, <106, <142, <178, <208, <224
mpanel_x_hi:    .byte >2, >62, >106, >142, >178, >208, >224
mpanel_w:       .byte 136, 80, 72, 80, 96, 112, 96
mitemcount:     .byte 13, 10, 9, 7, 9, 7, 11
mitems_lo:      .byte <items_picture, <items_brush, <items_mode, <items_anim, <items_color, <items_effect, <items_prefs
mitems_hi:      .byte >items_picture, >items_brush, >items_mode, >items_anim, >items_color, >items_effect, >items_prefs

;=======================================================================================
; Item strings. s_color_mode lives resident (the title status line defaults to it);
; items_mode references it through main.lbl.
;=======================================================================================
s_load:         .text "Load...", 0
s_save:         .text "Save...", 0
s_import_iff:   .text "Import IFF...", 0
s_export_iff:   .text "Export IFF...", 0
s_delete:       .text "Delete...", 0
s_print:        .text "Print...", 0
s_flip:         .text "Flip", 0
s_spare:        .text "Spare", 0
s_page_size:    .text "Page Size...", 0
s_show_page:    .text "Show Page", 0
s_screen_fmt:   .text "Screen Format...", 0
s_about:        .text "About...", 0
s_quit:         .text "Quit", 0

s_restore:      .text "Restore", 0
s_size:         .text "Size", 0
s_edge:         .text "Edge", 0
s_rotate:       .text "Rotate", 0
s_bend:         .text "Bend", 0
s_handle:       .text "Handle", 0

; All Mode names (matte/color/replc/smear/shade/cycle/blend/smooth/mix) live
; resident for the title status line; referenced via main.lbl.
; HBrite removed: it is the Amiga Extra-Half-Brite hardware trick (32+32 colour
; registers) and does not exist on the MEGA65. The manual itself greys it out on
; machines without the hardware.

s_animbrush:    .text "AnimBrush", 0
s_move:         .text "Move...", 0
s_frames:       .text "Frames", 0
s_control:     .text "Control", 0
s_method:       .text "Method", 0

s_ranges:       .text "Ranges...", 0
s_palette:      .text "Palette", 0
s_color_set:    .text "Color Set", 0
s_bg_to_fg:     .text "BG to FG", 0
s_bg_swap_fg:   .text "BG swap FG", 0
s_remap:        .text "Remap", 0
s_recompute:    .text "Recompute", 0
s_brush_item:   .text "Brush", 0

s_stencil:      .text "Stencil", 0
s_lighttable:   .text "LightTable", 0
s_background:   .text "Background", 0
s_antialias:    .text "AntiAlias", 0
s_process:      .text "Process", 0
s_translucency: .text "Translucency", 0
s_perspective:  .text "Perspective", 0

s_coords:       .text "Coords", 0
s_fastfb:       .text "Fast FB", 0
s_multicycle:   .text "MultiCycle", 0
s_be_square:    .text "Be Square", 0
s_workbench:    .text "Workbench", 0
s_exclbrush:    .text "ExclBrush", 0
s_autotransp:   .text "AutoTransp", 0
s_no_icons:     .text "No Icons", 0
s_autogrid:     .text "AutoGrid", 0
s_originul:     .text "OriginUL", 0
s_fastadjust:   .text "FastAdjust", 0

; Item record = strlo, strhi, cmd (3 bytes each).
items_picture:
        .byte <s_load, >s_load, CMD_LOAD
        .byte <s_save, >s_save, CMD_SAVE
        .byte <s_import_iff, >s_import_iff, CMD_IMPORT_IFF
        .byte <s_export_iff, >s_export_iff, CMD_EXPORT_IFF
        .byte <s_delete, >s_delete, CMD_DELETE
        .byte <s_print, >s_print, CMD_NOTIMPL
        .byte <s_flip, >s_flip, CMD_FLIP
        .byte <s_spare, >s_spare, CMD_NOTIMPL
        .byte <s_page_size, >s_page_size, CMD_NOTIMPL
        .byte <s_show_page, >s_show_page, CMD_NOTIMPL
        .byte <s_screen_fmt, >s_screen_fmt, CMD_NOTIMPL
        .byte <s_about, >s_about, CMD_ABOUT
        .byte <s_quit, >s_quit, CMD_QUIT
items_brush:
        .byte <s_load, >s_load, CMD_NOTIMPL
        .byte <s_save, >s_save, CMD_NOTIMPL
        .byte <s_restore, >s_restore, CMD_NOTIMPL
        .byte <s_spare, >s_spare, CMD_NOTIMPL
        .byte <s_size, >s_size, CMD_NOTIMPL
        .byte <s_flip, >s_flip, CMD_NOTIMPL
        .byte <s_edge, >s_edge, CMD_NOTIMPL
        .byte <s_rotate, >s_rotate, CMD_NOTIMPL
        .byte <s_bend, >s_bend, CMD_NOTIMPL
        .byte <s_handle, >s_handle, CMD_NOTIMPL
items_mode:
        .byte <s_matte, >s_matte, CMD_MODE_MATTE
        .byte <s_color_mode, >s_color_mode, CMD_MODE_COLOR
        .byte <s_replc, >s_replc, CMD_MODE_REPLC
        .byte <s_smear, >s_smear, CMD_MODE_SMEAR
        .byte <s_shade, >s_shade, CMD_MODE_SHADE
        .byte <s_blend, >s_blend, CMD_MODE_BLEND
        .byte <s_cycle, >s_cycle, CMD_MODE_CYCLE
        .byte <s_smooth, >s_smooth, CMD_MODE_SMOOTH
        .byte <s_mix, >s_mix, CMD_MODE_MIX
items_anim:
        .byte <s_animbrush, >s_animbrush, CMD_NOTIMPL
        .byte <s_load, >s_load, CMD_NOTIMPL
        .byte <s_save, >s_save, CMD_NOTIMPL
        .byte <s_move, >s_move, CMD_NOTIMPL
        .byte <s_frames, >s_frames, CMD_NOTIMPL
        .byte <s_control, >s_control, CMD_NOTIMPL
        .byte <s_method, >s_method, CMD_NOTIMPL
items_color:
        .byte <s_ranges, >s_ranges, CMD_RANGES
        .byte <s_cycle, >s_cycle, CMD_NOTIMPL
        .byte <s_palette, >s_palette, CMD_NOTIMPL
        .byte <s_color_set, >s_color_set, CMD_NOTIMPL
        .byte <s_bg_to_fg, >s_bg_to_fg, CMD_NOTIMPL
        .byte <s_bg_swap_fg, >s_bg_swap_fg, CMD_NOTIMPL
        .byte <s_remap, >s_remap, CMD_NOTIMPL
        .byte <s_recompute, >s_recompute, CMD_NOTIMPL
        .byte <s_brush_item, >s_brush_item, CMD_NOTIMPL
items_effect:
        .byte <s_stencil, >s_stencil, CMD_NOTIMPL
        .byte <s_lighttable, >s_lighttable, CMD_NOTIMPL
        .byte <s_background, >s_background, CMD_NOTIMPL
        .byte <s_antialias, >s_antialias, CMD_NOTIMPL
        .byte <s_process, >s_process, CMD_NOTIMPL
        .byte <s_translucency, >s_translucency, CMD_NOTIMPL
        .byte <s_perspective, >s_perspective, CMD_NOTIMPL
items_prefs:
        .byte <s_coords, >s_coords, CMD_NOTIMPL
        .byte <s_fastfb, >s_fastfb, CMD_NOTIMPL
        .byte <s_multicycle, >s_multicycle, CMD_NOTIMPL
        .byte <s_be_square, >s_be_square, CMD_NOTIMPL
        .byte <s_workbench, >s_workbench, CMD_NOTIMPL
        .byte <s_exclbrush, >s_exclbrush, CMD_NOTIMPL
        .byte <s_autotransp, >s_autotransp, CMD_NOTIMPL
        .byte <s_no_icons, >s_no_icons, CMD_NOTIMPL
        .byte <s_autogrid, >s_autogrid, CMD_NOTIMPL
        .byte <s_originul, >s_originul, CMD_NOTIMPL
        .byte <s_fastadjust, >s_fastadjust, CMD_NOTIMPL

;=======================================================================================
; menu_open - mu_idx = menu index. Save-under, draw, modal select, restore.
; Returns A = mu_cmd = chosen command.
;=======================================================================================
menu_open:
        lda #0
        sta clip_enable         ; menus draw full-screen, never clipped to the canvas
        ldx mu_idx
        lda mpanel_x_lo,x
        sta mu_px
        lda mpanel_x_hi,x
        sta mu_px+1
        lda mpanel_w,x
        sta mu_pw
        lda mitemcount,x
        sta mu_ic

        ; panel height = items*8 + 2 (top+bottom bevel)
        lda mu_ic
        asl
        asl
        asl
        clc
        adc #2
        sta mu_ph

        jsr menu_set_panel_rect
        jsr modal_save_under

        lda #MENU_PANEL_BG
        sta modal_face_col
        lda #BTN_LIGHT
        sta modal_light_col
        lda #BTN_DARK
        sta modal_dark_col
        jsr modal_bevel_box

        lda #$FF
        sta mu_hi
        jsr menu_draw_items

_mo_loop:
        jsr mouse_poll
        jsr pointer_position
        jsr wait_raster
        jsr menu_hit_item       ; A = item under cursor or $FF
        cmp mu_hi
        beq _mo_nohi
        jsr menu_update_highlight
_mo_nohi:
        lda mouse_left_click
        beq _mo_loop

        jsr menu_hit_item
        cmp #$FF
        bne _mo_sel
        lda #CMD_NONE
        sta mu_cmd
        bra _mo_close
_mo_sel:
        jsr menu_set_rec        ; A = item index -> MU_REC
        ldy #2
        lda (MU_REC),y
        sta mu_cmd
_mo_close:
        jsr menu_set_panel_rect
        jsr modal_restore_under ; restore the stashed cells
        ; Consume the closing click completely: wait for the left button to be released
        ; so the same press doesn't bleed through to the paint tools (which draw on the
        ; held button), then let the next main-loop mouse_poll start from a clean edge.
        jsr modal_wait_left_release
        lda mu_cmd
        rts

;=======================================================================================
; menu_hit_item - return (in A) the item index under the mouse, or $FF if outside.
;=======================================================================================
menu_hit_item:
        lda mouse_x
        sec
        sbc mu_px
        sta mo_tmp
        lda mouse_x+1
        sbc mu_px+1
        bcc _mhi_none
        bne _mhi_none
        lda mo_tmp
        cmp mu_pw
        bcs _mhi_none
        lda mouse_y
        sec
        sbc #(TITLEBAR_H+1)     ; first item row starts just inside the top bevel
        bcc _mhi_none
        lsr
        lsr
        lsr                     ; / 8
        cmp mu_ic
        bcs _mhi_none
        rts
_mhi_none:
        lda #$FF
        rts

;=======================================================================================
; menu_update_highlight - A = new highlighted item, or $FF for none.
; Redraw only the old and new rows so menu hover does not repaint the whole panel.
;=======================================================================================
menu_update_highlight:
        sta mu_newhi
        lda mu_hi
        cmp #$FF
        beq _muh_set_new
        sta mu_di               ; old highlighted row: repaint it grey
        lda mu_newhi
        sta mu_hi
        jsr menu_draw_item_row
        bra _muh_draw_new
_muh_set_new:
        lda mu_newhi
        sta mu_hi
_muh_draw_new:
        lda mu_hi
        cmp #$FF
        beq _muh_done
        sta mu_di               ; new highlighted row: repaint it highlighted
        jsr menu_draw_item_row
_muh_done:
        rts

;=======================================================================================
; menu_draw_items - draw every item row (highlighting item == mu_hi).
;=======================================================================================
menu_draw_items:
        lda #0
        sta mu_di
_mdi_loop:
        jsr menu_draw_item_row
        inc mu_di
        lda mu_di
        cmp mu_ic
        bne _mdi_loop
        rts

;=======================================================================================
; menu_draw_item_row - draw row mu_di, highlighting it if mu_di == mu_hi.
;=======================================================================================
menu_draw_item_row:
        lda mu_di
        asl
        asl
        asl                     ; di * 8
        clc
        adc #(TITLEBAR_H+1)
        sta modal_y             ; row pixel y

        lda mu_px
        clc
        adc #1
        sta modal_x             ; inside left bevel
        lda mu_px+1
        adc #0
        sta modal_x+1
        lda mu_pw
        sec
        sbc #2
        sta modal_w
        lda #0
        sta modal_w+1
        lda #MENU_ITEM_H
        sta modal_h

        lda mu_di
        cmp mu_hi
        bne _mdr_grey
        lda #MENU_HILITE_BG
        bra _mdr_setcol
_mdr_grey:
        lda #MENU_PANEL_BG
_mdr_setcol:
        sta modal_col
        jsr modal_rect

        lda mu_di
        jsr menu_set_rec
        ldy #0
        lda (MU_REC),y
        sta $FA
        ldy #1
        lda (MU_REC),y
        sta $FB
        lda mu_px
        clc
        adc #3
        sta modal_text_x
        lda mu_px+1
        adc #0
        sta modal_text_x+1
        lda modal_y
        sta modal_text_y
        lda #MENU_TEXT_COL
        sta modal_text_col
        jsr modal_draw_text_zp
        rts

;=======================================================================================
; menu_set_panel_rect - set modal_x/y/w/h to the open drop-down rectangle.
;=======================================================================================
menu_set_panel_rect:
        lda mu_px
        sta modal_x
        lda mu_px+1
        sta modal_x+1
        lda #TITLEBAR_H
        sta modal_y
        lda mu_pw
        sta modal_w
        lda #0
        sta modal_w+1
        lda mu_ph
        sta modal_h
        rts

;=======================================================================================
; menu_set_rec - A = item index -> MU_REC = mitems[mu_idx] + index*3
;=======================================================================================
menu_set_rec:
        sta mo_tmp              ; index
        asl                     ; *2
        clc
        adc mo_tmp              ; *3
        ldx mu_idx
        clc
        adc mitems_lo,x
        sta MU_REC
        lda #0
        adc mitems_hi,x
        sta MU_REC+1
        rts

;=======================================================================================
; Overlay-local state (reset on every load - the menu has no cross-open state).
;=======================================================================================
mu_px:       .word 0
mu_pw:       .byte 0
mu_ic:       .byte 0
mu_ph:       .byte 0
mu_hi:       .byte 0
mu_newhi:    .byte 0
mu_di:       .byte 0
mo_tmp:      .byte 0

        .cerror * > OVR_WINDOW_ADDR + OVR_WINDOW_SIZE, "menu overlay exceeds OVR_WINDOW_SIZE"
        .fill OVR_WINDOW_ADDR + OVR_WINDOW_SIZE - *, 0
