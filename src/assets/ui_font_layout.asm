;=======================================================================================
; UI font asset layout.
;
; The runtime loader DMAs the uifont PRG body into ATTIC_UI_FONT_PHYS. These
; offsets let resident code address the glyph groups without embedding the
; bitmap bytes in main.
;=======================================================================================

UI_FONT_GLYPH_BYTES     = 8
UI_FONT_BLANK_OFF       = 0
UI_FONT_DIGIT_OFF       = UI_FONT_BLANK_OFF + UI_FONT_GLYPH_BYTES
UI_FONT_UPPER_OFF       = UI_FONT_DIGIT_OFF + (10 * UI_FONT_GLYPH_BYTES)
UI_FONT_LOWER_OFF       = UI_FONT_UPPER_OFF + (26 * UI_FONT_GLYPH_BYTES)
UI_FONT_PUNCT_OFF       = UI_FONT_LOWER_OFF + (26 * UI_FONT_GLYPH_BYTES)
UI_FONT_PUNCT_COUNT     = 9

; Toolbar pictographs follow the glyphs (10x8 icons: 2 bytes/row, 8 rows).
; Variant icon order: 0 cfreehand-filled, 1 brushsel-poly, 2 rect-outline,
; 3 rect-filled, 4 circle-outline, 5 circle-filled, 6 ellipse-outline,
; 7 ellipse-filled, 8 polygon-outline, 9 polygon-filled.
UI_FONT_ICON_BYTES      = 16
UI_FONT_TOOLICON_OFF    = UI_FONT_PUNCT_OFF + (UI_FONT_PUNCT_COUNT * UI_FONT_GLYPH_BYTES)
UI_FONT_VARICON_OFF     = UI_FONT_TOOLICON_OFF + (16 * UI_FONT_ICON_BYTES)
UI_FONT_ACTICON_OFF     = UI_FONT_VARICON_OFF + (10 * UI_FONT_ICON_BYTES)
UI_FONT_BRUSHBANK_OFF   = UI_FONT_ACTICON_OFF + (2 * UI_FONT_ICON_BYTES)
UI_FONT_ASSET_SIZE      = UI_FONT_BRUSHBANK_OFF + (16 * 3)
