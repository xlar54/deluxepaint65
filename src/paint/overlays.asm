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
