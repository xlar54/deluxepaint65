;=======================================================================================
; paint/menu.asm - DeluxePaint IV style pull-down menus (RESIDENT, generic + data-driven).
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
; "Resident first": this is the prototype that nails the look/interaction. Once stable it
; can be relocated into a $A000 overlay (the drawing/save-under/select logic moves as-is).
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
MENU_LIGHT      = 1             ; bevel highlight (white) - top/left
MENU_DARK       = 0             ; bevel shadow (black)   - bottom/right
MENU_TEXT_COL   = 0             ; black text

; Attic save-under slot (past the UI font at $8000000): MB $80, bank $01 -> $8010000.
MENU_SAVE_MB    = $80
MENU_SAVE_BANK  = $01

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
        sta mr_x
        sta mr_x+1
        sta mr_y
        lda #<SCREEN_W
        sta mr_w
        lda #>SCREEN_W
        sta mr_w+1
        lda #TITLEBAR_H
        sta mr_h
        lda #TITLEBAR_COL
        sta mr_col
        jmp menu_rect

;--- show the program name (default state) ---
menu_bar_show_title:
        jsr menu_bar_fill
        lda #<s_brand
        sta $FA
        lda #>s_brand
        sta $FB
        lda #2
        sta ui_txt_x
        lda #0
        sta ui_txt_x+1
        lda #1
        sta ui_txt_y
        lda #MENU_TEXT_COL
        sta ui_txt_col
        jmp ui_draw_text_zp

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
        sta ui_txt_x
        lda #0
        sta ui_txt_x+1
        lda #1                  ; one pixel down inside the 10px bar
        sta ui_txt_y
        lda #MENU_TEXT_COL
        sta ui_txt_col
        jsr ui_draw_text_zp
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

        ; save-under cell bbox
        lda mu_px
        lsr
        lsr
        lsr
        sta mu_cc0              ; panel_x >> 3
        lda mu_px
        clc
        adc #(MENU_PANEL_W-1)
        lsr
        lsr
        lsr
        sta mu_cc1             ; (panel_x + W - 1) >> 3
        lda #(TITLEBAR_H>>3)
        sta mu_cr0             ; panel_y >> 3
        clc
        lda #TITLEBAR_H
        adc mu_ph
        sec
        sbc #1                 ; panel_y + panel_h - 1
        lsr
        lsr
        lsr
        sta mu_cr1
        lda #0
        sta mu_restore
        jsr menu_under_copy    ; stash canvas cells -> Attic

        ; draw the beveled panel
        lda mu_px
        sta mb_x
        lda #0
        sta mb_x+1
        lda #TITLEBAR_H
        sta mb_y
        lda #MENU_PANEL_W
        sta mb_w
        lda #0
        sta mb_w+1
        lda mu_ph
        sta mb_h
        jsr menu_bevel_box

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
        lda #1
        sta mu_restore
        jsr menu_under_copy     ; restore the stashed cells
        ; Consume the closing click completely: wait for the left button to be released
        ; so the same press doesn't bleed through to the paint tools (which draw on the
        ; held button), then let the next main-loop mouse_poll start from a clean edge.
_mo_waitrel:
        jsr mouse_poll
        jsr pointer_position
        jsr wait_raster
        lda mouse_buttons
        and #MOUSE_BUTTON_LEFT
        bne _mo_waitrel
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
        sta mr_y                ; row pixel y

        lda mu_px
        clc
        adc #1
        sta mr_x                ; inside left bevel
        lda #0
        sta mr_x+1
        lda #(MENU_PANEL_W-2)
        sta mr_w
        lda #0
        sta mr_w+1
        lda #MENU_ITEM_H
        sta mr_h

        lda mu_di
        cmp mu_hi
        bne _mdi_grey
        lda #MENU_HILITE_BG
        bra _mdi_setcol
_mdi_grey:
        lda #MENU_PANEL_BG
_mdi_setcol:
        sta mr_col
        jsr menu_rect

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
        sta ui_txt_x
        lda #0
        sta ui_txt_x+1
        lda mr_y
        sta ui_txt_y
        lda #MENU_TEXT_COL
        sta ui_txt_col
        jsr ui_draw_text_zp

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
        ; (About dialog overlay: TODO)
_md_done:
        rts

;=======================================================================================
; menu_bevel_box - mb_x(w),mb_y,mb_w(w),mb_h -> grey fill + white top/left, black
; bottom/right bevel (same recipe as the tool buttons).
;=======================================================================================
menu_bevel_box:
        ; grey fill
        lda mb_x
        sta mr_x
        lda mb_x+1
        sta mr_x+1
        lda mb_y
        sta mr_y
        lda mb_w
        sta mr_w
        lda mb_w+1
        sta mr_w+1
        lda mb_h
        sta mr_h
        lda #MENU_PANEL_BG
        sta mr_col
        jsr menu_rect

        ; white top edge (full width, 1px)
        lda mb_y
        sta mr_y
        lda #1
        sta mr_h
        lda #MENU_LIGHT
        sta mr_col
        jsr menu_rect          ; (mr_x/mr_w still the box; mr_h=1)

        ; white left edge (1px, full height)
        lda mb_h
        sta mr_h
        lda #1
        sta mr_w
        lda #0
        sta mr_w+1
        lda #MENU_LIGHT
        sta mr_col
        jsr menu_rect

        ; black bottom edge (full width, 1px at y+h-1)
        lda mb_x
        sta mr_x
        lda mb_x+1
        sta mr_x+1
        lda mb_w
        sta mr_w
        lda mb_w+1
        sta mr_w+1
        clc
        lda mb_y
        adc mb_h
        sec
        sbc #1
        sta mr_y
        lda #1
        sta mr_h
        lda #MENU_DARK
        sta mr_col
        jsr menu_rect

        ; black right edge (1px at x+w-1, full height)
        clc
        lda mb_x
        adc mb_w
        sta mr_x
        lda mb_x+1
        adc mb_w+1
        sta mr_x+1
        sec
        lda mr_x
        sbc #1
        sta mr_x
        lda mr_x+1
        sbc #0
        sta mr_x+1
        lda mb_y
        sta mr_y
        lda #1
        sta mr_w
        lda #0
        sta mr_w+1
        lda mb_h
        sta mr_h
        lda #MENU_DARK
        sta mr_col
        jmp menu_rect

;=======================================================================================
; menu_rect - filled rect from mr_x(w),mr_y,mr_w(w),mr_h in colour mr_col.
;=======================================================================================
menu_rect:
        lda mr_x
        sta rect_x
        lda mr_x+1
        sta rect_x+1
        lda mr_y
        sta rect_y
        lda mr_w
        sta rect_w
        lda mr_w+1
        sta rect_w+1
        lda mr_h
        sta rect_h
        lda mr_col
        sta rect_col
        lda #0
        sta rect_grad
        sec
        jmp draw_rect

;=======================================================================================
; menu_under_copy - copy the panel's cell bbox between the canvas ($40000, bank 4) and
; the Attic save slot. mu_restore=0 saves (canvas->attic), 1 restores (attic->canvas).
; Inputs: mu_cc0/mu_cc1/mu_cr0/mu_cr1 (cell bbox).
;=======================================================================================
menu_under_copy:
        jsr menu_calc_srcoff    ; mu_srcoff = (cr0*40 + cc0) * 64  (canvas byte offset)
        sec
        lda mu_cc1
        sbc mu_cc0
        clc
        adc #1                  ; ncells across
        sta mu_rowbytes         ; * 64 below
        lda #0
        sta mu_rowbytes+1
        ldx #6
_muc_sh:
        asl mu_rowbytes
        rol mu_rowbytes+1
        dex
        bne _muc_sh

        lda #0
        sta mu_dstoff           ; running attic offset
        sta mu_dstoff+1
        lda mu_cr0
        sta mu_r
_muc_row:
        lda mu_rowbytes
        sta md_count
        lda mu_rowbytes+1
        sta md_count+1
        lda mu_restore
        bne _muc_restore
        ; SAVE: canvas(bank4) -> attic
        lda mu_srcoff
        sta md_src
        lda mu_srcoff+1
        sta md_src+1
        lda #$04
        sta md_src_bank
        lda #$00
        sta md_src_mb
        lda mu_dstoff
        sta md_dst
        lda mu_dstoff+1
        sta md_dst+1
        lda #MENU_SAVE_BANK
        sta md_dst_bank
        lda #MENU_SAVE_MB
        sta md_dst_mb
        bra _muc_dma
_muc_restore:
        ; RESTORE: attic -> canvas(bank4)
        lda mu_dstoff
        sta md_src
        lda mu_dstoff+1
        sta md_src+1
        lda #MENU_SAVE_BANK
        sta md_src_bank
        lda #MENU_SAVE_MB
        sta md_src_mb
        lda mu_srcoff
        sta md_dst
        lda mu_srcoff+1
        sta md_dst+1
        lda #$04
        sta md_dst_bank
        lda #$00
        sta md_dst_mb
_muc_dma:
        jsr menu_dma_copy
        ; advance: canvas offset += 2560 (one cell row), attic offset += rowbytes
        clc
        lda mu_srcoff
        adc #<2560
        sta mu_srcoff
        lda mu_srcoff+1
        adc #>2560
        sta mu_srcoff+1
        clc
        lda mu_dstoff
        adc mu_rowbytes
        sta mu_dstoff
        lda mu_dstoff+1
        adc mu_rowbytes+1
        sta mu_dstoff+1
        inc mu_r
        lda mu_r
        cmp mu_cr1
        bcc _muc_row
        beq _muc_row
        rts

;=======================================================================================
; menu_calc_srcoff - mu_srcoff = (mu_cr0 * 40 + mu_cc0) * 64  (canvas cell byte offset)
;=======================================================================================
menu_calc_srcoff:
        lda mu_cr0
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
        adc mu_cc0
        sta mu_srcoff
        lda MULTOUT+1
        adc #0
        sta mu_srcoff+1
        ldx #6
_mcs_sh:
        asl mu_srcoff
        rol mu_srcoff+1
        dex
        bne _mcs_sh
        rts

;=======================================================================================
; menu_dma_copy - inline enhanced-DMA copy. Self-modified fields set by the caller.
; (Same list format as the boot asset loader; $D707 resumes after the inline list.)
;=======================================================================================
menu_dma_copy:
        lda #$00
        sta $D707
        .byte $80
md_src_mb:   .byte $00          ; source megabyte
        .byte $81
md_dst_mb:   .byte $00          ; dest megabyte
        .byte $00               ; end of option list
        .byte $00               ; command = COPY
md_count:    .word 0
md_src:      .word 0
md_src_bank: .byte 0
md_dst:      .word 0
md_dst_bank: .byte 0
        .byte $00               ; command high byte
        .word $0000             ; modulo
        rts

;=======================================================================================
; State
;=======================================================================================
menu_bar_mode: .byte 0          ; 0 = "DeluxePaint 65" shown, 1 = menu titles shown
mu_idx:      .byte 0
mu_px:       .byte 0
mu_ic:       .byte 0
mu_ph:       .byte 0
mu_cc0:      .byte 0
mu_cc1:      .byte 0
mu_cr0:      .byte 0
mu_cr1:      .byte 0
mu_r:        .byte 0
mu_hi:       .byte 0
mu_di:       .byte 0
mu_cmd:      .byte 0
mu_tmp:      .byte 0
mu_restore:  .byte 0
mu_srcoff:   .word 0
mu_dstoff:   .word 0
mu_rowbytes: .word 0

mb_x:        .word 0
mb_y:        .byte 0
mb_w:        .word 0
mb_h:        .byte 0
mr_x:        .word 0
mr_y:        .byte 0
mr_w:        .word 0
mr_h:        .byte 0
mr_col:      .byte 0
