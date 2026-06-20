;=======================================================================================
; Boot asset loading.
;
; Small resident loader patterned after mega-simcity: KERNAL-LOAD a PRG into a
; chip-RAM staging buffer, then enhanced-DMA the PRG body into an Attic slot.
; Keep KERNAL calls here at boot, before 40MHz/video setup.
;=======================================================================================

ASSET_LOAD_RETRIES = 3

assets_boot_load:
        ldx #0
_abl_next:
        phx
        txa                     ; Y = X * 9 (table row offset)
        asl
        asl
        asl
        sta _abl_tmp
        txa
        clc
        adc _abl_tmp
        tay
        ldx #0
_abl_copy:                      ; row -> the asset_* parameter block (same
        lda asset_dir,y         ; field order, 9 contiguous bytes)
        sta asset_name_ptr,x
        iny
        inx
        cpx #9
        bne _abl_copy
        jsr asset_load_to_attic
        plx
        lda #1
        bcc _abl_flag           ; carry clear = loaded
        lda #0
_abl_flag:
        sta asset_uifont_ready,x ; ready flags are one contiguous array, in
        inx                      ; the same order as the table rows
        cpx #ASSET_COUNT
        bne _abl_next
        rts
_abl_tmp: .byte 0

ASSET_COUNT = 20

; One 9-byte row per asset: name ptr (2), name len (1), byte count (2),
; Attic destination addr (2), bank (1), megabyte (1). Row order MUST match
; the asset_*_ready flag block at the end of this file.
asset_dir:
        .word uifont_name
        .byte uifont_name_end - uifont_name
        .word UI_FONT_ASSET_SIZE
        .word ATTIC_UI_FONT_ADDR
        .byte ATTIC_UI_FONT_BANK, ATTIC_UI_FONT_MB

        .word ovr_about_name
        .byte ovr_about_name_end - ovr_about_name
        .word OVR_ASSET_SIZE
        .word ATTIC_OVR_ABOUT_ADDR
        .byte ATTIC_OVR_ABOUT_BANK, ATTIC_OVR_ABOUT_MB

        .word ovr_filltype_name
        .byte ovr_filltype_name_end - ovr_filltype_name
        .word OVR_ASSET_SIZE
        .word ATTIC_OVR_FILLTYPE_ADDR
        .byte ATTIC_OVR_FILLTYPE_BANK, ATTIC_OVR_FILLTYPE_MB

        .word ovr_file_name
        .byte ovr_file_name_end - ovr_file_name
        .word OVR_FILE_ASSET_SIZE
        .word ATTIC_OVR_FILE_ADDR
        .byte ATTIC_OVR_FILE_BANK, ATTIC_OVR_FILE_MB

        .word ovr_flood_name
        .byte ovr_flood_name_end - ovr_flood_name
        .word OVR_ASSET_SIZE
        .word ATTIC_OVR_FLOOD_ADDR
        .byte ATTIC_OVR_FLOOD_BANK, ATTIC_OVR_FLOOD_MB

        .word ovr_quit_name
        .byte ovr_quit_name_end - ovr_quit_name
        .word OVR_ASSET_SIZE
        .word ATTIC_OVR_QUIT_ADDR
        .byte ATTIC_OVR_QUIT_BANK, ATTIC_OVR_QUIT_MB

        .word ovr_flip_name
        .byte ovr_flip_name_end - ovr_flip_name
        .word OVR_ASSET_SIZE
        .word ATTIC_OVR_FLIP_ADDR
        .byte ATTIC_OVR_FLIP_BANK, ATTIC_OVR_FLIP_MB

        .word ovr_notimpl_name
        .byte ovr_notimpl_name_end - ovr_notimpl_name
        .word OVR_ASSET_SIZE
        .word ATTIC_OVR_NOTIMPL_ADDR
        .byte ATTIC_OVR_NOTIMPL_BANK, ATTIC_OVR_NOTIMPL_MB

        .word ovr_spacing_name
        .byte ovr_spacing_name_end - ovr_spacing_name
        .word OVR_ASSET_SIZE
        .word ATTIC_OVR_SPACING_ADDR
        .byte ATTIC_OVR_SPACING_BANK, ATTIC_OVR_SPACING_MB

        .word ovr_menu_name
        .byte ovr_menu_name_end - ovr_menu_name
        .word OVR_ASSET_SIZE
        .word ATTIC_OVR_MENU_ADDR
        .byte ATTIC_OVR_MENU_BANK, ATTIC_OVR_MENU_MB

        .word ovr_mag_name
        .byte ovr_mag_name_end - ovr_mag_name
        .word OVR_ASSET_SIZE
        .word ATTIC_OVR_MAG_ADDR
        .byte ATTIC_OVR_MAG_BANK, ATTIC_OVR_MAG_MB

        .word ovr_range_name
        .byte ovr_range_name_end - ovr_range_name
        .word OVR_ASSET_SIZE
        .word ATTIC_OVR_RANGE_ADDR
        .byte ATTIC_OVR_RANGE_BANK, ATTIC_OVR_RANGE_MB

        .word ovr_symm_name
        .byte ovr_symm_name_end - ovr_symm_name
        .word OVR_ASSET_SIZE
        .word ATTIC_OVR_SYMM_ADDR
        .byte ATTIC_OVR_SYMM_BANK, ATTIC_OVR_SYMM_MB

        .word ovr_text_name
        .byte ovr_text_name_end - ovr_text_name
        .word OVR_ASSET_SIZE
        .word ATTIC_OVR_TEXT_ADDR
        .byte ATTIC_OVR_TEXT_BANK, ATTIC_OVR_TEXT_MB

        .word ovr_shape_name
        .byte ovr_shape_name_end - ovr_shape_name
        .word OVR_ASSET_SIZE
        .word ATTIC_OVR_SHAPE_ADDR
        .byte ATTIC_OVR_SHAPE_BANK, ATTIC_OVR_SHAPE_MB

        .word ovr_iff_name
        .byte ovr_iff_name_end - ovr_iff_name
        .word OVR_IFF_ASSET_SIZE
        .word ATTIC_OVR_IFF_ADDR
        .byte ATTIC_OVR_IFF_BANK, ATTIC_OVR_IFF_MB

        .word ovr_palette_name
        .byte ovr_palette_name_end - ovr_palette_name
        .word OVR_ASSET_SIZE
        .word ATTIC_OVR_PALETTE_ADDR
        .byte ATTIC_OVR_PALETTE_BANK, ATTIC_OVR_PALETTE_MB

        .word ovr_grid_name
        .byte ovr_grid_name_end - ovr_grid_name
        .word OVR_ASSET_SIZE
        .word ATTIC_OVR_GRID_ADDR
        .byte ATTIC_OVR_GRID_BANK, ATTIC_OVR_GRID_MB

        .word ovr_curve_name
        .byte ovr_curve_name_end - ovr_curve_name
        .word OVR_ASSET_SIZE
        .word ATTIC_OVR_CURVE_ADDR
        .byte ATTIC_OVR_CURVE_BANK, ATTIC_OVR_CURVE_MB

        .word ovr_spare_name
        .byte ovr_spare_name_end - ovr_spare_name
        .word OVR_ASSET_SIZE
        .word ATTIC_OVR_SPARE_ADDR
        .byte ATTIC_OVR_SPARE_BANK, ATTIC_OVR_SPARE_MB

;---------------------------------------------------------------------------------------
; asset_load_to_attic
;
; Inputs are the asset_* variables below. Returns carry clear on success, carry set on
; failed KERNAL load. The disk file is a PRG; its two-byte load header is skipped when
; DMAing the body to Attic.
;---------------------------------------------------------------------------------------
asset_load_to_attic:
        lda #ASSET_LOAD_RETRIES
        sta asset_retries
_alt_attempt:
        lda #ASSET_STAGE_BANK           ; data bank for load target
        ldx #$00                        ; filename bank = resident bank 0
        jsr KERNAL_SETBNK
        lda #0
        ldx #8
        ldy #0
        jsr KERNAL_SETLFS
        lda asset_name_len
        ldx asset_name_ptr
        ldy asset_name_ptr+1
        jsr KERNAL_SETNAM
        lda #$40                        ; load to X/Y instead of PRG header address
        ldx #<ASSET_STAGE_ADDR
        ldy #>ASSET_STAGE_ADDR
        jsr KERNAL_LOAD
        bcc _alt_loaded
        dec asset_retries
        bne _alt_attempt
        sec
        rts

_alt_loaded:
        lda asset_size
        sta _alt_dma_count
        lda asset_size+1
        sta _alt_dma_count+1
        lda asset_dst_addr
        sta _alt_dma_dst
        lda asset_dst_addr+1
        sta _alt_dma_dst+1
        lda asset_dst_bank
        sta _alt_dma_dst_bank
        lda asset_dst_mb
        sta _alt_dma_dst_mb

        lda #$00
        sta $D707
        .byte $80, $00                  ; source megabyte = chip RAM
        .byte $81
_alt_dma_dst_mb:
        .byte $00                       ; destination megabyte (self-modified)
        .byte $00                       ; end of options
        .byte $00                       ; command = COPY
_alt_dma_count:
        .word 0                         ; body byte count (self-modified)
        .word ASSET_STAGE_ADDR + 2      ; skip PRG load-address header
        .byte ASSET_STAGE_BANK          ; source bank
_alt_dma_dst:
        .word 0                         ; destination address (self-modified)
_alt_dma_dst_bank:
        .byte 0                         ; destination bank (self-modified)
        .byte $00                       ; command high
        .word $0000                     ; modulo
        clc
        rts

uifont_name:
        .text "uifont"
uifont_name_end:

ovr_about_name:
        .text "ovr-about"
ovr_about_name_end:

ovr_filltype_name:
        .text "ovr-fill"
ovr_filltype_name_end:

ovr_file_name:
        .text "ovr-file"
ovr_file_name_end:

ovr_flood_name:
        .text "ovr-flood"
ovr_flood_name_end:

ovr_quit_name:
        .text "ovr-quit"
ovr_quit_name_end:

ovr_flip_name:
        .text "ovr-flip"
ovr_flip_name_end:

ovr_notimpl_name:
        .text "ovr-notimpl"
ovr_notimpl_name_end:

ovr_spacing_name:
        .text "ovr-spacing"
ovr_spacing_name_end:

ovr_menu_name:
        .text "ovr-menu"
ovr_menu_name_end:

ovr_mag_name:
        .text "ovr-mag"
ovr_mag_name_end:

ovr_range_name:
        .text "ovr-range"
ovr_range_name_end:

ovr_symm_name:
        .text "ovr-symmetry"
ovr_symm_name_end:

ovr_text_name:
        .text "ovr-text"
ovr_text_name_end:

ovr_shape_name:
        .text "ovr-shape"
ovr_shape_name_end:

ovr_spare_name:
        .text "ovr-spare"
ovr_spare_name_end:

ovr_iff_name:
        .text "ovr-iff"
ovr_iff_name_end:

ovr_palette_name:
        .text "ovr-palette"
ovr_palette_name_end:

ovr_grid_name:
        .text "ovr-grid"
ovr_grid_name_end:

ovr_curve_name:
        .text "ovr-curve"
ovr_curve_name_end:

asset_name_ptr:         .word 0
asset_name_len:         .byte 0
asset_size:             .word 0
asset_dst_addr:         .word 0
asset_dst_bank:         .byte 0
asset_dst_mb:           .byte 0
asset_retries:          .byte 0
asset_uifont_ready:     .byte 0
asset_ovr_about_ready:  .byte 0
asset_ovr_filltype_ready: .byte 0
asset_ovr_file_ready:   .byte 0
asset_ovr_flood_ready:  .byte 0
asset_ovr_quit_ready:   .byte 0
asset_ovr_flip_ready:   .byte 0
asset_ovr_notimpl_ready: .byte 0
asset_ovr_spacing_ready: .byte 0
asset_ovr_menu_ready:   .byte 0
asset_ovr_mag_ready:    .byte 0
asset_ovr_range_ready:  .byte 0
asset_ovr_symm_ready:   .byte 0
asset_ovr_text_ready:   .byte 0
asset_ovr_shape_ready:  .byte 0
asset_ovr_iff_ready:    .byte 0
asset_ovr_palette_ready: .byte 0
asset_ovr_grid_ready:   .byte 0
asset_ovr_curve_ready:  .byte 0
asset_ovr_spare_ready:  .byte 0
