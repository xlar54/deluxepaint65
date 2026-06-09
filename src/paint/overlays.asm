;=======================================================================================
; paint/overlays.asm - Resident overlay invokers.
;
; Overlays are boot-loaded into Attic slots by paint/assets.asm. Invokers DMA the chosen
; 4KB slot into the shared $A000 window and tail-jump into it. The overlay returns with
; RTS to the invoker's caller.
;=======================================================================================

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
