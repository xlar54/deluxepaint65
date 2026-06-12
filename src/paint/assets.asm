;=======================================================================================
; Boot asset loading.
;
; Small resident loader patterned after mega-simcity: KERNAL-LOAD a PRG into a
; chip-RAM staging buffer, then enhanced-DMA the PRG body into an Attic slot.
; Keep KERNAL calls here at boot, before 40MHz/video setup.
;=======================================================================================

ASSET_LOAD_RETRIES = 3

assets_boot_load:
        jsr asset_load_uifont
        bcs _abl_uifont_done
        lda #1
        sta asset_uifont_ready
        bra _abl_about
_abl_uifont_done:
        lda #0
        sta asset_uifont_ready
_abl_about:
        jsr asset_load_ovr_about
        bcs _abl_about_failed
        lda #1
        sta asset_ovr_about_ready
        bra _abl_filltype
_abl_about_failed:
        lda #0
        sta asset_ovr_about_ready
_abl_filltype:
        jsr asset_load_ovr_filltype
        bcs _abl_filltype_failed
        lda #1
        sta asset_ovr_filltype_ready
        bra _abl_file
_abl_filltype_failed:
        lda #0
        sta asset_ovr_filltype_ready
_abl_file:
        jsr asset_load_ovr_file
        bcs _abl_file_failed
        lda #1
        sta asset_ovr_file_ready
        bra _abl_flood
_abl_file_failed:
        lda #0
        sta asset_ovr_file_ready
_abl_flood:
        jsr asset_load_ovr_flood
        bcs _abl_flood_failed
        lda #1
        sta asset_ovr_flood_ready
        bra _abl_quit
_abl_flood_failed:
        lda #0
        sta asset_ovr_flood_ready
_abl_quit:
        jsr asset_load_ovr_quit
        bcs _abl_quit_failed
        lda #1
        sta asset_ovr_quit_ready
        bra _abl_flip
_abl_quit_failed:
        lda #0
        sta asset_ovr_quit_ready
_abl_flip:
        jsr asset_load_ovr_flip
        bcs _abl_flip_failed
        lda #1
        sta asset_ovr_flip_ready
        bra _abl_notimpl
_abl_flip_failed:
        lda #0
        sta asset_ovr_flip_ready
_abl_notimpl:
        jsr asset_load_ovr_notimpl
        bcs _abl_notimpl_failed
        lda #1
        sta asset_ovr_notimpl_ready
        bra _abl_spacing
_abl_notimpl_failed:
        lda #0
        sta asset_ovr_notimpl_ready
_abl_spacing:
        jsr asset_load_ovr_spacing
        bcs _abl_spacing_failed
        lda #1
        sta asset_ovr_spacing_ready
        bra _abl_menu
_abl_spacing_failed:
        lda #0
        sta asset_ovr_spacing_ready
_abl_menu:
        jsr asset_load_ovr_menu
        bcs _abl_menu_failed
        lda #1
        sta asset_ovr_menu_ready
        bra _abl_mag
_abl_menu_failed:
        lda #0
        sta asset_ovr_menu_ready
_abl_mag:
        jsr asset_load_ovr_mag
        bcs _abl_mag_failed
        lda #1
        sta asset_ovr_mag_ready
        bra _abl_range
_abl_mag_failed:
        lda #0
        sta asset_ovr_mag_ready
_abl_range:
        jsr asset_load_ovr_range
        bcs _abl_range_failed
        lda #1
        sta asset_ovr_range_ready
        bra _abl_symm
_abl_range_failed:
        lda #0
        sta asset_ovr_range_ready
_abl_symm:
        jsr asset_load_ovr_symm
        bcs _abl_symm_failed
        lda #1
        sta asset_ovr_symm_ready
        bra _abl_text
_abl_symm_failed:
        lda #0
        sta asset_ovr_symm_ready
_abl_text:
        jsr asset_load_ovr_text
        bcs _abl_text_failed
        lda #1
        sta asset_ovr_text_ready
        rts
_abl_text_failed:
        lda #0
        sta asset_ovr_text_ready
        rts

asset_load_uifont:
        lda #<uifont_name
        sta asset_name_ptr
        lda #>uifont_name
        sta asset_name_ptr+1
        lda #uifont_name_end - uifont_name
        sta asset_name_len
        lda #<UI_FONT_ASSET_SIZE
        sta asset_size
        lda #>UI_FONT_ASSET_SIZE
        sta asset_size+1
        lda #<ATTIC_UI_FONT_ADDR
        sta asset_dst_addr
        lda #>ATTIC_UI_FONT_ADDR
        sta asset_dst_addr+1
        lda #ATTIC_UI_FONT_BANK
        sta asset_dst_bank
        lda #ATTIC_UI_FONT_MB
        sta asset_dst_mb
        jmp asset_load_to_attic

asset_load_ovr_about:
        lda #<ovr_about_name
        sta asset_name_ptr
        lda #>ovr_about_name
        sta asset_name_ptr+1
        lda #ovr_about_name_end - ovr_about_name
        sta asset_name_len
        lda #<OVR_ASSET_SIZE
        sta asset_size
        lda #>OVR_ASSET_SIZE
        sta asset_size+1
        lda #<ATTIC_OVR_ABOUT_ADDR
        sta asset_dst_addr
        lda #>ATTIC_OVR_ABOUT_ADDR
        sta asset_dst_addr+1
        lda #ATTIC_OVR_ABOUT_BANK
        sta asset_dst_bank
        lda #ATTIC_OVR_ABOUT_MB
        sta asset_dst_mb
        jmp asset_load_to_attic

asset_load_ovr_filltype:
        lda #<ovr_filltype_name
        sta asset_name_ptr
        lda #>ovr_filltype_name
        sta asset_name_ptr+1
        lda #ovr_filltype_name_end - ovr_filltype_name
        sta asset_name_len
        lda #<OVR_ASSET_SIZE
        sta asset_size
        lda #>OVR_ASSET_SIZE
        sta asset_size+1
        lda #<ATTIC_OVR_FILLTYPE_ADDR
        sta asset_dst_addr
        lda #>ATTIC_OVR_FILLTYPE_ADDR
        sta asset_dst_addr+1
        lda #ATTIC_OVR_FILLTYPE_BANK
        sta asset_dst_bank
        lda #ATTIC_OVR_FILLTYPE_MB
        sta asset_dst_mb
        jmp asset_load_to_attic

asset_load_ovr_file:
        lda #<ovr_file_name
        sta asset_name_ptr
        lda #>ovr_file_name
        sta asset_name_ptr+1
        lda #ovr_file_name_end - ovr_file_name
        sta asset_name_len
        lda #<OVR_FILE_ASSET_SIZE
        sta asset_size
        lda #>OVR_FILE_ASSET_SIZE
        sta asset_size+1
        lda #<ATTIC_OVR_FILE_ADDR
        sta asset_dst_addr
        lda #>ATTIC_OVR_FILE_ADDR
        sta asset_dst_addr+1
        lda #ATTIC_OVR_FILE_BANK
        sta asset_dst_bank
        lda #ATTIC_OVR_FILE_MB
        sta asset_dst_mb
        jmp asset_load_to_attic

asset_load_ovr_flood:
        lda #<ovr_flood_name
        sta asset_name_ptr
        lda #>ovr_flood_name
        sta asset_name_ptr+1
        lda #ovr_flood_name_end - ovr_flood_name
        sta asset_name_len
        lda #<OVR_ASSET_SIZE
        sta asset_size
        lda #>OVR_ASSET_SIZE
        sta asset_size+1
        lda #<ATTIC_OVR_FLOOD_ADDR
        sta asset_dst_addr
        lda #>ATTIC_OVR_FLOOD_ADDR
        sta asset_dst_addr+1
        lda #ATTIC_OVR_FLOOD_BANK
        sta asset_dst_bank
        lda #ATTIC_OVR_FLOOD_MB
        sta asset_dst_mb
        jmp asset_load_to_attic

asset_load_ovr_quit:
        lda #<ovr_quit_name
        sta asset_name_ptr
        lda #>ovr_quit_name
        sta asset_name_ptr+1
        lda #ovr_quit_name_end - ovr_quit_name
        sta asset_name_len
        lda #<OVR_ASSET_SIZE
        sta asset_size
        lda #>OVR_ASSET_SIZE
        sta asset_size+1
        lda #<ATTIC_OVR_QUIT_ADDR
        sta asset_dst_addr
        lda #>ATTIC_OVR_QUIT_ADDR
        sta asset_dst_addr+1
        lda #ATTIC_OVR_QUIT_BANK
        sta asset_dst_bank
        lda #ATTIC_OVR_QUIT_MB
        sta asset_dst_mb
        jmp asset_load_to_attic

asset_load_ovr_flip:
        lda #<ovr_flip_name
        sta asset_name_ptr
        lda #>ovr_flip_name
        sta asset_name_ptr+1
        lda #ovr_flip_name_end - ovr_flip_name
        sta asset_name_len
        lda #<OVR_ASSET_SIZE
        sta asset_size
        lda #>OVR_ASSET_SIZE
        sta asset_size+1
        lda #<ATTIC_OVR_FLIP_ADDR
        sta asset_dst_addr
        lda #>ATTIC_OVR_FLIP_ADDR
        sta asset_dst_addr+1
        lda #ATTIC_OVR_FLIP_BANK
        sta asset_dst_bank
        lda #ATTIC_OVR_FLIP_MB
        sta asset_dst_mb
        jmp asset_load_to_attic

asset_load_ovr_notimpl:
        lda #<ovr_notimpl_name
        sta asset_name_ptr
        lda #>ovr_notimpl_name
        sta asset_name_ptr+1
        lda #ovr_notimpl_name_end - ovr_notimpl_name
        sta asset_name_len
        lda #<OVR_ASSET_SIZE
        sta asset_size
        lda #>OVR_ASSET_SIZE
        sta asset_size+1
        lda #<ATTIC_OVR_NOTIMPL_ADDR
        sta asset_dst_addr
        lda #>ATTIC_OVR_NOTIMPL_ADDR
        sta asset_dst_addr+1
        lda #ATTIC_OVR_NOTIMPL_BANK
        sta asset_dst_bank
        lda #ATTIC_OVR_NOTIMPL_MB
        sta asset_dst_mb
        jmp asset_load_to_attic

asset_load_ovr_spacing:
        lda #<ovr_spacing_name
        sta asset_name_ptr
        lda #>ovr_spacing_name
        sta asset_name_ptr+1
        lda #ovr_spacing_name_end - ovr_spacing_name
        sta asset_name_len
        lda #<OVR_ASSET_SIZE
        sta asset_size
        lda #>OVR_ASSET_SIZE
        sta asset_size+1
        lda #<ATTIC_OVR_SPACING_ADDR
        sta asset_dst_addr
        lda #>ATTIC_OVR_SPACING_ADDR
        sta asset_dst_addr+1
        lda #ATTIC_OVR_SPACING_BANK
        sta asset_dst_bank
        lda #ATTIC_OVR_SPACING_MB
        sta asset_dst_mb
        jmp asset_load_to_attic

asset_load_ovr_symm:
        lda #<ovr_symm_name
        sta asset_name_ptr
        lda #>ovr_symm_name
        sta asset_name_ptr+1
        lda #ovr_symm_name_end - ovr_symm_name
        sta asset_name_len
        lda #<OVR_ASSET_SIZE
        sta asset_size
        lda #>OVR_ASSET_SIZE
        sta asset_size+1
        lda #<ATTIC_OVR_SYMM_ADDR
        sta asset_dst_addr
        lda #>ATTIC_OVR_SYMM_ADDR
        sta asset_dst_addr+1
        lda #ATTIC_OVR_SYMM_BANK
        sta asset_dst_bank
        lda #ATTIC_OVR_SYMM_MB
        sta asset_dst_mb
        jmp asset_load_to_attic

asset_load_ovr_text:
        lda #<ovr_text_name
        sta asset_name_ptr
        lda #>ovr_text_name
        sta asset_name_ptr+1
        lda #ovr_text_name_end - ovr_text_name
        sta asset_name_len
        lda #<OVR_ASSET_SIZE
        sta asset_size
        lda #>OVR_ASSET_SIZE
        sta asset_size+1
        lda #<ATTIC_OVR_TEXT_ADDR
        sta asset_dst_addr
        lda #>ATTIC_OVR_TEXT_ADDR
        sta asset_dst_addr+1
        lda #ATTIC_OVR_TEXT_BANK
        sta asset_dst_bank
        lda #ATTIC_OVR_TEXT_MB
        sta asset_dst_mb
        jmp asset_load_to_attic

asset_load_ovr_menu:
        lda #<ovr_menu_name
        sta asset_name_ptr
        lda #>ovr_menu_name
        sta asset_name_ptr+1
        lda #ovr_menu_name_end - ovr_menu_name
        sta asset_name_len
        lda #<OVR_ASSET_SIZE
        sta asset_size
        lda #>OVR_ASSET_SIZE
        sta asset_size+1
        lda #<ATTIC_OVR_MENU_ADDR
        sta asset_dst_addr
        lda #>ATTIC_OVR_MENU_ADDR
        sta asset_dst_addr+1
        lda #ATTIC_OVR_MENU_BANK
        sta asset_dst_bank
        lda #ATTIC_OVR_MENU_MB
        sta asset_dst_mb
        jmp asset_load_to_attic

asset_load_ovr_mag:
        lda #<ovr_mag_name
        sta asset_name_ptr
        lda #>ovr_mag_name
        sta asset_name_ptr+1
        lda #ovr_mag_name_end - ovr_mag_name
        sta asset_name_len
        lda #<OVR_ASSET_SIZE
        sta asset_size
        lda #>OVR_ASSET_SIZE
        sta asset_size+1
        lda #<ATTIC_OVR_MAG_ADDR
        sta asset_dst_addr
        lda #>ATTIC_OVR_MAG_ADDR
        sta asset_dst_addr+1
        lda #ATTIC_OVR_MAG_BANK
        sta asset_dst_bank
        lda #ATTIC_OVR_MAG_MB
        sta asset_dst_mb
        jmp asset_load_to_attic

asset_load_ovr_range:
        lda #<ovr_range_name
        sta asset_name_ptr
        lda #>ovr_range_name
        sta asset_name_ptr+1
        lda #ovr_range_name_end - ovr_range_name
        sta asset_name_len
        lda #<OVR_ASSET_SIZE
        sta asset_size
        lda #>OVR_ASSET_SIZE
        sta asset_size+1
        lda #<ATTIC_OVR_RANGE_ADDR
        sta asset_dst_addr
        lda #>ATTIC_OVR_RANGE_ADDR
        sta asset_dst_addr+1
        lda #ATTIC_OVR_RANGE_BANK
        sta asset_dst_bank
        lda #ATTIC_OVR_RANGE_MB
        sta asset_dst_mb
        jmp asset_load_to_attic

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
