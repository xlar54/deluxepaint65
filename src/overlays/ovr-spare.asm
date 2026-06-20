;=======================================================================================
; Spare page requester overlay (Picture>Spare; manual Reference p.215).
;
; A button panel for the spare-page operations. Swap/Copy/Delete call the resident
; spare_* routines; Merge Front/Back stage the spare into $50000 via spare_prep_merge
; (resident) then run the per-pixel composite here, chip-to-chip ($50000 -> $40000).
;
; Page ops run AFTER the requester is torn down (modal_restore_under first), like
; ovr-flip, so restoring the save-under can't undo the merge in the panel's footprint.
; All spare state is resident (this window's RAM resets on every DMA).
;=======================================================================================

        .cpu "45gs02"
        .include "../../target/main.lbl"

        * = OVR_WINDOW_ADDR

SP_S = $FC                      ; merge source pointer ($50000)  [PTR; free in-loop]
SP_D = $F8                      ; merge dest pointer   ($40000)

SPQ_X        = 80
SPQ_Y        = 38
SPQ_W        = 176
SPQ_H        = 124
SPQ_BTN_X    = SPQ_X + 12
SPQ_BTN_W    = 152
SPQ_BTN_H    = 12
SPQ_SWAP_Y   = SPQ_Y + 22
SPQ_COPY_Y   = SPQ_Y + 36
SPQ_MF_Y     = SPQ_Y + 50
SPQ_MB_Y     = SPQ_Y + 64
SPQ_DEL_Y    = SPQ_Y + 78
SPQ_CAN_Y    = SPQ_Y + 92
SPQ_STATUS_Y = SPQ_Y + 108

SPQ_TEXT .macro str, x, y
        lda #<\str
        sta $FA
        lda #>\str
        sta $FB
        lda #<(\x)
        sta modal_text_x
        lda #>(\x)
        sta modal_text_x+1
        lda #\y
        sta modal_text_y
        lda #0
        sta modal_text_col
        jsr modal_draw_text_zp
.endmacro

SPQ_BOX .macro x, y, w, h, face
        lda #<(\x)
        sta modal_x
        lda #>(\x)
        sta modal_x+1
        lda #\y
        sta modal_y
        lda #<(\w)
        sta modal_w
        lda #>(\w)
        sta modal_w+1
        lda #\h
        sta modal_h
        lda #\face
        sta modal_face_col
        lda #BTN_LIGHT
        sta modal_light_col
        lda #0
        sta modal_dark_col
        jsr modal_bevel_box
.endmacro

SPQ_HIT .macro y
        lda #SPQ_BTN_X
        sta spq_hit_x
        lda #\y
        sta spq_hit_y
        lda #SPQ_BTN_W
        sta spq_hit_w
        lda #SPQ_BTN_H
        sta spq_hit_h
        jsr spq_hit_box
.endmacro

;---------------------------------------------------------------------------------------
; Entry
;---------------------------------------------------------------------------------------
ovr_spare_main:
        lda #0
        sta clip_enable
        sta spq_confirm

        jsr spq_set_outer
        jsr modal_save_under
        jsr spq_draw

spq_loop:
        jsr mouse_poll
        jsr pointer_position
        jsr wait_raster

        lda KEY_ASCII
        beq spq_mouse
        cmp #$1B                ; ESC = cancel
        beq spq_cancel_key
        bra spq_mouse
spq_cancel_key:
        lda #0
        sta KEY_ASCII
        jmp spq_cancel

spq_mouse:
        lda mouse_left_click
        beq spq_loop

        #SPQ_HIT SPQ_SWAP_Y
        bcs spq_do_swap
        #SPQ_HIT SPQ_COPY_Y
        bcs spq_do_copy
        #SPQ_HIT SPQ_MF_Y
        bcs spq_do_mfront
        #SPQ_HIT SPQ_MB_Y
        bcs spq_do_mback
        #SPQ_HIT SPQ_DEL_Y
        bcs spq_do_delete
        #SPQ_HIT SPQ_CAN_Y
        bcs spq_cancel
        bra spq_loop

;---------------------------------------------------------------------------------------
; Actions. Each tears the requester down first (so modal_restore_under cannot revert
; a page op inside the panel footprint), then calls the resident worker.
;---------------------------------------------------------------------------------------
spq_do_swap:
        jsr spq_close
        jmp spare_swap
spq_do_copy:
        jsr spq_close
        jmp spare_copy_to_spare
spq_do_mfront:
        jsr spq_close
        lda spare_bg            ; Front: spare over current; spare_bg is transparent
        sta spq_trans
        lda #0
        sta spq_back
        jmp spq_merge
spq_do_mback:
        jsr spq_close
        lda cur_bg              ; Back: spare behind; current bg shows the spare through
        sta spq_trans
        lda #1
        sta spq_back
        jmp spq_merge
spq_do_delete:
        lda spq_confirm
        bne _spq_del_go
        lda #1                  ; first click arms; status line asks to confirm
        sta spq_confirm
        #SPQ_TEXT spq_s_confirm, SPQ_X + 8, SPQ_STATUS_Y
        jmp spq_loop
_spq_del_go:
        jsr spq_close
        jmp spare_delete

spq_cancel:
        jsr spq_close
        rts

;---------------------------------------------------------------------------------------
spq_close:
        jsr spq_set_outer
        jsr modal_restore_under
        jmp modal_wait_left_release

spq_set_outer:
        lda #<SPQ_X
        sta modal_x
        lda #>SPQ_X
        sta modal_x+1
        lda #SPQ_Y
        sta modal_y
        lda #<SPQ_W
        sta modal_w
        lda #>SPQ_W
        sta modal_w+1
        lda #SPQ_H
        sta modal_h
        rts

spq_draw:
        #SPQ_BOX SPQ_X, SPQ_Y, SPQ_W, SPQ_H, 2
        #SPQ_TEXT spq_title, SPQ_X + 10, SPQ_Y + 8
        #SPQ_BOX SPQ_BTN_X, SPQ_SWAP_Y, SPQ_BTN_W, SPQ_BTN_H, 2
        #SPQ_TEXT spq_s_swap, SPQ_BTN_X + 8, SPQ_SWAP_Y + 2
        #SPQ_BOX SPQ_BTN_X, SPQ_COPY_Y, SPQ_BTN_W, SPQ_BTN_H, 2
        #SPQ_TEXT spq_s_copy, SPQ_BTN_X + 8, SPQ_COPY_Y + 2
        #SPQ_BOX SPQ_BTN_X, SPQ_MF_Y, SPQ_BTN_W, SPQ_BTN_H, 2
        #SPQ_TEXT spq_s_mfront, SPQ_BTN_X + 8, SPQ_MF_Y + 2
        #SPQ_BOX SPQ_BTN_X, SPQ_MB_Y, SPQ_BTN_W, SPQ_BTN_H, 2
        #SPQ_TEXT spq_s_mback, SPQ_BTN_X + 8, SPQ_MB_Y + 2
        #SPQ_BOX SPQ_BTN_X, SPQ_DEL_Y, SPQ_BTN_W, SPQ_BTN_H, 2
        #SPQ_TEXT spq_s_delete, SPQ_BTN_X + 8, SPQ_DEL_Y + 2
        #SPQ_BOX SPQ_BTN_X, SPQ_CAN_Y, SPQ_BTN_W, SPQ_BTN_H, 2
        #SPQ_TEXT spq_s_cancel, SPQ_BTN_X + 8, SPQ_CAN_Y + 2
        rts

;---------------------------------------------------------------------------------------
; spq_merge - per-pixel composite of the spare (now in $50000) onto $40000.
; spq_trans = transparent index; spq_back = 0 front / 1 back. 250 pages x 256 bytes.
;---------------------------------------------------------------------------------------
spq_merge:
        jsr spare_prep_merge            ; undo capture, materialise, spare -> $50000
        lda #$00
        sta SP_S
        sta SP_S+1
        lda #$05                        ; $50000 -> bank 5
        sta SP_S+2
        lda #$00
        sta SP_S+3
        lda #$00
        sta SP_D
        sta SP_D+1
        lda #$04                        ; $40000 -> bank 4
        sta SP_D+2
        lda #$00
        sta SP_D+3
        ldx #250
_spq_pg:
        ldz #0
_spq_px:
        lda spq_back
        bne _spq_back
        lda [SP_S],z                    ; FRONT: write spare where it is not transparent
        cmp spq_trans
        beq _spq_skip
        sta [SP_D],z
        bra _spq_skip
_spq_back:
        lda [SP_D],z                    ; BACK: where the current pixel is transparent,
        cmp spq_trans                   ;       let the spare show through
        bne _spq_skip
        lda [SP_S],z
        sta [SP_D],z
_spq_skip:
        inz
        bne _spq_px
        inc SP_S+1
        inc SP_D+1
        dex
        bne _spq_pg
        jmp spare_finish_merge

;---------------------------------------------------------------------------------------
spq_hit_box:
        lda mouse_x+1
        bne _shb_no
        lda mouse_x
        cmp spq_hit_x
        bcc _shb_no
        lda spq_hit_x
        clc
        adc spq_hit_w
        sta spq_hit_end
        lda mouse_x
        cmp spq_hit_end
        bcs _shb_no
        lda mouse_y
        cmp spq_hit_y
        bcc _shb_no
        lda spq_hit_y
        clc
        adc spq_hit_h
        sta spq_hit_end
        lda mouse_y
        cmp spq_hit_end
        bcs _shb_no
        sec
        rts
_shb_no:
        clc
        rts

spq_title:     .text "Spare Page", 0
spq_s_swap:    .text "Swap (j)", 0
spq_s_copy:    .text "Copy to Spare", 0
spq_s_mfront:  .text "Merge in Front", 0
spq_s_mback:   .text "Merge in Back", 0
spq_s_delete:  .text "Delete This Page", 0
spq_s_cancel:  .text "Cancel", 0
spq_s_confirm: .text "Click Delete again", 0

spq_trans:     .byte 0
spq_back:      .byte 0
spq_confirm:   .byte 0
spq_hit_x:     .byte 0
spq_hit_y:     .byte 0
spq_hit_w:     .byte 0
spq_hit_h:     .byte 0
spq_hit_end:   .byte 0

        .cerror * > OVR_WINDOW_ADDR + OVR_WINDOW_SIZE, "spare overlay exceeds OVR_WINDOW_SIZE"
        .fill OVR_WINDOW_ADDR + OVR_WINDOW_SIZE - *, 0
