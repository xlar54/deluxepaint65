;=======================================================================================
; paint/menu.asm - DeluxePaint IV style pull-down menus (resident dispatcher/data).
;
; A persistent menu bar lives in the title strip (top TITLEBAR_H pixels). Left-clicking
; a menu title opens a drop-down panel below it:
;   1) the cells under the panel are stashed to Attic RAM (save-under),
;   2) a beveled grey panel (white top/left, black bottom/right - same look as the tool
;      buttons) is drawn with the boot-loaded Attic UI font,
;   3) a small modal loop highlights the item under the cursor; the next left click picks
;      an item (or dismisses if outside), then the save-under is restored,
;   4) the chosen command id is dispatched.
;
; The shared panel chrome/save-under/text release helpers live in paint/modal.asm so
; future menu/requester overlays can use the same descriptor and drawing contract.
;
; Adding a menu = adding a row to the bar tables + an item table below. No new code.
;
; NOTE: the right mouse button is the BG-colour / fill-toggle button in this clone, so
; menus are opened with a LEFT click on the bar (not the Amiga "hold menu button" model).
;=======================================================================================

MENU_COUNT      = 7
MENU_ITEM_H     = 8             ; one char cell per item
MENU_PANEL_BG   = 12            ; light grey panel face
MENU_HILITE_BG  = 14            ; light blue highlight bar
MENU_TEXT_COL   = 0             ; black text
TITLE_MODE_X    = 122           ; "DeluxePaint65" plus a small gap

; Command ids (returned by a menu pick, executed by menu_dispatch).
CMD_NONE        = 0
CMD_ABOUT       = 1
CMD_LOAD        = 2
CMD_SAVE        = 3
CMD_DELETE      = 4
CMD_QUIT        = 5
CMD_FLIP        = 6
CMD_NOTIMPL     = 7

MU_REC          = $F8           ; ZP pointer to the current item record (free: PTR=$FC, font=$F4, str=$FA)

;=======================================================================================
; Menu bar tables (parallel arrays, indexed 0..MENU_COUNT-1).
; The visible menu titles are documented in the DeluxePaint IV manual:
; Picture, Brush, Mode, Anim, Color, Effect, Prefs.
;=======================================================================================
mbar_x_lo:      .byte <2, <62, <106, <142, <178, <222, <274
mbar_x_hi:      .byte >2, >62, >106, >142, >178, >222, >274
mbar_w:         .byte 58, 42, 34, 34, 42, 50, 42

; Drop-down panels can be wider than the title and right-edge menus are pulled left.
mpanel_x_lo:    .byte <2, <62, <106, <142, <178, <208, <224
mpanel_x_hi:    .byte >2, >62, >106, >142, >178, >208, >224
mpanel_w:       .byte 136, 80, 72, 80, 96, 112, 96

mtitle_lo:      .byte <s_picture_t, <s_brush_t, <s_mode_t, <s_anim_t, <s_color_t, <s_effect_t, <s_prefs_t
mtitle_hi:      .byte >s_picture_t, >s_brush_t, >s_mode_t, >s_anim_t, >s_color_t, >s_effect_t, >s_prefs_t
mitemcount:     .byte 11, 10, 10, 7, 9, 7, 11
mitems_lo:      .byte <items_picture, <items_brush, <items_mode, <items_anim, <items_color, <items_effect, <items_prefs
mitems_hi:      .byte >items_picture, >items_brush, >items_mode, >items_anim, >items_color, >items_effect, >items_prefs

s_brand:        .text "DeluxePaint65", 0
s_picture_t:    .text "Picture", 0
s_brush_t:      .text "Brush", 0
s_mode_t:       .text "Mode", 0
s_anim_t:       .text "Anim", 0
s_color_t:      .text "Color", 0
s_effect_t:     .text "Effect", 0
s_prefs_t:      .text "Prefs", 0

s_load:         .text "Load...", 0
s_save:         .text "Save...", 0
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

s_matte:        .text "Matte", 0
s_color_mode:   .text "Color", 0
s_file_saved:   .text "Saved", 0
s_file_loaded:  .text "Loaded", 0
s_file_deleted: .text "Deleted", 0
s_file_save_failed: .text "Save failed", 0
s_file_load_failed: .text "Load failed", 0
s_file_delete_failed: .text "Delete failed", 0
s_picture_flipped: .text "Flipped", 0
s_replc:        .text "Replc", 0
s_smear:        .text "Smear", 0
s_shade:        .text "Shade", 0
s_blend:        .text "Blend", 0
s_cycle:        .text "Cycle", 0
s_smooth:       .text "Smooth", 0
s_mix:          .text "Mix", 0
s_hbrite:       .text "HBrite", 0

s_animbrush:    .text "AnimBrush", 0
s_move:         .text "Move...", 0
s_frames:       .text "Frames", 0
s_control:      .text "Control", 0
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
        .byte <s_matte, >s_matte, CMD_NOTIMPL
        .byte <s_color_mode, >s_color_mode, CMD_NOTIMPL
        .byte <s_replc, >s_replc, CMD_NOTIMPL
        .byte <s_smear, >s_smear, CMD_NOTIMPL
        .byte <s_shade, >s_shade, CMD_NOTIMPL
        .byte <s_blend, >s_blend, CMD_NOTIMPL
        .byte <s_cycle, >s_cycle, CMD_NOTIMPL
        .byte <s_smooth, >s_smooth, CMD_NOTIMPL
        .byte <s_mix, >s_mix, CMD_NOTIMPL
        .byte <s_hbrite, >s_hbrite, CMD_NOTIMPL
items_anim:
        .byte <s_animbrush, >s_animbrush, CMD_NOTIMPL
        .byte <s_load, >s_load, CMD_NOTIMPL
        .byte <s_save, >s_save, CMD_NOTIMPL
        .byte <s_move, >s_move, CMD_NOTIMPL
        .byte <s_frames, >s_frames, CMD_NOTIMPL
        .byte <s_control, >s_control, CMD_NOTIMPL
        .byte <s_method, >s_method, CMD_NOTIMPL
items_color:
        .byte <s_ranges, >s_ranges, CMD_NOTIMPL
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
; Menu bar hover behaviour:
;   - Off the bar  -> the strip shows the program name + current painting mode (mode 0).
;   - Over the bar -> the strip shows the clickable menu titles (mode 1).
; menu_bar_update flips between them (redrawing only on a change) and is called once per
; frame from the main loop. While a menu is open its own modal loop runs, so the bar is
; left in menu mode until that returns and the cursor leaves the strip.
;=======================================================================================
menu_bar_update:
        lda mouse_y
        cmp #TITLEBAR_H
        bcc _mbu_over           ; y < TITLEBAR_H -> cursor is on the bar
        lda menu_bar_mode       ; off the bar: want the program name
        beq _mbu_done           ; already showing it
        lda #0
        sta menu_bar_mode
        jmp menu_bar_show_title
_mbu_over:
        lda menu_bar_mode       ; on the bar: want the menu titles
        bne _mbu_done           ; already showing them
        lda #1
        sta menu_bar_mode
        jmp menu_bar_show_menus
_mbu_done:
        rts

;--- fill the title strip with the bar colour ---
menu_bar_fill:
        lda #0
        sta modal_x
        sta modal_x+1
        sta modal_y
        lda #<SCREEN_W
        sta modal_w
        lda #>SCREEN_W
        sta modal_w+1
        lda #TITLEBAR_H
        sta modal_h
        lda #TITLEBAR_COL
        sta modal_col
        jmp modal_rect

;--- show the program name (default state) ---
menu_bar_show_title:
        jsr menu_bar_fill
        lda #<s_brand
        sta $FA
        lda #>s_brand
        sta $FB
        lda #2
        sta modal_text_x
        lda #0
        sta modal_text_x+1
        lda #1
        sta modal_text_y
        lda #MENU_TEXT_COL
        sta modal_text_col
        jsr modal_draw_text_zp

menu_bar_draw_title_status:
        lda title_mode_lo
        sta $FA
        lda title_mode_hi
        sta $FB
        lda #<TITLE_MODE_X
        sta modal_text_x
        lda #>TITLE_MODE_X
        sta modal_text_x+1
        lda #1
        sta modal_text_y
        lda #MENU_TEXT_COL
        sta modal_text_col
        jmp modal_draw_text_zp

;--- show the clickable menu titles (hover / menu-open state) ---
menu_bar_show_menus:
        jsr menu_bar_fill
        ; fall through to menu_bar_draw

;=======================================================================================
; menu_bar_draw - draw the menu titles into the (already grey-filled) title strip.
;=======================================================================================
menu_bar_draw:
        ldx #0
_mbd_loop:
        stx mu_idx
        lda mtitle_lo,x
        sta $FA
        lda mtitle_hi,x
        sta $FB
        lda mbar_x_lo,x
        sta modal_text_x
        lda mbar_x_hi,x
        sta modal_text_x+1
        lda #1                  ; one pixel down inside the 10px bar
        sta modal_text_y
        lda #MENU_TEXT_COL
        sta modal_text_col
        jsr modal_draw_text_zp
        ldx mu_idx
        inx
        cpx #MENU_COUNT
        bne _mbd_loop
        rts

;=======================================================================================
; menu_bar_click - a left click landed in the title strip (y < TITLEBAR_H).
; If it hit a menu title, open that menu modally and dispatch the result.
;=======================================================================================
menu_bar_click:
        ldx #0
_mbc_loop:
        lda mouse_x
        sec
        sbc mbar_x_lo,x
        sta mu_tmp
        lda mouse_x+1
        sbc mbar_x_hi,x
        bcc _mbc_next           ; mouse_x < title x
        bne _mbc_next           ; title widths are < 256 pixels
        lda mu_tmp
        cmp mbar_w,x
        bcc _mbc_hit            ; (mouse_x - title x) < title width
_mbc_next:
        inx
        cpx #MENU_COUNT
        bne _mbc_loop
_mbc_done:
        rts
_mbc_hit:
        txa
        jsr menu_open           ; A = menu index -> A = chosen command
        jmp menu_dispatch

;=======================================================================================
; menu_open - A = menu index. Save-under, draw, modal select, restore. Returns A = command.
;=======================================================================================
menu_open:
        sta mu_idx
        lda #0
        sta clip_enable         ; menus draw full-screen, never clipped to the canvas
        lda mu_idx
        tax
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
        sta mu_tmp
        lda mouse_x+1
        sbc mu_px+1
        bcc _mhi_none
        bne _mhi_none
        lda mu_tmp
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
        bne _mdi_grey
        lda #MENU_HILITE_BG
        bra _mdi_setcol
_mdi_grey:
        lda #MENU_PANEL_BG
_mdi_setcol:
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
; menu_set_panel_rect - restore modal_x/y/w/h to the open drop-down rectangle.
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
        sta mu_tmp              ; index
        asl                     ; *2
        clc
        adc mu_tmp              ; *3
        ldx mu_idx
        clc
        adc mitems_lo,x
        sta MU_REC
        lda #0
        adc mitems_hi,x
        sta MU_REC+1
        rts

;=======================================================================================
; menu_shortcut_update - DPaint keyboard menu shortcuts that are resident today.
; '?' / Ctrl-A opens About/memory; 'Q' opens the Quit requester.
; Do not steal printable shortcuts while the text tool is actively entering text.
;=======================================================================================
menu_shortcut_update:
        lda KEY_ASCII
        cmp #$3F                ; '?'
        beq _msu_question
        cmp #$01                ; Ctrl-A
        beq _msu_about_open
        cmp #$51                ; 'Q' = Picture>Quit keyboard equivalent
        beq _msu_quit_key
        rts
_msu_question:
        lda cur_tool
        cmp #TOOL_TEXT
        bne _msu_about_open
        lda tx_active
        beq _msu_about_open
        rts
_msu_about_open:
        lda #0
        sta KEY_ASCII
        jsr tool_cancel_edit
        jmp ovr_about_invoke
_msu_quit_key:
        lda cur_tool
        cmp #TOOL_TEXT
        bne _msu_quit_open
        lda tx_active
        beq _msu_quit_open
        rts
_msu_quit_open:
        lda #0
        sta KEY_ASCII
        jsr tool_cancel_edit
        jmp menu_quit_request

;=======================================================================================
; menu_dispatch - A = command id -> run the action.
;=======================================================================================
menu_dispatch:
        cmp #CMD_ABOUT
        bne _md_chk_quit
        jsr ovr_about_invoke
        rts
_md_chk_quit:
        cmp #CMD_QUIT
        bne _md_chk_load
        jmp menu_quit_request
_md_chk_load:
        cmp #CMD_LOAD
        bne _md_chk_save
        lda #FILE_REQ_MODE_LOAD
        sta file_req_mode
        jsr ovr_file_invoke
        lda file_req_result
        beq _md_done
        cmp #FILE_REQ_RESULT_OK
        bne _md_load_fail
        lda #<s_file_loaded
        ldx #>s_file_loaded
        jmp menu_set_title_status
_md_load_fail:
        lda #<s_file_load_failed
        ldx #>s_file_load_failed
        jmp menu_set_title_status
_md_chk_save:
        cmp #CMD_SAVE
        bne _md_chk_delete
        lda #FILE_REQ_MODE_SAVE
        sta file_req_mode
        jsr ovr_file_invoke
        lda file_req_result
        beq _md_done
        cmp #FILE_REQ_RESULT_OK
        bne _md_save_fail
        lda #<s_file_saved
        ldx #>s_file_saved
        jmp menu_set_title_status
_md_save_fail:
        lda #<s_file_save_failed
        ldx #>s_file_save_failed
        jmp menu_set_title_status
_md_chk_delete:
        cmp #CMD_DELETE
        bne _md_chk_flip
        lda #FILE_REQ_MODE_DELETE
        sta file_req_mode
        jsr ovr_file_invoke
        lda file_req_result
        beq _md_done
        cmp #FILE_REQ_RESULT_OK
        bne _md_delete_fail
        lda #<s_file_deleted
        ldx #>s_file_deleted
        jmp menu_set_title_status
_md_delete_fail:
        lda #<s_file_delete_failed
        ldx #>s_file_delete_failed
        jmp menu_set_title_status
_md_chk_flip:
        cmp #CMD_FLIP
        bne _md_chk_notimpl
        jsr ovr_flip_invoke
        lda flip_req_result
        cmp #FLIP_REQ_RESULT_OK
        bne _md_done
        lda #<s_picture_flipped
        ldx #>s_picture_flipped
        jmp menu_set_title_status
_md_chk_notimpl:
        cmp #CMD_NOTIMPL
        bne _md_done
        jmp ovr_notimpl_invoke
_md_done:
        rts

menu_quit_request:
        jsr ovr_quit_invoke
        lda quit_req_result
        cmp #QUIT_REQ_RESULT_QUIT
        beq _mqr_quit
        cmp #QUIT_REQ_RESULT_SAVE
        beq _mqr_save
        rts
_mqr_save:
        lda #FILE_REQ_MODE_SAVE
        sta file_req_mode
        jsr ovr_file_invoke
        lda file_req_result
        cmp #FILE_REQ_RESULT_OK
        bne _mqr_save_fail
_mqr_quit:
        lda #1
        sta quit_requested
        rts
_mqr_save_fail:
        lda #<s_file_save_failed
        ldx #>s_file_save_failed
        jmp menu_set_title_status

menu_set_title_status:
        sta title_mode_lo
        stx title_mode_hi
        lda #0
        sta menu_bar_mode
        jmp menu_bar_show_title

menu_update_title_status:
        sta title_mode_lo
        stx title_mode_hi
        lda menu_bar_mode
        beq _muts_partial
        lda #0
        sta menu_bar_mode
        jmp menu_bar_show_title
_muts_partial:
        lda #<TITLE_MODE_X
        sta modal_x
        lda #>TITLE_MODE_X
        sta modal_x+1
        lda #0
        sta modal_y
        lda #<(SCREEN_W - TITLE_MODE_X)
        sta modal_w
        lda #>(SCREEN_W - TITLE_MODE_X)
        sta modal_w+1
        lda #TITLEBAR_H
        sta modal_h
        lda #TITLEBAR_COL
        sta modal_col
        jsr modal_rect
        jmp menu_bar_draw_title_status

;=======================================================================================
; State
;=======================================================================================
menu_bar_mode: .byte 0          ; 0 = title/status shown, 1 = menu titles shown
title_mode_lo: .byte <s_color_mode
title_mode_hi: .byte >s_color_mode
mu_idx:      .byte 0
mu_px:       .word 0
mu_pw:       .byte 0
mu_ic:       .byte 0
mu_ph:       .byte 0
mu_hi:       .byte 0
mu_newhi:    .byte 0
mu_di:       .byte 0
mu_cmd:      .byte 0
mu_tmp:      .byte 0
