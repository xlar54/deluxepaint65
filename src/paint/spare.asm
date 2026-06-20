;=======================================================================================
; paint/spare.asm - DPaint "spare page" (Picture>Spare; manual Reference p.215).
;
; A second full 320x200 page lives in Attic ($8080000). The visible canvas always
; stays at $40000 (the VIC-IV displays from chip RAM), so Swap/Copy/Merge move bytes
; rather than re-pointing the display - the proven 3-way pattern from undo.asm, using
; $50000 as the chip temp.
;
; Both pages share the one hardware palette (already true), but each keeps its own
; background colour: cur_bg for the visible page, spare_bg for the spare. Swap trades
; them; Merge in Front treats spare_bg as transparent, Merge in Back treats cur_bg.
;
; The visible page may have chrome (title bar / toolbox) drawn into it, with the page
; *under* the chrome held in the Attic panel strips. So before any spare operation we
; "materialise" the logical page: restore those strips back into $40000 so it is one
; clean 64K image; afterwards we recapture the strips and repaint the chrome. The
; spare is therefore always a single 64000-byte image - no second strip store needed.
;
; Resident core (Swap/Copy/Delete + the merge prep/finish glue); the requester UI and
; the per-pixel merge loop live in ovr-spare.
;=======================================================================================

;---------------------------------------------------------------------------------------
; spare_materialise - if a panel is visible, restore its under-chrome page strip into
; $40000 so the framebuffer holds the full logical page.
;---------------------------------------------------------------------------------------
spare_materialise:
        lda bar_hidden
        bne +
        jsr panel_bar_dma_restore
+       lda tools_hidden
        bne +
        jsr panel_tools_dma_restore
+       rts

;---------------------------------------------------------------------------------------
; spare_recapture - re-save the under-chrome strips from the (new) $40000 page, then
; redraw the chrome over it.
;---------------------------------------------------------------------------------------
spare_recapture:
        lda bar_hidden
        bne +
        jsr panel_bar_dma_save
+       lda tools_hidden
        bne +
        jsr panel_tools_dma_save
+       jmp ui_draw

;---------------------------------------------------------------------------------------
; spare_drop_edit - leave magnify and cancel any in-progress edit, freeing $50000.
;---------------------------------------------------------------------------------------
spare_drop_edit:
        lda mag_on
        ora mag_pick
        beq +
        jsr mag_leave
+       jmp tool_cancel_edit

;---------------------------------------------------------------------------------------
; spare_blank_if_needed - first use: fill the spare with cur_bg and adopt it as spare_bg.
;---------------------------------------------------------------------------------------
spare_blank_if_needed:
        lda spare_valid
        bne _sbn_done
        lda cur_bg
        jsr spare_fill_attic
        lda cur_bg
        sta spare_bg
        lda #1
        sta spare_valid
_sbn_done:
        rts

;---------------------------------------------------------------------------------------
; spare_fill_attic - DMA-fill the 64000-byte spare page (Attic) with the colour in A.
;---------------------------------------------------------------------------------------
spare_fill_attic:
        sta _spfa_val
        lda #$00
        sta $D707
        .byte $80, $00                  ; source megabyte = 0
        .byte $81, ATTIC_SPARE_MB       ; dest megabyte = $80 (Attic)
        .byte $00                       ; end of options
        .byte $03                       ; command = FILL
        .word 64000                     ; count
_spfa_val:
        .byte $00, $00                  ; fill value (lo used), src addr hi
        .byte $00                       ; source bank
        .word ATTIC_SPARE_ADDR          ; dest address
        .byte ATTIC_SPARE_BANK          ; dest bank
        .byte $00                       ; command high
        .word $0000                     ; modulo
        rts

;---------------------------------------------------------------------------------------
; cv_copy_src / cv_copy_dst setters for the three page bases (used with canvas_copy_page).
;---------------------------------------------------------------------------------------
spare_src_canvas:
        lda #<CHAR_DATA
        sta cv_copy_src
        lda #>CHAR_DATA
        sta cv_copy_src+1
        lda #`CHAR_DATA
        sta cv_copy_src+2
        lda #0
        sta cv_copy_src_mb
        rts
spare_dst_canvas:
        lda #<CHAR_DATA
        sta cv_copy_dst
        lda #>CHAR_DATA
        sta cv_copy_dst+1
        lda #`CHAR_DATA
        sta cv_copy_dst+2
        lda #0
        sta cv_copy_dst_mb
        rts
spare_src_spare:
        lda #<ATTIC_SPARE_ADDR
        sta cv_copy_src
        lda #>ATTIC_SPARE_ADDR
        sta cv_copy_src+1
        lda #ATTIC_SPARE_BANK
        sta cv_copy_src+2
        lda #ATTIC_SPARE_MB
        sta cv_copy_src_mb
        rts
spare_dst_spare:
        lda #<ATTIC_SPARE_ADDR
        sta cv_copy_dst
        lda #>ATTIC_SPARE_ADDR
        sta cv_copy_dst+1
        lda #ATTIC_SPARE_BANK
        sta cv_copy_dst+2
        lda #ATTIC_SPARE_MB
        sta cv_copy_dst_mb
        rts
spare_src_snap:
        lda #<SNAPSHOT_BASE
        sta cv_copy_src
        lda #>SNAPSHOT_BASE
        sta cv_copy_src+1
        lda #`SNAPSHOT_BASE
        sta cv_copy_src+2
        lda #0
        sta cv_copy_src_mb
        rts
spare_dst_snap:
        lda #<SNAPSHOT_BASE
        sta cv_copy_dst
        lda #>SNAPSHOT_BASE
        sta cv_copy_dst+1
        lda #`SNAPSHOT_BASE
        sta cv_copy_dst+2
        lda #0
        sta cv_copy_dst_mb
        rts

;---------------------------------------------------------------------------------------
; spare_swap - Spare>Swap (keyboard 'j'). Exchange the visible page with the spare.
;---------------------------------------------------------------------------------------
spare_swap:
        jsr spare_drop_edit
        jsr spare_blank_if_needed        ; first swap: spare starts blank in cur_bg
        jsr spare_materialise            ; $40000 = full logical page

        jsr spare_src_canvas             ; visible -> temp ($50000)
        jsr spare_dst_snap
        jsr canvas_copy_page
        jsr spare_src_spare              ; spare -> visible
        jsr spare_dst_canvas
        jsr canvas_copy_page
        jsr spare_src_snap               ; temp -> spare
        jsr spare_dst_spare
        jsr canvas_copy_page

        ldx cur_bg                       ; trade background colours
        lda spare_bg
        sta cur_bg
        stx spare_bg

        lda #0
        sta undo_valid                   ; cross-page undo would be confusing
        jmp spare_recapture

;---------------------------------------------------------------------------------------
; spare_copy_to_spare - Spare>Copy to Spare (Ctrl-'j'). Visible page -> spare.
;---------------------------------------------------------------------------------------
spare_copy_to_spare:
        jsr spare_drop_edit
        jsr spare_materialise

        jsr spare_src_canvas
        jsr spare_dst_spare
        jsr canvas_copy_page

        lda cur_bg
        sta spare_bg
        lda #1
        sta spare_valid
        lda #0
        sta undo_valid
        jmp spare_recapture

;---------------------------------------------------------------------------------------
; spare_delete - Spare>Delete This Page. Discard the visible page and show the spare
; (manual semantics). With no spare, clear the page to cur_bg instead.
;---------------------------------------------------------------------------------------
spare_delete:
        jsr spare_drop_edit
        lda spare_valid
        beq _spd_blank

        jsr spare_src_spare              ; spare -> visible (spare becomes the page)
        jsr spare_dst_canvas
        jsr canvas_copy_page
        lda spare_bg
        sta cur_bg
        lda #0
        sta spare_valid
        sta undo_valid
        jmp spare_recapture
_spd_blank:
        lda cur_bg                       ; no spare: fresh page in the background colour
        jsr canvas_clear_page
        lda #0
        sta undo_valid
        jmp spare_recapture

;---------------------------------------------------------------------------------------
; spare_prep_merge - shared setup for Merge in Front/Back (called by ovr-spare):
; capture undo, materialise the page, and stage the spare into $50000 so the overlay's
; per-pixel merge runs chip-to-chip ($50000 source -> $40000 dest).
;---------------------------------------------------------------------------------------
spare_prep_merge:
        jsr undo_capture                 ; merge changes the visible page
        jsr spare_drop_edit
        jsr spare_materialise
        jsr spare_src_spare
        jsr spare_dst_snap
        jmp canvas_copy_page

;---------------------------------------------------------------------------------------
; spare_finish_merge - recapture chrome after the overlay finishes a merge.
;---------------------------------------------------------------------------------------
spare_finish_merge:
        jmp spare_recapture

;---------------------------------------------------------------------------------------
; State (resident: overlay RAM resets on every DMA).
;---------------------------------------------------------------------------------------
spare_valid:    .byte 0         ; 1 = the spare page holds real content
spare_bg:       .byte 0         ; the spare page's background colour
