;=======================================================================================
; DeluxePaint 65 UI font asset.
;
; Standalone PRG loaded at boot into Attic RAM. It intentionally mirrors the
; resident UI font order in assets/ui_font_layout.asm:
;   blank, digits 0-9, uppercase A-Z, lowercase a-z, punctuation.
;=======================================================================================

        .cpu "45gs02"
        .include "ui_font_layout.asm"

        * = $0000

ui_font_asset_start:
ui_font_blank:
        .byte $00,$00,$00,$00,$00,$00,$00,$00

ui_font_digit:
        .byte $3C,$66,$6E,$7E,$76,$66,$3C,$00   ; 0
        .byte $18,$38,$18,$18,$18,$18,$7E,$00   ; 1
        .byte $3C,$66,$06,$0C,$30,$60,$7E,$00   ; 2
        .byte $3C,$66,$06,$1C,$06,$66,$3C,$00   ; 3
        .byte $06,$0E,$1E,$66,$7F,$06,$06,$00   ; 4
        .byte $7E,$60,$7C,$06,$06,$66,$3C,$00   ; 5
        .byte $3C,$66,$60,$7C,$66,$66,$3C,$00   ; 6
        .byte $7E,$66,$0C,$18,$18,$18,$18,$00   ; 7
        .byte $3C,$66,$66,$3C,$66,$66,$3C,$00   ; 8
        .byte $3C,$66,$66,$3E,$06,$66,$3C,$00   ; 9

ui_font_upper:
        .byte $18,$3C,$66,$7E,$66,$66,$66,$00   ; A
        .byte $7C,$66,$66,$7C,$66,$66,$7C,$00   ; B
        .byte $3C,$66,$60,$60,$60,$66,$3C,$00   ; C
        .byte $78,$6C,$66,$66,$66,$6C,$78,$00   ; D
        .byte $7E,$60,$60,$78,$60,$60,$7E,$00   ; E
        .byte $7E,$60,$60,$78,$60,$60,$60,$00   ; F
        .byte $3C,$66,$60,$6E,$66,$66,$3C,$00   ; G
        .byte $66,$66,$66,$7E,$66,$66,$66,$00   ; H
        .byte $3C,$18,$18,$18,$18,$18,$3C,$00   ; I
        .byte $1E,$0C,$0C,$0C,$0C,$6C,$38,$00   ; J
        .byte $66,$6C,$78,$70,$78,$6C,$66,$00   ; K
        .byte $60,$60,$60,$60,$60,$60,$7E,$00   ; L
        .byte $63,$77,$7F,$6B,$63,$63,$63,$00   ; M
        .byte $66,$76,$7E,$7E,$6E,$66,$66,$00   ; N
        .byte $3C,$66,$66,$66,$66,$66,$3C,$00   ; O
        .byte $7C,$66,$66,$7C,$60,$60,$60,$00   ; P
        .byte $3C,$66,$66,$66,$66,$3C,$0E,$00   ; Q
        .byte $7C,$66,$66,$7C,$78,$6C,$66,$00   ; R
        .byte $3C,$66,$60,$3C,$06,$66,$3C,$00   ; S
        .byte $7E,$18,$18,$18,$18,$18,$18,$00   ; T
        .byte $66,$66,$66,$66,$66,$66,$3C,$00   ; U
        .byte $66,$66,$66,$66,$66,$3C,$18,$00   ; V
        .byte $63,$63,$63,$6B,$7F,$77,$63,$00   ; W
        .byte $66,$66,$3C,$18,$3C,$66,$66,$00   ; X
        .byte $66,$66,$66,$3C,$18,$18,$18,$00   ; Y
        .byte $7E,$06,$0C,$18,$30,$60,$7E,$00   ; Z

ui_font_lower:
        .byte $00,$00,$3C,$06,$3E,$66,$3E,$00   ; a
        .byte $60,$60,$7C,$66,$66,$66,$7C,$00   ; b
        .byte $00,$00,$3C,$66,$60,$66,$3C,$00   ; c
        .byte $06,$06,$3E,$66,$66,$66,$3E,$00   ; d
        .byte $00,$00,$3C,$66,$7E,$60,$3C,$00   ; e
        .byte $0E,$18,$18,$3E,$18,$18,$18,$00   ; f
        .byte $00,$00,$3E,$66,$66,$3E,$06,$3C   ; g
        .byte $60,$60,$7C,$66,$66,$66,$66,$00   ; h
        .byte $18,$00,$38,$18,$18,$18,$3C,$00   ; i
        .byte $06,$00,$06,$06,$06,$66,$66,$3C   ; j
        .byte $60,$60,$66,$6C,$78,$6C,$66,$00   ; k
        .byte $38,$18,$18,$18,$18,$18,$3C,$00   ; l
        .byte $00,$00,$66,$7F,$7F,$6B,$63,$00   ; m
        .byte $00,$00,$7C,$66,$66,$66,$66,$00   ; n
        .byte $00,$00,$3C,$66,$66,$66,$3C,$00   ; o
        .byte $00,$00,$7C,$66,$66,$7C,$60,$60   ; p
        .byte $00,$00,$3E,$66,$66,$3E,$06,$06   ; q
        .byte $00,$00,$7C,$66,$60,$60,$60,$00   ; r
        .byte $00,$00,$3E,$60,$3C,$06,$7C,$00   ; s
        .byte $18,$18,$7E,$18,$18,$18,$0E,$00   ; t
        .byte $00,$00,$66,$66,$66,$66,$3E,$00   ; u
        .byte $00,$00,$66,$66,$66,$3C,$18,$00   ; v
        .byte $00,$00,$63,$6B,$7F,$3E,$36,$00   ; w
        .byte $00,$00,$66,$3C,$18,$3C,$66,$00   ; x
        .byte $00,$00,$66,$66,$66,$3E,$06,$3C   ; y
        .byte $00,$00,$7E,$0C,$18,$30,$7E,$00   ; z

ui_font_punct:
        .byte $00,$00,$00,$00,$00,$18,$18,$30   ; comma
        .byte $00,$00,$00,$00,$00,$00,$18,$18   ; dot
        .byte $18,$3E,$60,$3C,$06,$7C,$18,$00   ; dollar
        .byte $00,$00,$18,$18,$00,$18,$18,$00   ; colon
        .byte $03,$06,$0C,$18,$30,$60,$C0,$00   ; slash
        .byte $00,$00,$00,$7E,$00,$00,$00,$00   ; hyphen
        .byte $1C,$36,$36,$1C,$00,$00,$00,$00   ; degree
        .byte $06,$0C,$18,$30,$18,$0C,$06,$00   ; less-than
        .byte $60,$30,$18,$0C,$18,$30,$60,$00   ; greater-than

;=======================================================================================
; Toolbar pictographs (10x8, 2 bytes/row: left = cols 0..7 bit7-first, right = cols
; 8..9 in the top 2 bits). Order mirrors the tool ids; see ui_font_layout.asm.
;=======================================================================================
ui_font_toolicons:
        ; DF dotted freehand
        .byte $00, $00, $60, $00, $06, $00, $00, $00
        .byte $01, $80, $00, $00, $01, $80, $00, $00
        ; CF continuous freehand
        .byte $1C, $80, $23, $00, $42, $00, $04, $00
        .byte $08, $40, $18, $80, $4F, $00, $80, $00
        ; LN straight line
        .byte $00, $80, $01, $00, $02, $00, $04, $00
        .byte $08, $00, $10, $00, $20, $00, $40, $00
        ; CV curve
        .byte $00, $00, $78, $00, $06, $00, $01, $00
        .byte $00, $80, $00, $80, $00, $80, $00, $00
        ; FL fill bucket
        .byte $0C, $00, $12, $00, $21, $00, $42, $00
        .byte $24, $00, $18, $00, $10, $00, $F0, $00
        ; AB airbrush
        .byte $00, $00, $05, $00, $08, $00, $12, $80
        .byte $E8, $00, $12, $80, $08, $00, $05, $00
        ; RC rectangle
        .byte $00, $40, $7F, $80, $43, $80, $47, $80
        .byte $4F, $80, $5F, $80, $7F, $80, $80, $00
        ; CI circle
        .byte $1E, $40, $21, $80, $43, $80, $47, $80
        .byte $4F, $80, $5F, $80, $7F, $00, $9E, $00
        ; EL ellipse
        .byte $00, $40, $3F, $00, $43, $80, $87, $C0
        .byte $8F, $C0, $5F, $80, $3F, $00, $80, $00
        ; PG polygon - user-tuned 10x8 table
        .byte $0C, $40, $12, $80, $23, $00, $47, $80
        .byte $2F, $00, $3E, $00, $4C, $00, $00, $00
        ; BR brush selector - four pickup-box corners
        .byte $00, $00, $73, $80, $40, $80, $40, $80
        .byte $00, $00, $40, $80, $40, $80, $73, $80
        ; TX text uses the loaded UI font at draw time; table slot is blank.
        .byte $00, $00, $00, $00, $00, $00, $00, $00
        .byte $00, $00, $00, $00, $00, $00, $00, $00
        ; GR grid
        .byte $7F, $C0, $44, $40, $44, $40, $7F, $C0
        .byte $44, $40, $44, $40, $7F, $C0, $00, $00
        ; SY symmetry
        .byte $00, $00, $0A, $00, $04, $00, $2E, $80
        .byte $1B, $00, $2E, $80, $04, $00, $0A, $00
        ; MG magnify
        .byte $3C, $00, $42, $00, $42, $00, $42, $00
        .byte $3C, $00, $0C, $00, $06, $00, $03, $00
        ; ZM zoom
        .byte $7F, $80, $40, $80, $5E, $80, $52, $80
        .byte $52, $80, $5E, $80, $40, $80, $7F, $80

; Variant icons (state-dependent replacements; order fixed in ui_font_layout.asm).
ui_font_varicons:
        ; 0 cfreehand filled (drawn in BTN_FACE over a black prefill)
        .byte $00, $00, $78, $00, $FE, $00, $FF, $80
        .byte $7F, $80, $3F, $00, $1E, $00, $00, $00
        ; 1 brushsel polygonal mode
        .byte $00, $00, $CC, $C0, $1E, $00, $7F, $80
        .byte $7F, $80, $7F, $80, $1E, $00, $CC, $C0
        ; 2 rect outline
        .byte $00, $00, $7F, $80, $40, $80, $40, $80
        .byte $40, $80, $40, $80, $7F, $80, $00, $00
        ; 3 rect filled
        .byte $00, $00, $7F, $80, $7F, $80, $7F, $80
        .byte $7F, $80, $7F, $80, $7F, $80, $00, $00
        ; 4 circle outline
        .byte $00, $00, $3F, $00, $21, $00, $40, $80
        .byte $40, $80, $21, $00, $3F, $00, $00, $00
        ; 5 circle filled
        .byte $00, $00, $3F, $00, $3F, $00, $7F, $80
        .byte $7F, $80, $3F, $00, $3F, $00, $00, $00
        ; 6 ellipse outline
        .byte $00, $00, $3F, $00, $40, $80, $80, $40
        .byte $80, $40, $40, $80, $3F, $00, $00, $00
        ; 7 ellipse filled
        .byte $00, $00, $3F, $00, $7F, $80, $FF, $C0
        .byte $FF, $C0, $7F, $80, $3F, $00, $00, $00
        ; 8 polygon outline
        .byte $00, $00, $0C, $00, $12, $00, $40, $80
        .byte $80, $40, $40, $80, $12, $00, $0C, $00
        ; 9 polygon filled
        .byte $00, $00, $0C, $00, $1E, $00, $7F, $80
        .byte $FF, $C0, $7F, $80, $1E, $00, $0C, $00

; Action icons (0=UNDO, 1=CLR).
ui_font_acticons:
        ; UNDO, stacked UN / DO
        .byte $94, $80, $96, $80, $95, $80, $F4, $80
        .byte $E3, $00, $94, $80, $94, $80, $E3, $00
        ; CLR
        .byte $00, $00, $F3, $00, $92, $80, $93, $00
        .byte $92, $80, $FE, $80, $00, $00, $00, $00

; 24x16 brush bank preview (3 bytes/row; left byte bit7 = col0).
ui_font_brushbank:
        .byte $00, $00, $00
        .byte $00, $38, $F9
        .byte $02, $7D, $FD
        .byte $27, $7D, $FD
        .byte $02, $7D, $FD
        .byte $00, $38, $F9
        .byte $00, $00, $01
        .byte $7C, $F3, $99
        .byte $7C, $F3, $99
        .byte $7C, $F0, $01
        .byte $7C, $00, $01
        .byte $02, $00, $21
        .byte $08, $02, $09
        .byte $02, $02, $21
        .byte $00, $00, $21
        .byte $FF, $FF, $FF
ui_font_asset_end:

        .cerror ui_font_toolicons - ui_font_asset_start != UI_FONT_TOOLICON_OFF, "tool icon offset does not match layout"
        .cerror ui_font_varicons - ui_font_asset_start != UI_FONT_VARICON_OFF, "variant icon offset does not match layout"
        .cerror ui_font_acticons - ui_font_asset_start != UI_FONT_ACTICON_OFF, "action icon offset does not match layout"
        .cerror ui_font_brushbank - ui_font_asset_start != UI_FONT_BRUSHBANK_OFF, "brush bank offset does not match layout"
        .cerror ui_font_asset_end - ui_font_asset_start != UI_FONT_ASSET_SIZE, "uifont asset size does not match layout"
