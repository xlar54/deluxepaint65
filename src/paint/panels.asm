;=======================================================================================
; paint/panels.asm - DPaint panel hiding (manual p.205 / Appendix B).
;
;   F9  = Menu Bar on/off
;   F10 = Toolbox & Menu Bar on/off   (the MEGA65 has no separate Shift-F10; with
;                                      only two panels F10 already "hides all")
;
; The page is the full 320x200 bitmap; the title/menu bar and toolbox are chrome
; drawn OVER it. While a panel is visible, the page strip beneath it lives in an
; Attic save slot: the strip is SAVED when the panel is shown and RESTORED when it
; is hidden. Painting is clipped away from visible chrome, so a save can never go
; stale while its panel is up. Both panels are cell-aligned (title bar = cell row 0,
; toolbox = cell columns 37-39), so the copies are straight cell-row DMAs.
;
; Hiding extends the dynamic paint bounds (canvas_top / canvas_right) consulted by
; tool_in_canvas / tool_clamp_cursor / tool_clip_canvas and the main-loop routing -
; painting simply continues over the revealed page. With the bar hidden, a
; right-click along the top edge re-opens it (manual). Panel toggles drop magnify
; and any edit-in-progress first - the split-view geometry assumes the panels.
;=======================================================================================

panel_bar_toggle:
        jsr mag_leave           ; magnify geometry assumes the panelled layout
        jsr tool_cancel_edit_keep_float
        lda bar_hidden
        bne panel_bar_show
        ; --- hide: restore the page strip beneath the bar ---
        jsr panel_bar_dma_restore
        lda #1
        sta bar_hidden
        lda #0
        sta canvas_top
        jmp pnl_float_snap

panel_bar_show:
        jsr panel_bar_dma_save  ; capture the page strip the chrome will cover
        lda #0
        sta bar_hidden
        sta menu_bar_mode
        lda #TITLEBAR_H
        sta canvas_top
        jsr ui_titlebar
        jmp pnl_float_snap

panel_tools_toggle:
        jsr mag_leave
        jsr tool_cancel_edit_keep_float
        lda tools_hidden
        bne panel_tools_show
panel_tools_hide:
        ; --- hide: restore the page strips beneath the toolbox ---
        jsr panel_tools_dma_restore
        lda #1
        sta tools_hidden
        lda #<(SCREEN_W-1)
        sta canvas_right
        lda #>(SCREEN_W-1)
        sta canvas_right+1
        jmp pnl_float_snap

panel_tools_show:
        jsr panel_tools_dma_save
        lda #0
        sta tools_hidden
        lda #<CANVAS_X1
        sta canvas_right
        lda #>CANVAS_X1
        sta canvas_right+1
        jsr ui_panel
        jsr ui_brush_bank
        jsr ui_tools_all
        jsr ui_colorind
        jsr ui_buttons
        jsr ui_palette
        ; fall through to pnl_float_snap

;---------------------------------------------------------------------------------------
; pnl_float_snap - a floating brush erases its hover image by restoring cells
; from the $50000 page snapshot; after a panel toggle that snapshot still shows
; the OLD panel state and the restore would paint stale chrome (or stale page)
; onto the screen in pieces. Refresh it to match the screen we just composed.
;---------------------------------------------------------------------------------------
pnl_float_snap:
        lda bsr_float_active
        beq +
        jmp tool_snapshot_page
+       rts

;---------------------------------------------------------------------------------------
; panel_all_toggle (F10) - hide both panels, or show both when everything is hidden.
;---------------------------------------------------------------------------------------
panel_all_toggle:
        lda bar_hidden
        beq _pat_hide
        lda tools_hidden
        beq _pat_hide
        jsr panel_bar_toggle    ; both hidden -> show both
        jmp panel_tools_toggle
_pat_hide:
        jsr mag_leave
        jsr tool_cancel_edit_keep_float
        lda bar_hidden
        bne +
        jsr panel_bar_toggle
+       lda tools_hidden
        bne +
        jsr panel_tools_toggle
+       rts

;---------------------------------------------------------------------------------------
; panel_save_all - boot: capture the (still clean) page strips before the chrome is
; drawn for the first time, establishing the saves-valid-while-visible invariant.
;---------------------------------------------------------------------------------------
panel_save_all:
        jsr panel_bar_dma_save
        jmp panel_tools_dma_save

;---------------------------------------------------------------------------------------
; Title-bar strip: page cell row 0 (one contiguous 2560-byte block at the page base).
;---------------------------------------------------------------------------------------
panel_bar_dma_save:
        lda #0
        sta pnl_dir
        bra pnl_bar_go
panel_bar_dma_restore:
        lda #1
        sta pnl_dir
pnl_bar_go:
        lda #<2560
        sta modal_dma_count
        lda #>2560
        sta modal_dma_count+1
        lda pnl_dir
        bne _pbd_rest
        lda #0                  ; save: page -> Attic
        sta modal_dma_src
        sta modal_dma_src+1
        sta modal_dma_src_mb
        lda #`CHAR_DATA
        sta modal_dma_src_bank
        lda #<ATTIC_PANEL_BAR_ADDR
        sta modal_dma_dst
        lda #>ATTIC_PANEL_BAR_ADDR
        sta modal_dma_dst+1
        lda #ATTIC_PANEL_BANK
        sta modal_dma_dst_bank
        lda #ATTIC_PANEL_MB
        sta modal_dma_dst_mb
        jmp modal_dma_copy
_pbd_rest:
        lda #<ATTIC_PANEL_BAR_ADDR
        sta modal_dma_src
        lda #>ATTIC_PANEL_BAR_ADDR
        sta modal_dma_src+1
        lda #ATTIC_PANEL_BANK
        sta modal_dma_src_bank
        lda #ATTIC_PANEL_MB
        sta modal_dma_src_mb
        lda #0                  ; restore: Attic -> page
        sta modal_dma_dst
        sta modal_dma_dst+1
        sta modal_dma_dst_mb
        lda #`CHAR_DATA
        sta modal_dma_dst_bank
        jmp modal_dma_copy

;---------------------------------------------------------------------------------------
; Toolbox strips: cell columns 37-39 of cell rows 1-24 (192 bytes per row,
; page offset row*2560 + 37*64, packed linearly in the Attic slot).
;---------------------------------------------------------------------------------------
panel_tools_dma_save:
        lda #0
        sta pnl_dir
        bra pnl_tools_go
panel_tools_dma_restore:
        lda #1
        sta pnl_dir
pnl_tools_go:
        lda #1
        sta pnl_row
        lda #<(2560+2368)       ; cell row 1, cell column 37
        sta pnl_pg
        lda #>(2560+2368)
        sta pnl_pg+1
        lda #<ATTIC_PANEL_TOOLS_ADDR
        sta pnl_at
        lda #>ATTIC_PANEL_TOOLS_ADDR
        sta pnl_at+1
_ptd_row:
        lda #<192
        sta modal_dma_count
        lda #0
        sta modal_dma_count+1
        lda pnl_dir
        bne _ptd_rest
        lda pnl_pg              ; save: page -> Attic
        sta modal_dma_src
        lda pnl_pg+1
        sta modal_dma_src+1
        lda #`CHAR_DATA
        sta modal_dma_src_bank
        lda #0
        sta modal_dma_src_mb
        lda pnl_at
        sta modal_dma_dst
        lda pnl_at+1
        sta modal_dma_dst+1
        lda #ATTIC_PANEL_BANK
        sta modal_dma_dst_bank
        lda #ATTIC_PANEL_MB
        sta modal_dma_dst_mb
        bra _ptd_dma
_ptd_rest:
        lda pnl_at              ; restore: Attic -> page
        sta modal_dma_src
        lda pnl_at+1
        sta modal_dma_src+1
        lda #ATTIC_PANEL_BANK
        sta modal_dma_src_bank
        lda #ATTIC_PANEL_MB
        sta modal_dma_src_mb
        lda pnl_pg
        sta modal_dma_dst
        lda pnl_pg+1
        sta modal_dma_dst+1
        lda #`CHAR_DATA
        sta modal_dma_dst_bank
        lda #0
        sta modal_dma_dst_mb
_ptd_dma:
        jsr modal_dma_copy
        clc
        lda pnl_pg
        adc #<2560
        sta pnl_pg
        lda pnl_pg+1
        adc #>2560
        sta pnl_pg+1
        clc
        lda pnl_at
        adc #192
        sta pnl_at
        bcc +
        inc pnl_at+1
+       inc pnl_row
        lda pnl_row
        cmp #25
        bne _ptd_row
        rts

;---------------------------------------------------------------------------------------
; panel_strips_clear - fill the page strips beneath any VISIBLE panel (i.e. their
; Attic saves) with the colour in A, so CLR wipes the whole 320x200 page and not
; just the exposed part. Both strips are whole 256-byte pages: bar 2560B = 10,
; toolbox 24*192 = 4608B = 18.
;---------------------------------------------------------------------------------------
panel_strips_clear:
        sta pnl_fill
        lda bar_hidden
        bne _pscl_tools
        lda #<ATTIC_PANEL_BAR_ADDR
        sta PTR
        lda #>ATTIC_PANEL_BAR_ADDR
        sta PTR+1
        ldx #10
        jsr pnl_fill_pages
_pscl_tools:
        lda tools_hidden
        bne _pscl_done
        lda #<ATTIC_PANEL_TOOLS_ADDR
        sta PTR
        lda #>ATTIC_PANEL_TOOLS_ADDR
        sta PTR+1
        ldx #18
        jsr pnl_fill_pages
_pscl_done:
        rts

pnl_fill_pages:                 ; X = 256-byte page count; PTR lo/hi preset
        lda #ATTIC_PANEL_BANK
        sta PTR+2
        lda #(ATTIC_PANEL_MB >> 4)
        sta PTR+3
        ldz #0
        lda pnl_fill
_pfp_loop:
        sta [PTR],z
        inz
        bne _pfp_loop
        inc PTR+1
        dex
        bne _pfp_loop
        rts

pnl_fill:       .byte 0         ; strip fill colour
pnl_dir:        .byte 0         ; 0 = save (page -> Attic), 1 = restore
pnl_row:        .byte 0
pnl_pg:         .word 0         ; running page offset
pnl_at:         .word 0         ; running Attic offset
