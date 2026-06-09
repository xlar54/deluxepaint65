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
UI_FONT_ASSET_SIZE      = UI_FONT_PUNCT_OFF + (7 * UI_FONT_GLYPH_BYTES)
