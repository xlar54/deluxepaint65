;=======================================================================================
; Symmetry requester overlay (manual p.204, Fig 8.15 - Point pane).
;
; Right-clicking the Symmetry tool opens this requester. Mirror duplicates each
; painted point as a mirror image; Cyclic duplicates it rotated around the centre.
; Order picks 1, 2 or 4 symmetry points. Place closes the requester and arms a
; centre pick: the next canvas click re-centres the symmetry (sym_place_update).
; Tile symmetry is not implemented yet.
;
; All committed state is resident (sym_mode/sym_order/sym_place in paint/state.asm);
; this window only holds code, layout and temp copies (overlay RAM resets on DMA).
;=======================================================================================

        .cpu "45gs02"
        .include "../../target/main.lbl"

        * = OVR_WINDOW_ADDR

SYQ_X         = 66
SYQ_Y         = 48
SYQ_W         = 168
SYQ_H         = 96
SYQ_MIRROR_Y  = SYQ_Y + 24
SYQ_CYCLIC_Y  = SYQ_MIRROR_Y + 12
SYQ_ORDER_Y   = SYQ_CYCLIC_Y + 14
SYQ_ROW_H     = 10
SYQ_MARK_X    = SYQ_X + 12
SYQ_LABEL_X   = SYQ_X + 38
SYQ_OVAL_X    = SYQ_X + 70
SYQ_OVAL_W    = 24
SYQ_BTN_Y     = SYQ_Y + 76
SYQ_BTN_H     = 12
SYQ_PLACE_X   = SYQ_X + 8
SYQ_PLACE_W   = 48
SYQ_CANCEL_X  = SYQ_X + 62
SYQ_CANCEL_W  = 52
SYQ_OK_X      = SYQ_X + 122
SYQ_OK_W      = 38

SYQ_TEXT .macro str, x, y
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

SYQ_BOX .macro x, y, w, h, face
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

SYQ_HIT .macro x, y, w, h
        lda #\x
        sta syq_hit_x
        lda #\y
        sta syq_hit_y
        lda #\w
        sta syq_hit_w
        lda #\h
        sta syq_hit_h
        jsr syq_hit_box
.endmacro

;---------------------------------------------------------------------------------------
; Entry
;---------------------------------------------------------------------------------------
ovr_symmetry_main:
        lda #0
        sta clip_enable

        lda sym_mode
        sta syq_mode_tmp
        lda sym_order
        sta syq_order_tmp

        jsr syq_set_outer
        jsr modal_save_under
        jsr syq_draw_all

syq_loop:
        jsr mouse_poll
        jsr pointer_position
        jsr wait_raster

        lda KEY_ASCII
        beq syq_mouse
        cmp #$1B                ; ESC = cancel
        beq syq_cancel_key
        cmp #$0D                ; RETURN = OK
        beq syq_ok_key
        bra syq_mouse
syq_cancel_key:
        lda #0
        sta KEY_ASCII
        bra syq_close
syq_ok_key:
        lda #0
        sta KEY_ASCII
        jsr syq_commit
        bra syq_close

syq_mouse:
        lda mouse_left_click
        beq syq_loop

        #SYQ_HIT SYQ_OK_X, SYQ_BTN_Y, SYQ_OK_W, SYQ_BTN_H
        bcc _syq_chk_place
        jsr syq_commit
        bra syq_close
_syq_chk_place:
        #SYQ_HIT SYQ_PLACE_X, SYQ_BTN_Y, SYQ_PLACE_W, SYQ_BTN_H
        bcc _syq_chk_cancel
        jsr syq_commit          ; Place commits the pane, then arms the pick
        lda #1
        sta sym_place
        bra syq_close
_syq_chk_cancel:
        #SYQ_HIT SYQ_CANCEL_X, SYQ_BTN_Y, SYQ_CANCEL_W, SYQ_BTN_H
        bcs syq_close

        jsr syq_hit_rows
        bcc syq_loop
        jsr syq_draw_all
        bra syq_loop

syq_close:
        jsr syq_set_outer
        jsr modal_restore_under
        jsr modal_wait_left_release
        rts

syq_commit:
        lda syq_mode_tmp
        sta sym_mode
        lda syq_order_tmp
        sta sym_order
        rts

syq_set_outer:
        lda #<SYQ_X
        sta modal_x
        lda #>SYQ_X
        sta modal_x+1
        lda #SYQ_Y
        sta modal_y
        lda #<SYQ_W
        sta modal_w
        lda #>SYQ_W
        sta modal_w+1
        lda #SYQ_H
        sta modal_h
        rts

;---------------------------------------------------------------------------------------
; Drawing
;---------------------------------------------------------------------------------------
syq_draw_all:
        #SYQ_BOX SYQ_X, SYQ_Y, SYQ_W, SYQ_H, 2
        #SYQ_TEXT syq_title, SYQ_X + 52, SYQ_Y + 8

        lda syq_mode_tmp
        bne _sda_mi_unsel
        #SYQ_TEXT syq_selected, SYQ_MARK_X, SYQ_MIRROR_Y
        bra _sda_mi_label
_sda_mi_unsel:
        #SYQ_TEXT syq_unselected, SYQ_MARK_X, SYQ_MIRROR_Y
_sda_mi_label:
        #SYQ_TEXT syq_mirror, SYQ_LABEL_X, SYQ_MIRROR_Y

        lda syq_mode_tmp
        beq _sda_cy_unsel
        #SYQ_TEXT syq_selected, SYQ_MARK_X, SYQ_CYCLIC_Y
        bra _sda_cy_label
_sda_cy_unsel:
        #SYQ_TEXT syq_unselected, SYQ_MARK_X, SYQ_CYCLIC_Y
_sda_cy_label:
        #SYQ_TEXT syq_cyclic, SYQ_LABEL_X, SYQ_CYCLIC_Y

        #SYQ_TEXT syq_order, SYQ_MARK_X, SYQ_ORDER_Y
        #SYQ_BOX SYQ_OVAL_X, SYQ_ORDER_Y - 1, SYQ_OVAL_W, SYQ_ROW_H, 2
        jsr syq_draw_order_value

        #SYQ_BOX SYQ_PLACE_X, SYQ_BTN_Y, SYQ_PLACE_W, SYQ_BTN_H, 2
        #SYQ_TEXT syq_place, SYQ_PLACE_X + 4, SYQ_BTN_Y + 2
        #SYQ_BOX SYQ_CANCEL_X, SYQ_BTN_Y, SYQ_CANCEL_W, SYQ_BTN_H, 2
        #SYQ_TEXT syq_cancel, SYQ_CANCEL_X + 2, SYQ_BTN_Y + 2
        #SYQ_BOX SYQ_OK_X, SYQ_BTN_Y, SYQ_OK_W, SYQ_BTN_H, 2
        #SYQ_TEXT syq_ok, SYQ_OK_X + 11, SYQ_BTN_Y + 2
        rts

syq_draw_order_value:
        ldx syq_order_tmp       ; orders 1..6 -> string index 0..5
        dex
        lda syq_num_lo,x
        sta $FA
        lda syq_num_hi,x
        sta $FB
        lda #<(SYQ_OVAL_X + 8)
        sta modal_text_x
        lda #>(SYQ_OVAL_X + 8)
        sta modal_text_x+1
        lda #SYQ_ORDER_Y
        sta modal_text_y
        lda #0
        sta modal_text_col
        jmp modal_draw_text_zp

;---------------------------------------------------------------------------------------
; Mouse hit handling
;---------------------------------------------------------------------------------------
syq_hit_rows:
        lda mouse_y
        cmp #SYQ_MIRROR_Y
        bcc _shr_no
        cmp #(SYQ_MIRROR_Y + SYQ_ROW_H)
        bcs _shr_cyclic
        lda #SYM_MODE_MIRROR
        sta syq_mode_tmp
        bra _shr_yes

_shr_cyclic:
        cmp #SYQ_CYCLIC_Y
        bcc _shr_no
        cmp #(SYQ_CYCLIC_Y + SYQ_ROW_H)
        bcs _shr_order
        lda #SYM_MODE_CYCLIC
        sta syq_mode_tmp
        bra _shr_yes

_shr_order:
        cmp #(SYQ_ORDER_Y - 1)
        bcc _shr_no
        cmp #(SYQ_ORDER_Y + SYQ_ROW_H)
        bcs _shr_no
        lda syq_order_tmp       ; click cycles 1 -> 2 -> 3 -> 4 -> 5 -> 6 -> 1
        clc
        adc #1
        cmp #7
        bcc _shr_set
        lda #1
_shr_set:
        sta syq_order_tmp
_shr_yes:
        sec
        rts
_shr_no:
        clc
        rts

syq_hit_box:
        lda mouse_x+1
        bne _shb_no
        lda mouse_x
        cmp syq_hit_x
        bcc _shb_no
        lda syq_hit_x
        clc
        adc syq_hit_w
        sta syq_hit_end
        lda mouse_x
        cmp syq_hit_end
        bcs _shb_no
        lda mouse_y
        cmp syq_hit_y
        bcc _shb_no
        lda syq_hit_y
        clc
        adc syq_hit_h
        sta syq_hit_end
        lda mouse_y
        cmp syq_hit_end
        bcs _shb_no
        sec
        rts
_shb_no:
        clc
        rts

syq_title:      .text "Symmetry", 0
syq_selected:   .text "[X]", 0
syq_unselected: .text "[ ]", 0
syq_mirror:     .text "Mirror", 0
syq_cyclic:     .text "Cyclic", 0
syq_order:      .text "Order:", 0
syq_place:      .text "Place", 0
syq_cancel:     .text "Cancel", 0
syq_ok:         .text "Ok", 0

syq_num_lo:     .byte <syq_num_1, <syq_num_2, <syq_num_3, <syq_num_4, <syq_num_5, <syq_num_6
syq_num_hi:     .byte >syq_num_1, >syq_num_2, >syq_num_3, >syq_num_4, >syq_num_5, >syq_num_6
syq_num_1:      .text "1", 0
syq_num_2:      .text "2", 0
syq_num_3:      .text "3", 0
syq_num_4:      .text "4", 0
syq_num_5:      .text "5", 0
syq_num_6:      .text "6", 0

syq_mode_tmp:   .byte 0
syq_order_tmp:  .byte 1
syq_hit_x:      .byte 0
syq_hit_y:      .byte 0
syq_hit_w:      .byte 0
syq_hit_h:      .byte 0
syq_hit_end:    .byte 0

;---------------------------------------------------------------------------------------
; Sine table, read by the RESIDENT rotation engine straight from this overlay's
; parked image in Attic (ATTIC_OVR_SYMM_PHYS + OVR_SYMM_SIN_OFF) - the slot never
; moves, so the table costs zero resident bytes. sin(angle)*127, signed, 256 steps
; to the full turn.
;---------------------------------------------------------------------------------------
        .cerror * > OVR_WINDOW_ADDR + OVR_SYMM_SIN_OFF, "symmetry overlay code ran into the sine table"
        .fill OVR_WINDOW_ADDR + OVR_SYMM_SIN_OFF - *, 0
sym_sin_tab:
        .char 0, 3, 6, 9, 12, 16, 19, 22, 25, 28, 31, 34, 37, 40, 43, 46
        .char 49, 51, 54, 57, 60, 63, 65, 68, 71, 73, 76, 78, 81, 83, 85, 88
        .char 90, 92, 94, 96, 98, 100, 102, 104, 106, 107, 109, 111, 112, 113, 115, 116
        .char 117, 118, 120, 121, 122, 122, 123, 124, 125, 125, 126, 126, 126, 127, 127, 127
        .char 127, 127, 127, 127, 126, 126, 126, 125, 125, 124, 123, 122, 122, 121, 120, 118
        .char 117, 116, 115, 113, 112, 111, 109, 107, 106, 104, 102, 100, 98, 96, 94, 92
        .char 90, 88, 85, 83, 81, 78, 76, 73, 71, 68, 65, 63, 60, 57, 54, 51
        .char 49, 46, 43, 40, 37, 34, 31, 28, 25, 22, 19, 16, 12, 9, 6, 3
        .char 0, -3, -6, -9, -12, -16, -19, -22, -25, -28, -31, -34, -37, -40, -43, -46
        .char -49, -51, -54, -57, -60, -63, -65, -68, -71, -73, -76, -78, -81, -83, -85, -88
        .char -90, -92, -94, -96, -98, -100, -102, -104, -106, -107, -109, -111, -112, -113, -115, -116
        .char -117, -118, -120, -121, -122, -122, -123, -124, -125, -125, -126, -126, -126, -127, -127, -127
        .char -127, -127, -127, -127, -126, -126, -126, -125, -125, -124, -123, -122, -122, -121, -120, -118
        .char -117, -116, -115, -113, -112, -111, -109, -107, -106, -104, -102, -100, -98, -96, -94, -92
        .char -90, -88, -85, -83, -81, -78, -76, -73, -71, -68, -65, -63, -60, -57, -54, -51
        .char -49, -46, -43, -40, -37, -34, -31, -28, -25, -22, -19, -16, -12, -9, -6, -3

        .cerror * > OVR_WINDOW_ADDR + OVR_WINDOW_SIZE, "symmetry overlay exceeds OVR_WINDOW_SIZE"
        .fill OVR_WINDOW_ADDR + OVR_WINDOW_SIZE - *, 0
