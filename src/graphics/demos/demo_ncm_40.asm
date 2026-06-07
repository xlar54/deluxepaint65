;=======================================================================================
; Demo: NCM 40-column (320 pixel width)
;
; Demonstrates NCM characters - each character can have 16 colors!
; NCM chars are 16 pixels wide × 8 tall.
;
; This demo:
; 1. Creates several colorful NCM character patterns
; 2. Displays them on screen in rows
; 3. Shows how NCM enables rich, colorful tiles
;=======================================================================================

SET_NCM_COLOR .macro index, red, green, blue
        lda #\index           ; palette index 0
        ldx #\red           ; red
        ldy #\green         ; green
        ldz #\blue           ; blue
        jsr set_palette_color
.endmacro

demo_ncm_40:
        ; Set NCM 40-column mode
        lda #MODE_NCM40
        jsr set_screen_mode

        ; Print a title
        lda #<_title
        sta str_ptr
        lda #>_title
        sta str_ptr+1
        lda #0                  ; row 0
        sta str_row
        lda #0                 ; column 0
        sta str_col
        lda #$01                ; black
        sta str_color
        jsr draw_petscii_string

        ; Set background color
        lda #0
        sta $D021

        ; This demo uses NCM palette base 0, so pixel nibbles 1..F map to
        ; palette entries $01..$0F. Nibble 0 is transparent/background in NCM;
        ; use an explicit nonzero black entry when an opaque black pixel is needed.
        #SET_NCM_COLOR 0,0,15,0
        #SET_NCM_COLOR 1,0,0,0
        #SET_NCM_COLOR 2,15,11,13
        #SET_NCM_COLOR 3,9,6,0
        #SET_NCM_COLOR 4,0,0,6
        #SET_NCM_COLOR 5,6,10,15
        #SET_NCM_COLOR 6,0,15,15
        #SET_NCM_COLOR 7,10,0,10
        #SET_NCM_COLOR 8,15,0,0
        #SET_NCM_COLOR 9,15,11,9
        #SET_NCM_COLOR 10,15,8,0
        #SET_NCM_COLOR 11,15,15,0
        #SET_NCM_COLOR 12,15,15,15
       


        ; Create four 16-pixel-wide NCM tiles, one per Mario row
        lda #0
        ldx #<_ncm_char_mario0
        ldy #>_ncm_char_mario0
        jsr create_ncm_char

        lda #1
        ldx #<_ncm_char_mario1
        ldy #>_ncm_char_mario1
        jsr create_ncm_char

        lda #2
        ldx #<_ncm_char_mario2
        ldy #>_ncm_char_mario2
        jsr create_ncm_char

        lda #3
        ldx #<_ncm_char_mario3
        ldy #>_ncm_char_mario3
        jsr create_ncm_char

        ; === Display characters on screen ===
        lda #0
        ldx #10                 ; Col 10
        ldy #7
        jsr set_ncm_char

        lda #1
        ldx #10
        ldy #8
        jsr set_ncm_char
        
        lda #2
        ldx #10
        ldy #9
        jsr set_ncm_char

        lda #3
        ldx #10
        ldy #10
        jsr set_ncm_char


        ; Wait for user
        jsr WAIT_SPACEBAR
        rts

_title:
        .text "NCM 40 Column Custom Characters",$00

;---------------------------------------------------------------------------------------
; NCM Character Data (64 bytes each: 8 rows × 8 bytes, 2 pixels per byte)
;---------------------------------------------------------------------------------------
;
; Mario is split into four 16x8 NCM tiles stacked vertically. Each byte holds
; two horizontal pixels, one color nibble per pixel.
;
; Important nibble-order gotcha:
;   The on-screen pixel order is LOW nibble first, then HIGH nibble.
;   That means the hex byte looks reversed compared with left-to-right pixels:
;     $70 draws color 0, then color 7
;     $1C draws color C, then color 1
;   If you sketch pixels left-to-right as colors A then B, encode them as $BA.
;   This is why the Mario data below may look byte-reversed at first glance.

_ncm_char_mario0:
        .byte $00, $00, $00, $00, $00, $00, $00, $00
        .byte $00, $00, $00, $00, $00, $00, $00, $00
        .byte $00, $00, $00, $00, $00, $00, $00, $00
        .byte $00, $00, $00, $00, $00, $00, $00, $00
        .byte $00, $00, $00, $70, $77, $07, $00, $00
        .byte $10, $C1, $11, $87, $BA, $78, $07, $00
        .byte $10, $1C, $1C, $A8, $CC, $8A, $78, $00
        .byte $C0, $C1, $1C, $11, $11, $11, $88, $07

_ncm_char_mario1:
        .byte $10, $C1, $11, $11, $11, $11, $81, $07
        .byte $C1, $1C, $11, $11, $11, $11, $11, $07
        .byte $C1, $C1, $1C, $CC, $99, $CC, $11, $07
        .byte $11, $11, $1C, $1C, $99, $C1, $99, $91
        .byte $C1, $CC, $1C, $1C, $99, $C1, $99, $91
        .byte $70, $77, $97, $99, $99, $99, $19, $91
        .byte $70, $88, $17, $11, $99, $19, $91, $91
        .byte $70, $88, $17, $11, $11, $11, $91, $03

_ncm_char_mario2:
        .byte $70, $88, $97, $11, $11, $11, $39, $00
        .byte $70, $88, $78, $99, $99, $39, $03, $00
        .byte $00, $87, $78, $33, $33, $83, $07, $00
        .byte $00, $87, $88, $55, $88, $55, $78, $00
        .byte $00, $77, $88, $65, $77, $56, $17, $01
        .byte $00, $70, $54, $66, $66, $66, $C5, $1C
        .byte $00, $40, $C6, $6C, $66, $C6, $4C, $1C
        .byte $00, $40, $C6, $6C, $66, $C6, $4C, $1C

_ncm_char_mario3:
        .byte $00, $40, $66, $66, $66, $66, $56, $04
        .byte $00, $54, $66, $56, $55, $65, $56, $04
        .byte $00, $54, $66, $45, $44, $54, $56, $04
        .byte $00, $54, $55, $04, $00, $54, $55, $04
        .byte $00, $44, $44, $00, $00, $44, $44, $04
        .byte $10, $33, $13, $00, $00, $31, $33, $01
        .byte $21, $33, $13, $00, $00, $31, $33, $12
        .byte $11, $11, $11, $00, $00, $11, $11, $11

; Character 0: Rainbow horizontal gradient
_ncm_char_rainbow:
        .byte $10, $32, $54, $76, $98, $BA, $DC, $FE  ; Row 0
        .byte $10, $32, $54, $76, $98, $BA, $DC, $FE  ; Row 1
        .byte $10, $32, $54, $76, $98, $BA, $DC, $FE  ; Row 2
        .byte $10, $32, $54, $76, $98, $BA, $DC, $FE  ; Row 3
        .byte $10, $32, $54, $76, $98, $BA, $DC, $FE  ; Row 4
        .byte $10, $32, $54, $76, $98, $BA, $DC, $FE  ; Row 5
        .byte $10, $32, $54, $76, $98, $BA, $DC, $FE  ; Row 6
        .byte $10, $32, $54, $76, $98, $BA, $DC, $FE  ; Row 7

; Character 1: Colorful "M" for MEGA65
_ncm_char_M:
        ; M shape with gradient colors
        .byte $E0, $0E, $00, $00, $00, $00, $E0, $0E  ; Row 0: M   M
        .byte $EE, $EE, $00, $00, $00, $00, $EE, $EE  ; Row 1: MM MM
        .byte $AE, $EA, $00, $00, $00, $00, $AE, $EA  ; Row 2: M M M
        .byte $A0, $EA, $AE, $00, $00, $EA, $AE, $0A  ; Row 3: M  M  M
        .byte $70, $07, $77, $77, $77, $77, $70, $07  ; Row 4: M    M
        .byte $70, $07, $00, $00, $00, $00, $70, $07  ; Row 5: M    M
        .byte $50, $05, $00, $00, $00, $00, $50, $05  ; Row 6: M    M
        .byte $50, $05, $00, $00, $00, $00, $50, $05  ; Row 7: M    M

; Character 2: Checkerboard pattern
_ncm_char_checker:
        .byte $24, $42, $24, $42, $24, $42, $24, $42  ; Row 0
        .byte $42, $24, $42, $24, $42, $24, $42, $24  ; Row 1
        .byte $24, $42, $24, $42, $24, $42, $24, $42  ; Row 2
        .byte $42, $24, $42, $24, $42, $24, $42, $24  ; Row 3
        .byte $24, $42, $24, $42, $24, $42, $24, $42  ; Row 4
        .byte $42, $24, $42, $24, $42, $24, $42, $24  ; Row 5
        .byte $24, $42, $24, $42, $24, $42, $24, $42  ; Row 6
        .byte $42, $24, $42, $24, $42, $24, $42, $24  ; Row 7

; Character 3: Vertical color bars
_ncm_char_bars:
        .byte $11, $22, $33, $44, $55, $66, $77, $88  ; Row 0
        .byte $11, $22, $33, $44, $55, $66, $77, $88  ; Row 1
        .byte $11, $22, $33, $44, $55, $66, $77, $88  ; Row 2
        .byte $11, $22, $33, $44, $55, $66, $77, $88  ; Row 3
        .byte $11, $22, $33, $44, $55, $66, $77, $88  ; Row 4
        .byte $11, $22, $33, $44, $55, $66, $77, $88  ; Row 5
        .byte $11, $22, $33, $44, $55, $66, $77, $88  ; Row 6
        .byte $11, $22, $33, $44, $55, $66, $77, $88  ; Row 7

; Character 4: Gradient box (darker at edges)
_ncm_char_gradbox:
        .byte $00, $00, $00, $00, $00, $00, $00, $00  ; Row 0: border
        .byte $00, $11, $22, $33, $33, $22, $11, $00  ; Row 1
        .byte $00, $22, $44, $66, $66, $44, $22, $00  ; Row 2
        .byte $00, $33, $66, $FF, $FF, $66, $33, $00  ; Row 3
        .byte $00, $33, $66, $FF, $FF, $66, $33, $00  ; Row 4
        .byte $00, $22, $44, $66, $66, $44, $22, $00  ; Row 5
        .byte $00, $11, $22, $33, $33, $22, $11, $00  ; Row 6
        .byte $00, $00, $00, $00, $00, $00, $00, $00  ; Row 7: border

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
