;=======================================================================================
; Demo: NCM Movable Window
;
; Replaces the checkerboard scroll-helper test with a simple character-cell window.
; Cursor keys move the grey 3D window around a blue NCM background.
;
; Controls:
;   Cursor keys - move window by one character cell
;   Spacebar    - exit
;=======================================================================================

NCMWIN_TILE_BLUE         = 0
NCMWIN_TILE_GREY         = 1
NCMWIN_TILE_TOP_WHITE    = 2
NCMWIN_TILE_RIGHT_WHITE  = 3
NCMWIN_TILE_BOTTOM_BLACK = 4
NCMWIN_TILE_LEFT_BLACK   = 5
NCMWIN_TILE_TL           = 6
NCMWIN_TILE_TR           = 7
NCMWIN_TILE_BR           = 8
NCMWIN_TILE_BL           = 9

NCMWIN_W     = 9
NCMWIN_H     = 9
NCMWIN_MAX_X = 20 - NCMWIN_W
NCMWIN_MAX_Y = 25 - NCMWIN_H

demo_ncm_scroll_test:
        lda #MODE_NCM40
        jsr set_screen_mode
        jsr restore_default_palette

        ; The entire demo is drawn with NCM tiles; keep the hardware background blue.
        lda #1
        sta $D020
        lda #1
        sta $D021

        jsr _setup_palette
        jsr _create_tiles
        jsr _draw_background

        lda #5
        sta _win_x
        lda #8
        sta _win_y
        jsr _draw_window
        jsr ncm_sprite_hint_on

        ; Drain any pending key that advanced from the previous demo.
_drain:
        lda $D610
        beq _loop
        lda #0
        sta $D610
        jmp _drain

_loop:
        lda $D610
        beq _loop
        sta _key
        lda #0
        sta $D610

        lda _key
        cmp #$20
        beq _exit
        cmp #$1D                ; right cursor
        beq _move_right
        cmp #$9D                ; left cursor
        beq _move_left
        cmp #$11                ; down cursor
        beq _move_down
        cmp #$91                ; up cursor
        beq _move_up
        jmp _loop

_move_right:
        lda _win_x
        cmp #NCMWIN_MAX_X
        beq _loop
        jsr _erase_window
        inc _win_x
        jsr _draw_window
        jmp _loop

_move_left:
        lda _win_x
        beq _loop
        jsr _erase_window
        dec _win_x
        jsr _draw_window
        jmp _loop

_move_down:
        lda _win_y
        cmp #NCMWIN_MAX_Y
        beq _loop
        jsr _erase_window
        inc _win_y
        jsr _draw_window
        jmp _loop

_move_up:
        lda _win_y
        beq _loop
        jsr _erase_window
        dec _win_y
        jsr _draw_window
        jmp _loop

_exit:
        jsr ncm_sprite_hint_off
        rts

;---------------------------------------------------------------------------------------
; Setup
;---------------------------------------------------------------------------------------
_setup_palette:
        lda #$11
        ldx #0
        ldy #0
        ldz #15
        jsr set_palette_color           ; blue background

        lda #$12
        ldx #9
        ldy #9
        ldz #9
        jsr set_palette_color           ; grey window face

        lda #$13
        ldx #15
        ldy #15
        ldz #15
        jsr set_palette_color           ; white highlight

        lda #$14
        ldx #0
        ldy #0
        ldz #0
        jsr set_palette_color           ; black shadow (avoid transparent nibble 0)
        rts

_create_tiles:
        lda #NCMWIN_TILE_BLUE
        ldx #<_tile_blue
        ldy #>_tile_blue
        jsr create_ncm_char

        lda #NCMWIN_TILE_GREY
        ldx #<_tile_grey
        ldy #>_tile_grey
        jsr create_ncm_char

        lda #NCMWIN_TILE_TOP_WHITE
        ldx #<_tile_top_white
        ldy #>_tile_top_white
        jsr create_ncm_char

        lda #NCMWIN_TILE_RIGHT_WHITE
        ldx #<_tile_right_white
        ldy #>_tile_right_white
        jsr create_ncm_char

        lda #NCMWIN_TILE_BOTTOM_BLACK
        ldx #<_tile_bottom_black
        ldy #>_tile_bottom_black
        jsr create_ncm_char

        lda #NCMWIN_TILE_LEFT_BLACK
        ldx #<_tile_left_black
        ldy #>_tile_left_black
        jsr create_ncm_char

        lda #NCMWIN_TILE_TL
        ldx #<_tile_tl
        ldy #>_tile_tl
        jsr create_ncm_char

        lda #NCMWIN_TILE_TR
        ldx #<_tile_tr
        ldy #>_tile_tr
        jsr create_ncm_char

        lda #NCMWIN_TILE_BR
        ldx #<_tile_br
        ldy #>_tile_br
        jsr create_ncm_char

        lda #NCMWIN_TILE_BL
        ldx #<_tile_bl
        ldy #>_tile_bl
        jsr create_ncm_char
        rts

;---------------------------------------------------------------------------------------
; Drawing
;---------------------------------------------------------------------------------------
_draw_background:
        lda #0
        sta _row_counter
_bg_row:
        lda #0
        sta _col_counter
_bg_col:
        lda #NCMWIN_TILE_BLUE
        ldx _col_counter
        ldy _row_counter
        jsr _put_ncm_tile
        inc _col_counter
        lda _col_counter
        cmp #40
        bne _bg_col
        inc _row_counter
        lda _row_counter
        cmp #25
        bne _bg_row
        rts

_erase_window:
        lda _win_x
        sta _rect_x
        lda _win_y
        sta _rect_y
        lda #NCMWIN_W
        sta _rect_w
        lda #NCMWIN_H
        sta _rect_h
        lda #NCMWIN_TILE_BLUE
        sta _rect_tile
        jmp _fill_rect

_draw_window:
        ; Window face
        lda _win_x
        sta _rect_x
        lda _win_y
        sta _rect_y
        lda #NCMWIN_W
        sta _rect_w
        lda #NCMWIN_H
        sta _rect_h
        lda #NCMWIN_TILE_GREY
        sta _rect_tile
        jsr _fill_rect

        ; Top white line (one pixel row inside each NCM tile)
        lda _win_x
        clc
        adc #1
        sta _rect_x
        lda _win_y
        sta _rect_y
        lda #NCMWIN_W - 2
        sta _rect_w
        lda #1
        sta _rect_h
        lda #NCMWIN_TILE_TOP_WHITE
        sta _rect_tile
        jsr _fill_rect

        ; Right white line
        lda _win_x
        clc
        adc #NCMWIN_W - 1
        sta _rect_x
        lda _win_y
        clc
        adc #1
        sta _rect_y
        lda #1
        sta _rect_w
        lda #NCMWIN_H - 2
        sta _rect_h
        lda #NCMWIN_TILE_RIGHT_WHITE
        sta _rect_tile
        jsr _fill_rect

        ; Bottom black line
        lda _win_x
        clc
        adc #1
        sta _rect_x
        lda _win_y
        clc
        adc #NCMWIN_H - 1
        sta _rect_y
        lda #NCMWIN_W - 2
        sta _rect_w
        lda #1
        sta _rect_h
        lda #NCMWIN_TILE_BOTTOM_BLACK
        sta _rect_tile
        jsr _fill_rect

        ; Left black line
        lda _win_x
        sta _rect_x
        lda _win_y
        clc
        adc #1
        sta _rect_y
        lda #1
        sta _rect_w
        lda #NCMWIN_H - 2
        sta _rect_h
        lda #NCMWIN_TILE_LEFT_BLACK
        sta _rect_tile
        jsr _fill_rect

        ; Corners combine both neighboring line directions.
        lda _win_x
        tax
        lda _win_y
        tay
        lda #NCMWIN_TILE_TL
        jsr _put_ncm_tile

        lda _win_x
        clc
        adc #NCMWIN_W - 1
        tax
        lda _win_y
        tay
        lda #NCMWIN_TILE_TR
        jsr _put_ncm_tile

        lda _win_x
        clc
        adc #NCMWIN_W - 1
        tax
        lda _win_y
        clc
        adc #NCMWIN_H - 1
        tay
        lda #NCMWIN_TILE_BR
        jsr _put_ncm_tile

        lda _win_x
        tax
        lda _win_y
        clc
        adc #NCMWIN_H - 1
        tay
        lda #NCMWIN_TILE_BL
        jsr _put_ncm_tile
        rts

_fill_rect:
        lda _rect_y
        sta _fr_row
        lda _rect_h
        sta _fr_rows_left
_fr_row_loop:
        lda _rect_x
        sta _fr_col
        lda _rect_w
        sta _fr_cols_left
_fr_col_loop:
        lda _rect_tile
        ldx _fr_col
        ldy _fr_row
        jsr _put_ncm_tile
        inc _fr_col
        dec _fr_cols_left
        bne _fr_col_loop
        inc _fr_row
        dec _fr_rows_left
        bne _fr_row_loop
        rts

_put_ncm_tile:
        sta _put_tile
        stx _put_col
        sty _put_row
        lda _put_tile
        ldx _put_col
        ldy _put_row
        jsr set_ncm_char
        lda #1                  ; palette base 1: tile nibbles select $10-$1f
        ldx _put_col
        ldy _put_row
        jsr set_ncm_palette
        rts

;---------------------------------------------------------------------------------------
; State
;---------------------------------------------------------------------------------------
_key:           .byte 0
_win_x:         .byte 0
_win_y:         .byte 0
_row_counter:   .byte 0
_col_counter:   .byte 0

_rect_x:        .byte 0
_rect_y:        .byte 0
_rect_w:        .byte 0
_rect_h:        .byte 0
_rect_tile:     .byte 0

_fr_row:        .byte 0
_fr_col:        .byte 0
_fr_rows_left:  .byte 0
_fr_cols_left:  .byte 0

_put_tile:      .byte 0
_put_col:       .byte 0
_put_row:       .byte 0

;---------------------------------------------------------------------------------------
; NCM window tiles (64 bytes each; byte = two packed colour nibbles).
; The line tiles use grey fill with a one-pixel white or black edge.
;---------------------------------------------------------------------------------------
_tile_blue:
        .fill 64, $11
_tile_grey:
        .fill 64, $22
_tile_top_white:
        .fill 8, $33
        .fill 56, $22
_tile_right_white:
        .byte $22, $22, $22, $22, $22, $22, $22, $32
        .byte $22, $22, $22, $22, $22, $22, $22, $32
        .byte $22, $22, $22, $22, $22, $22, $22, $32
        .byte $22, $22, $22, $22, $22, $22, $22, $32
        .byte $22, $22, $22, $22, $22, $22, $22, $32
        .byte $22, $22, $22, $22, $22, $22, $22, $32
        .byte $22, $22, $22, $22, $22, $22, $22, $32
        .byte $22, $22, $22, $22, $22, $22, $22, $32
_tile_bottom_black:
        .fill 56, $22
        .fill 8, $44
_tile_left_black:
        .byte $24, $22, $22, $22, $22, $22, $22, $22
        .byte $24, $22, $22, $22, $22, $22, $22, $22
        .byte $24, $22, $22, $22, $22, $22, $22, $22
        .byte $24, $22, $22, $22, $22, $22, $22, $22
        .byte $24, $22, $22, $22, $22, $22, $22, $22
        .byte $24, $22, $22, $22, $22, $22, $22, $22
        .byte $24, $22, $22, $22, $22, $22, $22, $22
        .byte $24, $22, $22, $22, $22, $22, $22, $22
_tile_tl:
        .fill 8, $33
        .byte $24, $22, $22, $22, $22, $22, $22, $22
        .byte $24, $22, $22, $22, $22, $22, $22, $22
        .byte $24, $22, $22, $22, $22, $22, $22, $22
        .byte $24, $22, $22, $22, $22, $22, $22, $22
        .byte $24, $22, $22, $22, $22, $22, $22, $22
        .byte $24, $22, $22, $22, $22, $22, $22, $22
        .byte $24, $22, $22, $22, $22, $22, $22, $22
_tile_tr:
        .fill 8, $33
        .byte $22, $22, $22, $22, $22, $22, $22, $32
        .byte $22, $22, $22, $22, $22, $22, $22, $32
        .byte $22, $22, $22, $22, $22, $22, $22, $32
        .byte $22, $22, $22, $22, $22, $22, $22, $32
        .byte $22, $22, $22, $22, $22, $22, $22, $32
        .byte $22, $22, $22, $22, $22, $22, $22, $32
        .byte $22, $22, $22, $22, $22, $22, $22, $32
_tile_br:
        .byte $22, $22, $22, $22, $22, $22, $22, $32
        .byte $22, $22, $22, $22, $22, $22, $22, $32
        .byte $22, $22, $22, $22, $22, $22, $22, $32
        .byte $22, $22, $22, $22, $22, $22, $22, $32
        .byte $22, $22, $22, $22, $22, $22, $22, $32
        .byte $22, $22, $22, $22, $22, $22, $22, $32
        .byte $22, $22, $22, $22, $22, $22, $22, $32
        .fill 8, $44
_tile_bl:
        .byte $24, $22, $22, $22, $22, $22, $22, $22
        .byte $24, $22, $22, $22, $22, $22, $22, $22
        .byte $24, $22, $22, $22, $22, $22, $22, $22
        .byte $24, $22, $22, $22, $22, $22, $22, $22
        .byte $24, $22, $22, $22, $22, $22, $22, $22
        .byte $24, $22, $22, $22, $22, $22, $22, $22
        .byte $24, $22, $22, $22, $22, $22, $22, $22
        .fill 8, $44

;---------------------------------------------------------------------------------------
; Sprite overlay used by the NCM scroll demos.
; Three standard-resolution sprites spell "CURSOR KEYS" so the hint stays fixed
; while TEXTXPOS/TEXTYPOS fine-scroll the NCM character layer.
; Uses hardware sprites 0-2; apps using their own sprites should move or remove
; this helper. Sprite image data must stay 64-byte aligned for the pointer table.
;---------------------------------------------------------------------------------------
ncm_sprite_hint_on:
        lda #$0F
        ldx #15
        ldy #15
        ldz #15
        jsr set_palette_color

        ; VIC-IV sprite pointer address: list of 8-bit sprite image numbers.
        lda #<ncm_hint_sprite_ptrs
        sta $D06C
        lda #>ncm_hint_sprite_ptrs
        sta $D06D
        lda #`ncm_hint_sprite_ptrs
        sta $D06E

        lda #0
        sta $D010               ; all sprite X positions are below 256
        sta $D017               ; no Y expansion
        sta $D01B               ; sprites in front of character layer
        sta $D01C               ; monochrome sprites
        sta $D01D               ; no X expansion

        lda #$0F
        sta $D027
        sta $D028
        sta $D029

        lda #50
        sta $D000
        lda #56
        sta $D001
        lda #74
        sta $D002
        lda #56
        sta $D003
        lda #98
        sta $D004
        lda #56
        sta $D005

        lda #%00111111          ; clear any stale hint sprites from older builds
        trb $D015
        lda #%00000111
        tsb $D015
        rts

ncm_sprite_hint_off:
        lda #%00111111
        trb $D015
        rts

ncm_hint_sprite_ptrs:
        .byte <(ncm_hint_sprite0 / 64)
        .byte <(ncm_hint_sprite1 / 64)
        .byte <(ncm_hint_sprite2 / 64)

        .align 64
ncm_hint_sprite0:
        .byte $72, $2F, $1E
        .byte $72, $2F, $1E
        .byte $8A, $28, $A0
        .byte $82, $28, $A0
        .byte $82, $28, $A0
        .byte $82, $2F, $1C
        .byte $82, $2A, $02
        .byte $82, $2A, $02
        .byte $8A, $29, $02
        .byte $71, $C8, $BC
        .byte $71, $C8, $BC
        .fill 30, $00
        .byte $00
ncm_hint_sprite1:
        .byte $73, $C0, $22
        .byte $73, $C0, $22
        .byte $8A, $20, $24
        .byte $8A, $20, $28
        .byte $8A, $20, $28
        .byte $8B, $C0, $30
        .byte $8A, $80, $28
        .byte $8A, $80, $28
        .byte $8A, $40, $24
        .byte $72, $20, $22
        .byte $72, $20, $22
        .fill 30, $00
        .byte $00
ncm_hint_sprite2:
        .byte $FA, $27, $80
        .byte $FA, $27, $80
        .byte $82, $28, $00
        .byte $81, $48, $00
        .byte $81, $48, $00
        .byte $F0, $87, $00
        .byte $80, $80, $80
        .byte $80, $80, $80
        .byte $80, $80, $80
        .byte $F8, $8F, $00
        .byte $F8, $8F, $00
        .fill 30, $00
        .byte $00
