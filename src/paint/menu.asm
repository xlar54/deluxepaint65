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

MENU_COUNT      = 2
MENU_PANEL_W    = 56            ; drop-down width in pixels (7 char cells)
MENU_ITEM_H     = 8             ; one char cell per item
MENU_PANEL_BG   = 12            ; light grey panel face
MENU_HILITE_BG  = 14            ; light blue highlight bar
MENU_TEXT_COL   = 0             ; black text

; Command ids (returned by a menu pick, executed by menu_dispatch).
CMD_NONE        = 0
CMD_CLEAR       = 1
CMD_ABOUT       = 2

MU_REC          = $F8           ; ZP pointer to the current item record (free: PTR=$FC, font=$F4, str=$FA)

;=======================================================================================
; Menu bar tables (parallel arrays, indexed 0..MENU_COUNT-1)
;=======================================================================================
mbar_x:         .byte 4, 44             ; title pixel x on the bar
mbar_w:         .byte 36, 36            ; clickable width of the title
mtitle_lo:      .byte <s_pict, <s_help
mtitle_hi:      .byte >s_pict, >s_help
mitemcount:     .byte 2, 1
mitems_lo:      .byte <items_pict, <items_help
mitems_hi:      .byte >items_pict, >items_help

s_brand:        .text "DeluxePaint 65", 0
s_pict:         .text "Pict", 0
s_help:         .text "Help", 0
s_clear:        .text "Clear", 0
s_about:        .text "About", 0

; Item record = strlo, strhi, cmd (3 bytes each).
items_pict:
        .byte <s_clear, >s_clear, CMD_CLEAR
        .byte <s_about, >s_about, CMD_ABOUT
items_help:
        .byte <s_about, >s_about, CMD_ABOUT

;=======================================================================================
; Menu bar hover behaviour:
;   - Off the bar  -> the strip shows the program name "DeluxePaint 65" (mode 0).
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
        lda mbar_x,x
        sta modal_text_x
        lda #0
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
        lda mouse_x+1
        bne _mbc_done           ; bar titles are all x < 256
        ldx #0
_mbc_loop:
        lda mouse_x
        sec
        sbc mbar_x,x
        bcc _mbc_next           ; mouse_x < title x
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
        lda mbar_x,x
        sta mu_px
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

        lda mu_px
        sta modal_x
        lda #0
        sta modal_x+1
        lda #TITLEBAR_H
        sta modal_y
        lda #MENU_PANEL_W
        sta modal_w
        lda #0
        sta modal_w+1
        lda mu_ph
        sta modal_h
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
        sta mu_hi
        jsr menu_draw_items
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
        lda mouse_x+1
        bne _mhi_none
        lda mouse_x
        sec
        sbc mu_px
        bcc _mhi_none
        cmp #MENU_PANEL_W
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
; menu_draw_items - draw every item row (highlighting item == mu_hi).
;=======================================================================================
menu_draw_items:
        lda #0
        sta mu_di
_mdi_loop:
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
        lda #0
        sta modal_x+1
        lda #(MENU_PANEL_W-2)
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
        lda #0
        sta modal_text_x+1
        lda modal_y
        sta modal_text_y
        lda #MENU_TEXT_COL
        sta modal_text_col
        jsr modal_draw_text_zp

        inc mu_di
        lda mu_di
        cmp mu_ic
        bne _mdi_loop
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
; menu_dispatch - A = command id -> run the action.
;=======================================================================================
menu_dispatch:
        cmp #CMD_CLEAR
        bne _md_chk_about
        jmp ui_clear_canvas
_md_chk_about:
        cmp #CMD_ABOUT
        bne _md_done
        jsr ovr_about_invoke
_md_done:
        rts

;=======================================================================================
; State
;=======================================================================================
menu_bar_mode: .byte 0          ; 0 = "DeluxePaint 65" shown, 1 = menu titles shown
mu_idx:      .byte 0
mu_px:       .byte 0
mu_ic:       .byte 0
mu_ph:       .byte 0
mu_hi:       .byte 0
mu_di:       .byte 0
mu_cmd:      .byte 0
mu_tmp:      .byte 0
