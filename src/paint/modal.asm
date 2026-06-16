;=======================================================================================
; paint/modal.asm - Shared modal window/requester chrome.
;
; Resident helpers for menu overlays and requester overlays. Keep the common visual and
; save-under behaviour here so $A000 overlays can be tiny: set modal_x/y/w/h, call
; modal_save_under, draw with modal_bevel_box/modal_rect/modal_draw_text_zp, then call
; modal_restore_under before returning.
;
; The frame style matches DeluxePaint/SimCity-style UI panels:
;   white top + left edge, black right + bottom edge, filled grey face.
;=======================================================================================

MODAL_SAVE_MB    = ATTIC_MODAL_SAVE_MB
MODAL_SAVE_BANK  = ATTIC_MODAL_SAVE_BANK

;---------------------------------------------------------------------------------------
; modal_rect - filled rect from modal_x(w), modal_y, modal_w(w), modal_h, modal_col.
;---------------------------------------------------------------------------------------
modal_rect:
        lda modal_x
        sta rect_x
        lda modal_x+1
        sta rect_x+1
        lda modal_y
        sta rect_y
        lda modal_w
        sta rect_w
        lda modal_w+1
        sta rect_w+1
        lda modal_h
        sta rect_h
        lda modal_col
        sta rect_col
        lda #0
        sta rect_grad
        sec
        jmp draw_rect

;---------------------------------------------------------------------------------------
; modal_bevel_box - modal_x/y/w/h -> raised box using modal_face/light/dark colours.
;---------------------------------------------------------------------------------------
modal_bevel_box:
        ; face
        lda modal_face_col
        jsr modal_map_bevel_col
        sta modal_col
        jsr modal_rect

        lda modal_x
        sta modal_save_x
        lda modal_x+1
        sta modal_save_x+1

        ; white top edge
        lda modal_y
        sta modal_save_y
        lda modal_h
        sta modal_save_h
        lda #1
        sta modal_h
        lda modal_light_col
        jsr modal_map_bevel_col
        sta modal_col
        jsr modal_rect

        ; white left edge
        lda modal_save_h
        sta modal_h
        lda modal_w
        sta modal_save_w
        lda modal_w+1
        sta modal_save_w+1
        lda #1
        sta modal_w
        lda #0
        sta modal_w+1
        lda modal_light_col
        jsr modal_map_bevel_col
        sta modal_col
        jsr modal_rect

        ; black bottom edge
        lda modal_save_w
        sta modal_w
        lda modal_save_w+1
        sta modal_w+1
        clc
        lda modal_save_y
        adc modal_save_h
        sec
        sbc #1
        sta modal_y
        lda #1
        sta modal_h
        lda modal_dark_col
        jsr modal_map_bevel_col
        sta modal_col
        jsr modal_rect

        ; black right edge
        lda modal_save_y
        sta modal_y
        lda modal_save_h
        sta modal_h
        clc
        lda modal_x
        adc modal_w
        sta modal_x
        lda modal_x+1
        adc modal_w+1
        sta modal_x+1
        sec
        lda modal_x
        sbc #1
        sta modal_x
        lda modal_x+1
        sbc #0
        sta modal_x+1
        lda #1
        sta modal_w
        lda #0
        sta modal_w+1
        lda modal_dark_col
        jsr modal_map_bevel_col
        sta modal_col
        jsr modal_rect

        ; restore caller's window rectangle
        lda modal_save_x
        sta modal_x
        lda modal_save_x+1
        sta modal_x+1
        lda modal_save_w
        sta modal_w
        lda modal_save_w+1
        sta modal_w+1
        rts

modal_map_bevel_col:
        cmp #0
        bne _mmbc_chk2
        lda #BTN_DARK
        rts
_mmbc_chk2:
        cmp #2
        bne _mmbc_chk3
        lda #BTN_FACE
        rts
_mmbc_chk3:
        cmp #3
        bne _mmbc_chk4
        lda #UI_LIGHT_GREY
        rts
_mmbc_chk4:
        cmp #4
        bne _mmbc_done
        lda #BTN_LIGHT
_mmbc_done:
        rts

;---------------------------------------------------------------------------------------
; modal_draw_text_zp - draw zero-terminated text pointed to by $FA/$FB.
; Inputs: modal_text_x(w), modal_text_y, modal_text_col.
;---------------------------------------------------------------------------------------
modal_draw_text_zp:
        lda modal_text_x
        sta ui_txt_x
        lda modal_text_x+1
        sta ui_txt_x+1
        lda modal_text_y
        sta ui_txt_y
        lda modal_text_col
        bne +
        lda #ICON_COL
+       sta ui_txt_col
        jmp ui_draw_text_zp

;---------------------------------------------------------------------------------------
; modal_save_under / modal_restore_under
; Save or restore the character-cell area covering modal_x/y/w/h.
;---------------------------------------------------------------------------------------
modal_save_under:
        jsr modal_rect_to_cells
        lda #0
        sta modal_restore
        jmp modal_under_copy

modal_restore_under:
        lda #1
        sta modal_restore
        jmp modal_under_copy

;---------------------------------------------------------------------------------------
; modal_wait_left_release - consume the current left-button press before returning.
;---------------------------------------------------------------------------------------
modal_wait_left_release:
        jsr mouse_poll
        jsr pointer_position
        jsr wait_raster
        lda mouse_buttons
        and #MOUSE_BUTTON_LEFT
        bne modal_wait_left_release
        rts

;---------------------------------------------------------------------------------------
; modal_rect_to_cells - compute modal_cc*/cr* from modal_x/y/w/h.
;---------------------------------------------------------------------------------------
modal_rect_to_cells:
        ; cc0 = x >> 3
        lda modal_x+1
        sta modal_tmp
        lda modal_x
        lsr modal_tmp
        ror
        lsr modal_tmp
        ror
        lsr modal_tmp
        ror
        sta modal_cc0

        ; cc1 = (x + w - 1) >> 3
        clc
        lda modal_x
        adc modal_w
        sta modal_tmp2
        lda modal_x+1
        adc modal_w+1
        sta modal_tmp2+1
        sec
        lda modal_tmp2
        sbc #1
        sta modal_tmp2
        lda modal_tmp2+1
        sbc #0
        sta modal_tmp2+1
        lda modal_tmp2+1
        sta modal_tmp
        lda modal_tmp2
        lsr modal_tmp
        ror
        lsr modal_tmp
        ror
        lsr modal_tmp
        ror
        sta modal_cc1

        ; cr0 = y >> 3
        lda modal_y
        lsr
        lsr
        lsr
        sta modal_cr0

        ; cr1 = (y + h - 1) >> 3
        clc
        lda modal_y
        adc modal_h
        sec
        sbc #1
        lsr
        lsr
        lsr
        sta modal_cr1
        rts

;---------------------------------------------------------------------------------------
; modal_under_copy - copy the saved cell bbox between cv_base and the Attic slot.
; modal_restore=0 saves (visible -> Attic), modal_restore=1 restores (Attic -> visible).
;---------------------------------------------------------------------------------------
modal_under_copy:
        jsr modal_calc_srcoff

        lda cv_columns
        sta modal_stride
        lda #0
        sta modal_stride+1
        ldx #6
modal_stride_sh:
        asl modal_stride
        rol modal_stride+1
        dex
        bne modal_stride_sh

        sec
        lda modal_cc1
        sbc modal_cc0
        clc
        adc #1
        sta modal_rowbytes
        lda #0
        sta modal_rowbytes+1
        ldx #6
modal_rowbytes_sh:
        asl modal_rowbytes
        rol modal_rowbytes+1
        dex
        bne modal_rowbytes_sh

        lda #0
        sta modal_dstoff
        sta modal_dstoff+1
        lda modal_cr0
        sta modal_r

modal_under_row:
        lda modal_rowbytes
        sta modal_dma_count
        lda modal_rowbytes+1
        sta modal_dma_count+1
        lda modal_restore
        bne modal_do_restore

        ; SAVE: visible page -> Attic save-under slot
        jsr modal_dma_canvas_src
        lda modal_dstoff
        sta modal_dma_dst
        lda modal_dstoff+1
        sta modal_dma_dst+1
        lda #MODAL_SAVE_BANK
        sta modal_dma_dst_bank
        lda #MODAL_SAVE_MB
        sta modal_dma_dst_mb
        bra modal_do_dma

modal_do_restore:
        ; RESTORE: Attic save-under slot -> visible page
        lda modal_dstoff
        sta modal_dma_src
        lda modal_dstoff+1
        sta modal_dma_src+1
        lda #MODAL_SAVE_BANK
        sta modal_dma_src_bank
        lda #MODAL_SAVE_MB
        sta modal_dma_src_mb
        jsr modal_dma_canvas_dst

modal_do_dma:
        jsr modal_dma_copy

        clc
        lda modal_srcoff
        adc modal_stride
        sta modal_srcoff
        lda modal_srcoff+1
        adc modal_stride+1
        sta modal_srcoff+1
        clc
        lda modal_dstoff
        adc modal_rowbytes
        sta modal_dstoff
        lda modal_dstoff+1
        adc modal_rowbytes+1
        sta modal_dstoff+1
        inc modal_r
        lda modal_r
        cmp modal_cr1
        bcc modal_under_row
        beq modal_under_row
        rts

modal_dma_canvas_src:
        clc
        lda cv_base
        adc modal_srcoff
        sta modal_dma_src
        lda cv_base+1
        adc modal_srcoff+1
        sta modal_dma_src+1
        lda cv_base+2
        adc #0
        sta modal_dma_src_bank
        lda #0
        sta modal_dma_src_mb
        rts

modal_dma_canvas_dst:
        clc
        lda cv_base
        adc modal_srcoff
        sta modal_dma_dst
        lda cv_base+1
        adc modal_srcoff+1
        sta modal_dma_dst+1
        lda cv_base+2
        adc #0
        sta modal_dma_dst_bank
        lda #0
        sta modal_dma_dst_mb
        rts

;---------------------------------------------------------------------------------------
; modal_calc_srcoff - (modal_cr0 * cv_columns + modal_cc0) * 64.
;---------------------------------------------------------------------------------------
modal_calc_srcoff:
        lda modal_cr0
        sta MULTINA
        lda #0
        sta MULTINA+1
        sta MULTINA+2
        sta MULTINA+3
        lda cv_columns
        sta MULTINB
        lda #0
        sta MULTINB+1
        sta MULTINB+2
        sta MULTINB+3
        clc
        lda MULTOUT
        adc modal_cc0
        sta modal_srcoff
        lda MULTOUT+1
        adc #0
        sta modal_srcoff+1
        ldx #6
modal_calc_sh:
        asl modal_srcoff
        rol modal_srcoff+1
        dex
        bne modal_calc_sh
        rts

;---------------------------------------------------------------------------------------
; modal_dma_copy - inline enhanced-DMA copy. Self-modified fields set by caller.
;---------------------------------------------------------------------------------------
modal_dma_copy:
        lda #$00
        sta $D707
        .byte $80
modal_dma_src_mb:
        .byte $00
        .byte $81
modal_dma_dst_mb:
        .byte $00
        .byte $00               ; end options
        .byte $00               ; copy
modal_dma_count:
        .word 0
modal_dma_src:
        .word 0
modal_dma_src_bank:
        .byte 0
modal_dma_dst:
        .word 0
modal_dma_dst_bank:
        .byte 0
        .byte $00
        .word $0000
        rts

;---------------------------------------------------------------------------------------
; State / descriptor
;---------------------------------------------------------------------------------------
modal_x:          .word 0
modal_y:          .byte 0
modal_w:          .word 0
modal_h:          .byte 0
modal_col:        .byte 0
modal_face_col:   .byte BTN_FACE
modal_light_col:  .byte BTN_LIGHT
modal_dark_col:   .byte BTN_DARK

modal_text_x:     .word 0
modal_text_y:     .byte 0
modal_text_col:   .byte ICON_COL

modal_cc0:        .byte 0
modal_cc1:        .byte 0
modal_cr0:        .byte 0
modal_cr1:        .byte 0
modal_restore:    .byte 0
modal_r:          .byte 0
modal_srcoff:     .word 0
modal_dstoff:     .word 0
modal_rowbytes:   .word 0
modal_stride:     .word 0
modal_tmp:        .byte 0
modal_tmp2:       .word 0
modal_save_y:     .byte 0
modal_save_h:     .byte 0
modal_save_x:     .word 0
modal_save_w:     .word 0
