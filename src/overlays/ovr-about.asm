;=======================================================================================
; About requester overlay.
;
; Boot-loaded to Attic, DMA'd into OVR_WINDOW_ADDR ($A000), then entered at the first
; byte. Uses resident modal.asm helpers for save-under, chrome, text, and release wait.
;=======================================================================================

        .cpu "45gs02"
        .include "../../target/main.lbl"

        * = OVR_WINDOW_ADDR

ABOUT_X        = 30
ABOUT_Y        = 28
ABOUT_W        = 260
ABOUT_H        = 148
ABOUT_OK_X     = ABOUT_X + 108
ABOUT_OK_Y     = ABOUT_Y + 128
ABOUT_OK_W     = 40
ABOUT_OK_H     = 12
ABOUT_RES_FREE = OVR_WINDOW_ADDR - resident_end_marker

ABOUT_TEXT .macro str, x, y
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

;---------------------------------------------------------------------------------------
; Entry
;---------------------------------------------------------------------------------------
ovr_about_main:
        lda #0
        sta clip_enable
        jsr about_make_free_text

        jsr about_set_outer
        jsr modal_save_under

        lda #BTN_FACE
        sta modal_face_col
        lda #BTN_LIGHT
        sta modal_light_col
        lda #0
        sta modal_dark_col
        jsr modal_bevel_box

        #ABOUT_TEXT about_title, ABOUT_X + 10, ABOUT_Y + 8
        #ABOUT_TEXT about_version, ABOUT_X + 10, ABOUT_Y + 22
        #ABOUT_TEXT about_created, ABOUT_X + 10, ABOUT_Y + 32
        #ABOUT_TEXT about_after, ABOUT_X + 10, ABOUT_Y + 42
        #ABOUT_TEXT about_copyright, ABOUT_X + 10, ABOUT_Y + 52

        #ABOUT_TEXT about_memory, ABOUT_X + 10, ABOUT_Y + 68
        #ABOUT_TEXT about_resident, ABOUT_X + 10, ABOUT_Y + 80
        #ABOUT_TEXT about_free_buf, ABOUT_X + 136, ABOUT_Y + 80
        #ABOUT_TEXT about_canvas, ABOUT_X + 10, ABOUT_Y + 92
        #ABOUT_TEXT about_overlay, ABOUT_X + 10, ABOUT_Y + 104
        #ABOUT_TEXT about_anim, ABOUT_X + 10, ABOUT_Y + 116

        jsr about_draw_ok

about_loop:
        jsr mouse_poll
        jsr pointer_position
        jsr wait_raster

        lda KEY_ASCII
        beq about_mouse
        cmp #$1B                ; ESC
        beq about_close_key
        cmp #$0D                ; RETURN
        beq about_close_key
        bra about_mouse
about_close_key:
        lda #0
        sta KEY_ASCII
        bra about_close

about_mouse:
        lda mouse_left_click
        beq about_loop
        jsr about_hit_ok
        bcc about_loop

about_close:
        jsr about_set_outer
        jsr modal_restore_under
        jsr modal_wait_left_release
        rts

about_set_outer:
        lda #<ABOUT_X
        sta modal_x
        lda #>ABOUT_X
        sta modal_x+1
        lda #ABOUT_Y
        sta modal_y
        lda #<ABOUT_W
        sta modal_w
        lda #>ABOUT_W
        sta modal_w+1
        lda #ABOUT_H
        sta modal_h
        rts

;---------------------------------------------------------------------------------------
; OK button
;---------------------------------------------------------------------------------------
about_draw_ok:
        lda #<ABOUT_OK_X
        sta modal_x
        lda #>ABOUT_OK_X
        sta modal_x+1
        lda #ABOUT_OK_Y
        sta modal_y
        lda #<ABOUT_OK_W
        sta modal_w
        lda #>ABOUT_OK_W
        sta modal_w+1
        lda #ABOUT_OK_H
        sta modal_h
        lda #BTN_FACE
        sta modal_face_col
        lda #BTN_LIGHT
        sta modal_light_col
        lda #0
        sta modal_dark_col
        jsr modal_bevel_box

        #ABOUT_TEXT about_ok, ABOUT_OK_X + 11, ABOUT_OK_Y + 2
        rts

about_hit_ok:
        lda mouse_x+1
        bne _aho_no
        lda mouse_x
        cmp #ABOUT_OK_X
        bcc _aho_no
        cmp #(ABOUT_OK_X + ABOUT_OK_W)
        bcs _aho_no
        lda mouse_y
        cmp #ABOUT_OK_Y
        bcc _aho_no
        cmp #(ABOUT_OK_Y + ABOUT_OK_H)
        bcs _aho_no
        sec
        rts
_aho_no:
        clc
        rts

;---------------------------------------------------------------------------------------
; Dynamic text
;---------------------------------------------------------------------------------------
about_make_free_text:
        lda #<ABOUT_RES_FREE
        sta about_hex_val
        lda #>ABOUT_RES_FREE
        sta about_hex_val+1

        lda about_hex_val+1
        lsr
        lsr
        lsr
        lsr
        jsr about_hex_digit
        sta about_free_buf+1

        lda about_hex_val+1
        and #$0F
        jsr about_hex_digit
        sta about_free_buf+2

        lda about_hex_val
        lsr
        lsr
        lsr
        lsr
        jsr about_hex_digit
        sta about_free_buf+3

        lda about_hex_val
        and #$0F
        jsr about_hex_digit
        sta about_free_buf+4
        rts

about_hex_digit:
        cmp #10
        bcc _ahd_dec
        clc
        adc #$37                ; 'A' - 10
        rts
_ahd_dec:
        clc
        adc #$30                ; '0'
        rts

;---------------------------------------------------------------------------------------
; Strings
;---------------------------------------------------------------------------------------
about_title:     .text "About DeluxePaint65", 0
about_version:   .text "Version M1", 0
about_created:   .text "MEGA65 adaptation", 0
about_after:     .text "after Deluxe Paint IV", 0
about_copyright: .text "(c) 2026 DeluxePaint65 project", 0
about_memory:    .text "Memory        Chip     Attic", 0
about_resident:  .text "Resident free:", 0
about_canvas:    .text "Canvas page:   64000", 0
about_overlay:   .text "File overlay:  $2000", 0
about_anim:      .text "Anim: 0     AnimBrush: 0", 0
about_ok:        .text "OK", 0

about_hex_val:   .word 0
about_free_buf:  .text "$0000", 0

        .cerror * > OVR_WINDOW_ADDR + OVR_WINDOW_SIZE, "about overlay exceeds OVR_WINDOW_SIZE"
        .fill OVR_WINDOW_ADDR + OVR_WINDOW_SIZE - *, 0
