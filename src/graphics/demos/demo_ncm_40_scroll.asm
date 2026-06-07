;=======================================================================================
; Demo: NCM 40-column (320 pixel width)
;
; Demonstrates NCM characters - each character can have 16 colors!
; NCM chars are 16 pixels wide × 8 tall.
;
; Controls:
;   Left cursor  - Scroll left (tiles move left, new tiles appear on right)
;   Right cursor - Scroll right (tiles move right, new tiles appear on left)
;   Spacebar     - Exit
;=======================================================================================



demo_ncm_40_scroll:
        ; Set NCM 40-column mode
        lda #MODE_NCM40
        jsr set_screen_mode

        ; Set background color
        lda #0
        sta $D021
        
        #SET_NCM_COLOR $01, 0, 0, 0       ; Palette index 1 = dark blue
        #SET_NCM_COLOR $02, 11, 2, 2      ; Palette index 2 = brick red
        #SET_NCM_COLOR $03, 15, 8, 12     ; Palette index 3 = pink mortar
       

        ; Create NCM character 1:
        lda #0
        ldx #<_tile1
        ldy #>_tile1
        jsr create_ncm_char

        ; Create NCM character 2:
        lda #1
        ldx #<_tile2
        ldy #>_tile2
        jsr create_ncm_char

        ; The NCM setup initializes screen RAM with sequential character codes.
        ; Point the non-scrolling area at a blank character so brick chars 0/1
        ; do not appear where those sequential codes are still visible.
        jsr _blank_static_area

        ; set up initial row and col counters
        lda #23
        sta _row_counter
        lda #0
        sta _col_counter

        ; Draw only the visible brick strip. TEXTXPOS fine-scroll is global, so
        ; any PETSCII/NCM text on the character layer would scroll too. Use
        ; sprites for fixed overlays such as the "CURSOR KEYS" hint.
        jsr _draw_loop

        ; Set scroll region to the bottom two rows.
        lda #23
        sta ncm_scroll_row_start
        lda #25
        sta ncm_scroll_row_end
        lda #0
        sta ncm_scroll_col_start
        lda #40
        sta ncm_scroll_col_end

        ; Advance 3 visible pixels per key repeat for a faster scroll.
        lda #$03
        sta ncm_scroll_speed

        ; Initialize scrolling system
        jsr ncm_scroll_init
        jsr ncm_sprite_hint_on

_scroll_loop:
        ; Check keyboard
        lda $D610               ; Read keyboard buffer
        beq _scroll_loop        ; No key - keep waiting
        
        sta _key_pressed        ; Save the key
        lda #0
        sta $D610               ; Clear keyboard buffer
        
        lda _key_pressed
        
        ; Check for spacebar ($20) - exit
        cmp #$20
        beq _exit_demo
        
        ; Check for left cursor ($9D) - scroll left
        cmp #$9D
        beq _do_scroll_right
        
        ; Check for right cursor ($1D) - scroll right
        cmp #$1D
        beq _do_scroll_left
        
        jmp _scroll_loop

_do_scroll_left:
        jsr _wait_vblank
        jsr ncm_scroll_left
        ; A=1 means a coarse cell shift happened and an edge needs refilling.
        cmp #1
        bne _dsl_delay
        jsr _fill_columns_right
_dsl_delay:
        jsr _scroll_delay
        jmp _scroll_loop

_do_scroll_right:
        jsr _wait_vblank
        jsr ncm_scroll_right
        cmp #1
        bne _dsr_delay
        jsr _fill_columns_left
_dsr_delay:
        jsr _scroll_delay
        jmp _scroll_loop

_exit_demo:
        jsr ncm_sprite_hint_off
        jsr ncm_scroll_end
        rts

_key_pressed: .byte 0

_wait_vblank:
-       lda $D012
        cmp #250
        bcs -
-       lda $D012
        cmp #250
        bcc -
        rts

_scroll_delay:
        ; Optional throttle between scroll steps.
        ; $00 = no extra delay; raise this if the demo needs slowing later.
        ldx #$00
        beq _sd_done
_sd_outer:
        ldy #$00
_sd_inner:
        dey
        bne _sd_inner
        dex
        bne _sd_outer
_sd_done:
        rts

_fill_columns_right:
        lda #23
        sta _fcr_row
_fcr_loop:
        ; Match the same pattern as _draw_loop
        lda _fcr_row
        sec
        sbc #23
        and #1                  ; 0->0, 1->1, 2->0, 3->1
        ldx #39                 ; Column 39 (rightmost)
        ldy _fcr_row
        jsr set_ncm_char
        
        inc _fcr_row
        lda _fcr_row
        cmp #25
        bne _fcr_loop
        rts

_fcr_row: .byte 0

_fill_columns_left:
        lda #23
        sta _fcl_row
_fcl_loop:
        ; Match the same pattern as _draw_loop
        lda _fcl_row
        sec
        sbc #23
        and #1                  ; 0->0, 1->1, 2->0, 3->1
        ldx #0                  ; Column 0 (leftmost)
        ldy _fcl_row
        jsr set_ncm_char
        
        inc _fcl_row
        lda _fcl_row
        cmp #25
        bne _fcl_loop
        rts

_fcl_row: .byte 0

_blank_static_area:
        lda #0
        sta _row_counter
_bsa_row_loop:
        lda #0
        sta _col_counter
_bsa_col_loop:
        lda #$FF                ; char 255 remains blank after clear_ncm
        ldx _col_counter
        ldy _row_counter
        jsr set_ncm_char
        inc _col_counter
        lda _col_counter
        cmp #40
        bne _bsa_col_loop

        inc _row_counter
        lda _row_counter
        cmp #23
        bne _bsa_row_loop
        rts

_draw_loop:
        ; Alternate tiles by row so coarse wrap artifacts are easy to spot.
        lda _row_counter
        sec
        sbc #23
        and #1                  ; 0->0, 1->1, 2->0, 3->1
        ldx _col_counter
        ldy _row_counter
        jsr set_ncm_char
        
        inc _col_counter
        lda _col_counter
        cmp #40
        beq _done_col
        jmp _draw_loop
_done_col:
        lda #0
        sta _col_counter
        inc _row_counter
        lda _row_counter
        cmp #25
        beq _draw_done
        jmp _draw_loop
_draw_done:
        rts

_row_counter:
        .byte 23
_col_counter:
        .byte 0

;---------------------------------------------------------------------------------------
; NCM Character Data (64 bytes each: 8 rows x 8 bytes, 2 pixels per byte)
;---------------------------------------------------------------------------------------

_tile1:
        .byte $22, $33, $33, $33, $11, $22, $33, $22
        .byte $22, $22, $22, $22, $11, $22, $22, $11
        .byte $22, $22, $22, $22, $11, $22, $22, $11
        .byte $22, $22, $22, $22, $11, $22, $22, $11
        .byte $22, $22, $22, $22, $11, $11, $22, $11
        .byte $22, $22, $22, $22, $11, $11, $11, $11
        .byte $22, $22, $22, $22, $11, $33, $33, $11
        .byte $22, $22, $22, $22, $11, $22, $22, $11
_tile2:
        .byte $22, $22, $22, $22, $11, $22, $22, $11
        .byte $22, $22, $22, $22, $11, $22, $22, $11
        .byte $11, $22, $22, $22, $11, $22, $22, $11
        .byte $33, $11, $22, $22, $11, $22, $22, $11
        .byte $22, $33, $11, $11, $22, $22, $22, $11
        .byte $22, $22, $33, $11, $22, $22, $22, $11
        .byte $22, $22, $22, $11, $22, $22, $22, $11
        .byte $11, $11, $11, $11, $11, $11, $11, $11


;---------------------------------------------------------------------------------------
; Palette (16 colors)
;---------------------------------------------------------------------------------------
_dn40_palette_r:
        .byte $00, $FF, $FF, $00, $FF, $00, $00, $FF  ; 0-7
        .byte $FF, $88, $FF, $44, $88, $88, $88, $CC  ; 8-15
_dn40_palette_g:
        .byte $00, $FF, $00, $FF, $00, $FF, $00, $FF  ; 0-7
        .byte $88, $44, $88, $44, $88, $FF, $88, $CC  ; 8-15
_dn40_palette_b:
        .byte $00, $FF, $00, $00, $FF, $00, $FF, $00  ; 0-7
        .byte $00, $00, $88, $44, $88, $88, $FF, $CC  ; 8-15
