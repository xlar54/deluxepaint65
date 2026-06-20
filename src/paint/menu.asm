;=======================================================================================
; paint/menu.asm - menu bar + command dispatch (RESIDENT side of the menu system).
;
; A persistent menu bar lives in the title strip (top TITLEBAR_H pixels): per-frame it
; hover-swaps between the program name/status and the clickable menu titles. Left-
; clicking a title invokes the ovr-menu overlay ($A000 modal window), which owns the
; drop-down panel: geometry/item tables, item strings, and the modal highlight/select
; loop (see src/overlays/ovr-menu.asm). It returns A = CMD_* which menu_dispatch runs
; here - AFTER the overlay has returned, so command handlers are free to invoke other
; modal overlays (file/flip/quit/...) in the same window.
;
; Contract with the overlay: mu_idx in, mu_cmd/A out. The MENU_*/CMD_*/MU_REC equates
; below are exported via target/main.lbl and shared by the overlay.
;
; NOTE: the right mouse button is the BG-colour / fill-toggle button in this clone, so
; menus are opened with a LEFT click on the bar (not the Amiga "hold menu button" model).
;=======================================================================================

MENU_COUNT      = 7
MENU_ITEM_H     = 8             ; one char cell per item
MENU_PANEL_BG   = BTN_FACE      ; grey panel face (reserved UI palette)
MENU_HILITE_BG  = UI_HILITE     ; light blue highlight bar
MENU_TEXT_COL   = ICON_COL      ; black text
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
CMD_MODE_MATTE  = 8
CMD_MODE_COLOR  = 9
CMD_MODE_REPLC  = 10
CMD_MODE_SMEAR  = 11
CMD_MODE_SHADE  = 12
CMD_MODE_CYCLE  = 13
CMD_RANGES      = 14
CMD_MODE_BLEND  = 15
CMD_MODE_SMOOTH = 16
CMD_MODE_MIX    = 17
CMD_SPARE       = 18
CMD_PALETTE     = 19

MU_REC          = $F8           ; ZP pointer to the current item record (free: PTR=$FC, font=$F4, str=$FA)

;=======================================================================================
; Menu bar tables (parallel arrays, indexed 0..MENU_COUNT-1).
; The visible menu titles are documented in the DeluxePaint IV manual:
; Picture, Brush, Mode, Anim, Color, Effect, Prefs.
;=======================================================================================
mbar_x_lo:      .byte <2, <62, <106, <142, <178, <222, <274
mbar_x_hi:      .byte >2, >62, >106, >142, >178, >222, >274
mbar_w:         .byte 58, 42, 34, 34, 42, 50, 42

mtitle_lo:      .byte <s_picture_t, <s_brush_t, <s_mode_t, <s_anim_t, <s_color_t, <s_effect_t, <s_prefs_t
mtitle_hi:      .byte >s_picture_t, >s_brush_t, >s_mode_t, >s_anim_t, >s_color_t, >s_effect_t, >s_prefs_t
; Panel geometry, item tables, and item strings live in src/overlays/ovr-menu.asm.

s_brand:        .text "DeluxePaint65", 0
s_picture_t:    .text "Picture", 0
s_brush_t:      .text "Brush", 0
s_mode_t:       .text "Mode", 0
s_anim_t:       .text "Anim", 0
s_color_t:      .text "Color", 0
s_effect_t:     .text "Effect", 0
s_prefs_t:      .text "Prefs", 0

; Status strings referenced by the resident dispatcher / title status line.
; (s_color_mode is also referenced by the overlay's Mode item table via main.lbl.)
s_color_mode:   .text "Color", 0
s_matte:        .text "Matte", 0
s_replc:        .text "Replc", 0
s_smear:        .text "Smear", 0
s_shade:        .text "Shade", 0
s_cycle:        .text "Cycle", 0
s_blend:        .text "Blend", 0
s_smooth:       .text "Smooth", 0
s_mix:          .text "Mix", 0
s_file_saved:   .text "Saved", 0
s_file_loaded:  .text "Loaded", 0
s_file_deleted: .text "Deleted", 0
s_file_save_failed: .text "Save failed", 0
s_file_load_failed: .text "Load failed", 0
s_file_delete_failed: .text "Delete failed", 0
s_picture_flipped: .text "Flipped", 0

;=======================================================================================
; Menu bar hover behaviour:
;   - Off the bar  -> the strip shows the program name + current painting mode (mode 0).
;   - Over the bar -> the strip shows the clickable menu titles (mode 1).
; menu_bar_update flips between them (redrawing only on a change) and is called once per
; frame from the main loop. While a menu is open its own modal loop runs, so the bar is
; left in menu mode until that returns and the cursor leaves the strip.
;=======================================================================================
menu_bar_update:
        lda bar_hidden          ; hidden bar: no hover swap (F9 / top-edge
        beq +                   ; right-click bring it back)
        rts
+       lda mouse_y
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
        lda bar_hidden          ; status setters must not paint over the page
        beq +
        rts
+       jsr menu_bar_fill
        lda #<s_brand
        sta $FA
        lda #>s_brand
        sta $FB
        lda #2
        sta modal_text_x
        lda #0
        sta modal_text_x+1
        lda #0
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
        lda #0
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
        lda #0                  ; 8px font fills the 8px bar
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
        stx mu_idx              ; menu index for the overlay (A is clobbered by the DMA)
        jsr ovr_menu_invoke     ; ovr-menu modal loop -> A = chosen command
        jmp menu_dispatch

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
        cmp #$F1                ; F1 = Mode>Matte (manual keyboard equivalent)
        beq _msu_matte
        cmp #$F2                ; F2 = Mode>Color
        beq _msu_color
        cmp #$F3                ; F3 = Mode>Replc
        beq _msu_replc
        cmp #$F4                ; F4 = Mode>Smear
        beq _msu_smear
        cmp #$F5                ; F5 = Mode>Shade
        beq _msu_shade
        cmp #$F6                ; F6 = Mode>Blend
        beq _msu_blend
        cmp #$F7                ; F7 = Mode>Cycle
        beq _msu_cycle
        cmp #$F8                ; F8 = Mode>Smooth
        beq _msu_smooth
        cmp #$F9                ; F9 = Menu Bar on/off (manual Appendix B; Mix is
        beq _msu_bar            ; menu-only - the original gave it no key)
        cmp #$FA                ; F10 = Toolbox & Menu Bar on/off (the MEGA65 has
        beq _msu_panels         ; no separate Shift-F10; F10 already hides all)
        cmp #$4A                ; 'J' = Picture>Spare>Swap ("jump" to the spare page)
        beq _msu_swap
        cmp #$6A                ; 'j'
        beq _msu_swap
        cmp #$0A                ; Ctrl-J = Copy to Spare
        beq _msu_copyspare
        rts

_msu_swap:
        lda cur_tool            ; while typing text, 'j' is a character, not a swap
        cmp #TOOL_TEXT
        bne _msu_swap_go
        lda tx_active
        bne _msu_key_rts
_msu_swap_go:
        lda #0
        sta KEY_ASCII
        jmp spare_swap
_msu_copyspare:
        lda cur_tool
        cmp #TOOL_TEXT
        bne _msu_copyspare_go
        lda tx_active
        bne _msu_key_rts
_msu_copyspare_go:
        lda #0
        sta KEY_ASCII
        jmp spare_copy_to_spare
_msu_key_rts:
        rts
_msu_bar:
        lda #0
        sta KEY_ASCII
        jmp panel_bar_toggle
_msu_panels:
        lda #0
        sta KEY_ASCII
        jmp panel_all_toggle
_msu_blend:
        lda #0
        sta KEY_ASCII
        jmp menu_set_mode_blend
_msu_smooth:
        lda #0
        sta KEY_ASCII
        jmp menu_set_mode_smooth

_msu_shade:
        lda #0
        sta KEY_ASCII
        jmp menu_set_mode_shade
_msu_cycle:
        lda #0
        sta KEY_ASCII
        jmp menu_set_mode_cycle
_msu_replc:
        lda #0
        sta KEY_ASCII
        jmp menu_set_mode_replc
_msu_smear:
        lda #0
        sta KEY_ASCII
        jmp menu_set_mode_smear
_msu_matte:
        lda #0
        sta KEY_ASCII
        jmp menu_set_mode_matte
_msu_color:
        lda #0
        sta KEY_ASCII
        jmp menu_set_mode_color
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
        jsr ovr_iff_invoke
        lda file_req_result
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
        jsr ovr_iff_invoke
        lda file_req_result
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
        bne _md_chk_spare
        jsr ovr_flip_invoke
        lda flip_req_result
        cmp #FLIP_REQ_RESULT_OK
        bne _md_done
        lda #<s_picture_flipped
        ldx #>s_picture_flipped
        jmp menu_set_title_status
_md_chk_spare:
        cmp #CMD_SPARE
        bne _md_chk_palette
        jmp ovr_spare_invoke
_md_chk_palette:
        cmp #CMD_PALETTE
        bne _md_chk_notimpl
        jmp ovr_palette_invoke
_md_chk_notimpl:
        cmp #CMD_NOTIMPL
        bne _md_chk_matte
        jmp ovr_notimpl_invoke
_md_chk_matte:
        cmp #CMD_MODE_MATTE
        bne _md_chk_color
        jmp menu_set_mode_matte
_md_chk_color:
        cmp #CMD_MODE_COLOR
        bne _md_chk_replc
        jmp menu_set_mode_color
_md_chk_replc:
        cmp #CMD_MODE_REPLC
        bne _md_chk_smear
        jmp menu_set_mode_replc
_md_chk_smear:
        cmp #CMD_MODE_SMEAR
        bne _md_chk_shade
        jmp menu_set_mode_smear
_md_chk_shade:
        cmp #CMD_MODE_SHADE
        bne _md_chk_cycle
        jmp menu_set_mode_shade
_md_chk_cycle:
        cmp #CMD_MODE_CYCLE
        bne _md_chk_ranges
        jmp menu_set_mode_cycle
_md_chk_ranges:
        cmp #CMD_RANGES
        bne _md_chk_blend
        jmp ovr_range_invoke
_md_chk_blend:
        cmp #CMD_MODE_BLEND
        bne _md_chk_smooth
        jmp menu_set_mode_blend
_md_chk_smooth:
        cmp #CMD_MODE_SMOOTH
        bne _md_chk_mix
        jmp menu_set_mode_smooth
_md_chk_mix:
        cmp #CMD_MODE_MIX
        bne _md_done
        jmp menu_set_mode_mix
_md_done:
        rts

;---------------------------------------------------------------------------------------
; Mode>Matte / Mode>Color - custom-brush painting mode (manual F1/F2). Matte paints
; with the brush's own colours; Color paints the brush shape in the current FG.
; The title status line shows the active mode.
;---------------------------------------------------------------------------------------
menu_set_mode_matte:
        lda #0
        sta brush_paint_mode
        lda #<s_matte
        ldx #>s_matte
        jmp menu_update_title_status
menu_set_mode_color:
        lda #1
        sta brush_paint_mode
        lda #<s_color_mode
        ldx #>s_color_mode
        jmp menu_update_title_status
menu_set_mode_replc:
        lda #BPM_REPLC
        sta brush_paint_mode
        lda #<s_replc
        ldx #>s_replc
        jmp menu_update_title_status
menu_set_mode_smear:
        lda #BPM_SMEAR
        sta brush_paint_mode
        lda #<s_smear
        ldx #>s_smear
        jmp menu_update_title_status
menu_set_mode_shade:
        lda #BPM_SHADE
        sta brush_paint_mode
        lda #<s_shade
        ldx #>s_shade
        jmp menu_update_title_status
menu_set_mode_cycle:
        lda #BPM_CYCLE
        sta brush_paint_mode
        lda #0                  ; restart the cycle at the range's low colour
        sta cyc_color
        lda #<s_cycle
        ldx #>s_cycle
        jmp menu_update_title_status
menu_set_mode_blend:
        lda #BPM_BLEND
        sta brush_paint_mode
        lda #<s_blend
        ldx #>s_blend
        jmp menu_update_title_status
menu_set_mode_smooth:
        lda #BPM_SMOOTH
        sta brush_paint_mode
        lda #<s_smooth
        ldx #>s_smooth
        jmp menu_update_title_status
menu_set_mode_mix:
        lda #BPM_MIX
        sta brush_paint_mode
        lda #<s_mix
        ldx #>s_mix
        jmp menu_update_title_status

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
        lda bar_hidden          ; hidden bar: remember the status, draw nothing
        beq +                   ; (the ellipse angle readout painted on the page)
        rts
+       lda menu_bar_mode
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
mu_idx:      .byte 0            ; in : menu index for the ovr-menu overlay
mu_cmd:      .byte 0            ; out: command id chosen in the overlay
mu_tmp:      .byte 0            ; menu_bar_click hit-test scratch
