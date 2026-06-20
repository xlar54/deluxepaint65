;=======================================================================================
; paint/overlays.asm - Resident overlay invokers + persistent-mode manager.
;
; Overlays are boot-loaded into Attic slots by paint/assets.asm. Invokers DMA the chosen
; 4KB slot into the shared $A000 MODAL window and tail-jump into it. The overlay returns
; with RTS to the invoker's caller.
;
; The $B000 MODE window (OVR_MODE_WINDOW_*) is reserved for one persistent paint mode
; (magnify; later stencil/perspective). Modal overlays at $A000 never touch it. The one
; exception is the 8KB file requester, which spans $A000-$BFFF: its invoker first calls
; mode_leave_active so no mode depends on $B000 while it runs.
;=======================================================================================

;---------------------------------------------------------------------------------------
; mode_leave_active - deactivate any persistent paint mode before something claims
; memory the mode depends on (today: ovr-file spanning the $B000 mode window).
; Mode activity is derived from each mode's own state flag - single source of truth,
; no duplicate active-mode byte to fall out of sync. Extend as new modes arrive.
;---------------------------------------------------------------------------------------
mode_leave_active:
        lda mag_on              ; magnify (the only persistent mode today)
        ora mag_pick
        beq _mla_done
        jsr mag_leave
_mla_done:
        rts

;---------------------------------------------------------------------------------------
; ovr_mag_ensure - make sure the magnify MODE overlay occupies the $B000 window.
; Returns carry clear when present, carry set when the asset is missing.
; Cheap when already loaded (one flag test) - safe to call on every arming entry.
;---------------------------------------------------------------------------------------
ovr_mag_ensure:
        lda ovr_mag_loaded
        bne _ome_ok
        lda asset_ovr_mag_ready
        beq _ome_missing

        lda #$00
        sta $D707
        .byte $80, ATTIC_OVR_MAG_MB
        .byte $81, $00
        .byte $00
        .byte $00
        .word OVR_MODE_WINDOW_SIZE
        .word ATTIC_OVR_MAG_ADDR
        .byte ATTIC_OVR_MAG_BANK
        .word OVR_MODE_WINDOW_ADDR
        .byte $00
        .byte $00
        .word $0000

        lda #1
        sta ovr_mag_loaded
_ome_ok:
        clc
        rts
_ome_missing:
        sec
        rts

ovr_mag_loaded: .byte 0         ; 1 = ovr-mag currently occupies the $B000 mode window

;---------------------------------------------------------------------------------------
; ovr_about_invoke - open the About requester overlay if the asset loaded.
;---------------------------------------------------------------------------------------
ovr_about_invoke:
        lda asset_ovr_about_ready
        beq _oai_done

        lda #$00
        sta $D707
        .byte $80, ATTIC_OVR_ABOUT_MB
        .byte $81, $00
        .byte $00
        .byte $00
        .word OVR_WINDOW_SIZE
        .word ATTIC_OVR_ABOUT_ADDR
        .byte ATTIC_OVR_ABOUT_BANK
        .word OVR_WINDOW_ADDR
        .byte $00
        .byte $00
        .word $0000

        jmp OVR_WINDOW_ADDR
_oai_done:
        rts

;---------------------------------------------------------------------------------------
; ovr_filltype_invoke - open the Fill Type requester overlay if the asset loaded.
;---------------------------------------------------------------------------------------
ovr_filltype_invoke:
        lda asset_ovr_filltype_ready
        beq _ofti_done

        lda #$00
        sta $D707
        .byte $80, ATTIC_OVR_FILLTYPE_MB
        .byte $81, $00
        .byte $00
        .byte $00
        .word OVR_WINDOW_SIZE
        .word ATTIC_OVR_FILLTYPE_ADDR
        .byte ATTIC_OVR_FILLTYPE_BANK
        .word OVR_WINDOW_ADDR
        .byte $00
        .byte $00
        .word $0000

        jmp OVR_WINDOW_ADDR
_ofti_done:
        rts

;---------------------------------------------------------------------------------------
; ovr_quit_invoke - ask whether to save before quitting if the asset loaded.
; Returns quit_req_result = cancel/save/quit.
;---------------------------------------------------------------------------------------
ovr_quit_invoke:
        lda #QUIT_REQ_RESULT_CANCEL
        sta quit_req_result
        lda asset_ovr_quit_ready
        beq _oqi_done

        lda #$00
        sta $D707
        .byte $80, ATTIC_OVR_QUIT_MB
        .byte $81, $00
        .byte $00
        .byte $00
        .word OVR_WINDOW_SIZE
        .word ATTIC_OVR_QUIT_ADDR
        .byte ATTIC_OVR_QUIT_BANK
        .word OVR_WINDOW_ADDR
        .byte $00
        .byte $00
        .word $0000

        jmp OVR_WINDOW_ADDR
_oqi_done:
        rts

;---------------------------------------------------------------------------------------
; ovr_flip_invoke - choose and apply Picture>Flip if the asset loaded.
; Returns flip_req_result = cancel/ok.
;---------------------------------------------------------------------------------------
ovr_flip_invoke:
        lda #FLIP_REQ_RESULT_CANCEL
        sta flip_req_result
        lda asset_ovr_flip_ready
        beq _ofli_done

        lda #$00
        sta $D707
        .byte $80, ATTIC_OVR_FLIP_MB
        .byte $81, $00
        .byte $00
        .byte $00
        .word OVR_WINDOW_SIZE
        .word ATTIC_OVR_FLIP_ADDR
        .byte ATTIC_OVR_FLIP_BANK
        .word OVR_WINDOW_ADDR
        .byte $00
        .byte $00
        .word $0000

        jmp OVR_WINDOW_ADDR
_ofli_done:
        rts

;---------------------------------------------------------------------------------------
; ovr_notimpl_invoke - modal placeholder for menu commands not wired yet.
;---------------------------------------------------------------------------------------
ovr_curve_handler:
        lda asset_ovr_curve_ready
        beq _och_done
        lda #$00
        sta $D707
        .byte $80, ATTIC_OVR_CURVE_MB
        .byte $81, $00
        .byte $00
        .byte $00
        .word OVR_WINDOW_SIZE
        .word ATTIC_OVR_CURVE_ADDR
        .byte ATTIC_OVR_CURVE_BANK
        .word OVR_WINDOW_ADDR
        .byte $00
        .byte $00
        .word $0000
        jmp OVR_WINDOW_ADDR
_och_done:
        rts

ovr_grid_invoke:
        lda asset_ovr_grid_ready
        beq _ogi_done

        lda #$00
        sta $D707
        .byte $80, ATTIC_OVR_GRID_MB
        .byte $81, $00
        .byte $00
        .byte $00
        .word OVR_WINDOW_SIZE
        .word ATTIC_OVR_GRID_ADDR
        .byte ATTIC_OVR_GRID_BANK
        .word OVR_WINDOW_ADDR
        .byte $00
        .byte $00
        .word $0000

        jmp OVR_WINDOW_ADDR
_ogi_done:
        rts

ovr_spare_invoke:
        lda asset_ovr_spare_ready
        beq _ospi_done

        lda #$00
        sta $D707
        .byte $80, ATTIC_OVR_SPARE_MB
        .byte $81, $00
        .byte $00
        .byte $00
        .word OVR_WINDOW_SIZE
        .word ATTIC_OVR_SPARE_ADDR
        .byte ATTIC_OVR_SPARE_BANK
        .word OVR_WINDOW_ADDR
        .byte $00
        .byte $00
        .word $0000

        jmp OVR_WINDOW_ADDR
_ospi_done:
        rts

ovr_notimpl_invoke:
        lda asset_ovr_notimpl_ready
        beq _oni_done

        lda #$00
        sta $D707
        .byte $80, ATTIC_OVR_NOTIMPL_MB
        .byte $81, $00
        .byte $00
        .byte $00
        .word OVR_WINDOW_SIZE
        .word ATTIC_OVR_NOTIMPL_ADDR
        .byte ATTIC_OVR_NOTIMPL_BANK
        .word OVR_WINDOW_ADDR
        .byte $00
        .byte $00
        .word $0000

        jmp OVR_WINDOW_ADDR
_oni_done:
        rts

;---------------------------------------------------------------------------------------
; ovr_spacing_invoke - open the Spacing requester if the asset loaded.
;---------------------------------------------------------------------------------------
; Text tool transient calls: DMA the overlay in, jump to a fixed entry, RTS
; returns straight to the resident caller. Missing asset degrades to a no-op.
ovr_text_handler:
        lda asset_ovr_text_ready
        beq _otx_done
        jsr ovr_text_dma
        jmp OVR_WINDOW_ADDR
_otx_done:
        rts

ovr_text_hide:
        lda asset_ovr_text_ready
        beq _otxh_done
        jsr ovr_text_dma
        jmp OVR_WINDOW_ADDR+3
_otxh_done:
        rts

ovr_text_boot:
        lda asset_ovr_text_ready
        beq _otxb_done
        jsr ovr_text_dma
        jmp OVR_WINDOW_ADDR+6
_otxb_done:
        rts

; draw_ellipse_rotated - resident front for ovr-shape (the 32-vertex rotated
; renderer was evicted). The carry input (clear=outline / set=filled) passes
; through untouched - nothing here disturbs it. Missing asset degrades to the
; unrotated ellipse.
ellipse_angle_op:
        lda asset_ovr_shape_ready
        beq _eao_done
        jsr ovr_shape_dma
        jmp OVR_WINDOW_ADDR+3
_eao_done:
        rts

draw_ellipse_rotated:
        lda asset_ovr_shape_ready
        beq _der_fallback
        jsr ovr_shape_dma
        jmp OVR_WINDOW_ADDR
_der_fallback:
        jmp draw_ellipse

ovr_shape_dma:
        lda #$00
        sta $D707
        .byte $80, ATTIC_OVR_SHAPE_MB
        .byte $81, $00
        .byte $00
        .byte $00
        .word OVR_WINDOW_SIZE
        .word ATTIC_OVR_SHAPE_ADDR
        .byte ATTIC_OVR_SHAPE_BANK
        .word OVR_WINDOW_ADDR
        .byte $00
        .byte $00
        .word $0000
        rts

ovr_text_dma:
        lda #$00
        sta $D707
        .byte $80, ATTIC_OVR_TEXT_MB
        .byte $81, $00
        .byte $00
        .byte $00
        .word OVR_WINDOW_SIZE
        .word ATTIC_OVR_TEXT_ADDR
        .byte ATTIC_OVR_TEXT_BANK
        .word OVR_WINDOW_ADDR
        .byte $00
        .byte $00
        .word $0000
        rts

ovr_symmetry_invoke:
        lda asset_ovr_symm_ready
        beq _osy_done

        lda #$00
        sta $D707
        .byte $80, ATTIC_OVR_SYMM_MB
        .byte $81, $00
        .byte $00
        .byte $00
        .word OVR_WINDOW_SIZE
        .word ATTIC_OVR_SYMM_ADDR
        .byte ATTIC_OVR_SYMM_BANK
        .word OVR_WINDOW_ADDR
        .byte $00
        .byte $00
        .word $0000

        jmp OVR_WINDOW_ADDR
_osy_done:
        rts

ovr_spacing_invoke:
        lda asset_ovr_spacing_ready
        beq _osi_done

        lda #$00
        sta $D707
        .byte $80, ATTIC_OVR_SPACING_MB
        .byte $81, $00
        .byte $00
        .byte $00
        .word OVR_WINDOW_SIZE
        .word ATTIC_OVR_SPACING_ADDR
        .byte ATTIC_OVR_SPACING_BANK
        .word OVR_WINDOW_ADDR
        .byte $00
        .byte $00
        .word $0000

        jmp OVR_WINDOW_ADDR
_osi_done:
        rts

;---------------------------------------------------------------------------------------
; ovr_file_invoke - open the Load/Save requester overlay if the asset loaded.
; file_req_mode selects the title/action text before calling.
; This overlay is 8KB and owns $A000-$BFFF while it runs.
;---------------------------------------------------------------------------------------
ovr_file_invoke:
        lda #FILE_REQ_RESULT_CANCEL
        sta file_req_result
        lda asset_ovr_file_ready
        beq _ofi_done

        ; This 8KB overlay owns $A000-$BFFF, including the $B000 mode window -
        ; deactivate any persistent mode (e.g. magnify) before loading it, and
        ; mark the mode window trampled so the next magnify use re-DMAs ovr-mag.
        jsr mode_leave_active
        lda #0
        sta ovr_mag_loaded

        lda #$00
        sta $D707
        .byte $80, ATTIC_OVR_FILE_MB
        .byte $81, $00
        .byte $00
        .byte $00
        .word OVR_FILE_WINDOW_SIZE
        .word ATTIC_OVR_FILE_ADDR
        .byte ATTIC_OVR_FILE_BANK
        .word OVR_WINDOW_ADDR
        .byte $00
        .byte $00
        .word $0000

        jmp OVR_WINDOW_ADDR
_ofi_done:
        rts

;---------------------------------------------------------------------------------------
; ovr_iff_invoke - run the standard picture IFF load/save worker if the asset loaded.
; The regular file requester already collected file_name_buf/file_req_drive.
; This overlay is 4KB and owns only the modal window at $A000-$AFFF.
;---------------------------------------------------------------------------------------
ovr_iff_invoke:
        lda #FILE_REQ_RESULT_CANCEL
        sta file_req_result
        lda asset_ovr_iff_ready
        beq _oii_done

        lda #$00
        sta $D707
        .byte $80, ATTIC_OVR_IFF_MB
        .byte $81, $00
        .byte $00
        .byte $00
        .word OVR_IFF_WINDOW_SIZE
        .word ATTIC_OVR_IFF_ADDR
        .byte ATTIC_OVR_IFF_BANK
        .word OVR_WINDOW_ADDR
        .byte $00
        .byte $00
        .word $0000

        jmp OVR_WINDOW_ADDR
_oii_done:
        rts

;---------------------------------------------------------------------------------------
; ovr_palette_invoke - open Color>Palette if the asset loaded.
;---------------------------------------------------------------------------------------
ovr_palette_invoke:
        lda asset_ovr_palette_ready
        beq _opi_done

        lda #$00
        sta $D707
        .byte $80, ATTIC_OVR_PALETTE_MB
        .byte $81, $00
        .byte $00
        .byte $00
        .word OVR_WINDOW_SIZE
        .word ATTIC_OVR_PALETTE_ADDR
        .byte ATTIC_OVR_PALETTE_BANK
        .word OVR_WINDOW_ADDR
        .byte $00
        .byte $00
        .word $0000

        jmp OVR_WINDOW_ADDR
_opi_done:
        rts

;---------------------------------------------------------------------------------------
; ovr_menu_invoke - open the pull-down menu overlay. mu_idx = menu index (set by
; menu_bar_click before calling). Returns A = chosen CMD_* id (CMD_NONE if the
; asset is missing or the menu was dismissed).
;---------------------------------------------------------------------------------------
ovr_menu_invoke:
        lda asset_ovr_menu_ready
        beq _omi_missing

        lda #$00
        sta $D707
        .byte $80, ATTIC_OVR_MENU_MB
        .byte $81, $00
        .byte $00
        .byte $00
        .word OVR_WINDOW_SIZE
        .word ATTIC_OVR_MENU_ADDR
        .byte ATTIC_OVR_MENU_BANK
        .word OVR_WINDOW_ADDR
        .byte $00
        .byte $00
        .word $0000

        jmp OVR_WINDOW_ADDR     ; entry +0: menu_open -> A = command id
_omi_missing:
        lda #CMD_NONE
        rts

;---------------------------------------------------------------------------------------
; ovr_range_invoke - open the cycle-Range requester if the asset loaded.
; Ranges live resident (range_lo/range_hi/cur_range); the overlay edits them in place.
;---------------------------------------------------------------------------------------
ovr_range_invoke:
        lda asset_ovr_range_ready
        beq _ori_done

        lda #$00
        sta $D707
        .byte $80, ATTIC_OVR_RANGE_MB
        .byte $81, $00
        .byte $00
        .byte $00
        .word OVR_WINDOW_SIZE
        .word ATTIC_OVR_RANGE_ADDR
        .byte ATTIC_OVR_RANGE_BANK
        .word OVR_WINDOW_ADDR
        .byte $00
        .byte $00
        .word $0000

        jmp OVR_WINDOW_ADDR
_ori_done:
        rts

;---------------------------------------------------------------------------------------
; ovr_floodfill_invoke - run the flood fill worker overlay if the asset loaded.
; Resident tools set flood_* parameters before calling.
;---------------------------------------------------------------------------------------
ovr_floodfill_invoke:
        lda asset_ovr_flood_ready
        beq _offi_missing

        lda #$00
        sta $D707
        .byte $80, ATTIC_OVR_FLOOD_MB
        .byte $81, $00
        .byte $00
        .byte $00
        .word OVR_WINDOW_SIZE
        .word ATTIC_OVR_FLOOD_ADDR
        .byte ATTIC_OVR_FLOOD_BANK
        .word OVR_WINDOW_ADDR
        .byte $00
        .byte $00
        .word $0000

        jmp OVR_WINDOW_ADDR
_offi_missing:
        sec
        rts
