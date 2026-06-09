;=======================================================================================
; paint/ui.asm - DeluxePaint IV style chrome: title bar, narrow (24px) right toolbar
; with brush bank, 12x10 beveled tool buttons, UNDO/CLR actions, FG/BG colour
; indicator, and a 2x8 palette - all stacked in the 24px column.
;
; Buttons are raised (white top/left bevel, black bottom/right); the selected tool's
; button is drawn pressed (inverted bevel). Icons are 10x8 (button interior).
;=======================================================================================

;--- filled rect from immediates: x(w), y, w(w), h, colour ---
FILL    .macro x, y, w, h, col
        lda #<\x
        sta rect_x
        lda #>\x
        sta rect_x+1
        lda #\y
        sta rect_y
        lda #<\w
        sta rect_w
        lda #>\w
        sta rect_w+1
        lda #\h
        sta rect_h
        lda #\col
        sta rect_col
        lda #0
        sta rect_grad
        sec
        jsr draw_rect
.endmacro

;---------------------------------------------------------------------------------------
ui_draw:
        jsr ui_titlebar
        jsr ui_panel
        jsr ui_brush_bank
        jsr ui_tools_all
        jsr ui_colorind
        jsr ui_buttons
        jsr ui_palette
        rts

;---------------------------------------------------------------------------------------
ui_titlebar:
        #FILL 0, 0, SCREEN_W, TITLEBAR_H, TITLEBAR_COL
        jmp menu_bar_show_title          ; default: title/status (hover reveals menus)

;---------------------------------------------------------------------------------------
; ui_draw_title_text - draw the title/status strip with a resident bitmap UI font.
;
; DeluxePaint IV uses this strip as the Title Bar most of the time (program name,
; current brush mode, and optional feedback such as coordinates/fill/angles). Holding
; the menu button over it replaces the text with the Menu Bar. Because this text must
; change dynamically, keep it as a reusable bitmap string renderer rather than writing
; characters into the FCM screen-code map.
;---------------------------------------------------------------------------------------
UI_FONT_PTR = $F4               ; 4-byte Attic glyph pointer used while drawing UI text

ui_draw_title_text:
        lda #<ui_title_str
        sta $FA
        lda #>ui_title_str
        sta $FB
        lda #2
        sta ui_txt_x
        lda #0
        sta ui_txt_x+1
        lda #1
        sta ui_txt_y
        lda #0                  ; black text
        sta ui_txt_col
        jmp ui_draw_text_zp

;---------------------------------------------------------------------------------------
; ui_draw_text_zp - draw null-terminated text at $FA/$FB using ui_txt_x/y/col.
; Uses Commodore text bytes as emitted by .text: $C1-$DA uppercase, $41-$5A lowercase.
; The 8x8 font advances 8 pixels per character, matching the C64 character cell.
;---------------------------------------------------------------------------------------
ui_draw_text_zp:
        ldy #0
_udtz_loop:
        lda ($FA),y
        beq _udtz_done
        sty ui_txt_i
        jsr ui_draw_glyph8
        clc
        lda ui_txt_x
        adc #8
        sta ui_txt_x
        bcc +
        inc ui_txt_x+1
+       ldy ui_txt_i
        iny
        bra _udtz_loop
_udtz_done:
        rts

;---------------------------------------------------------------------------------------
; ui_draw_glyph8 - A = Commodore/PETSCII-ish text byte, draw an 8x8 glyph.
; Glyph rows live in the boot-loaded uifont asset at ATTIC_UI_FONT_PHYS.
; Unknown characters draw blank so menu/status text fails quiet instead of corrupting UI.
;---------------------------------------------------------------------------------------
ui_draw_glyph8:
        sta ui_font_char
        lda asset_uifont_ready
        bne +
        rts
+       jsr ui_font_set_blank

        lda ui_font_char
        cmp #$C1
        bcc _udg8_screen_upper_check
        cmp #$DB
        bcs _udg8_screen_upper_check
        sec
        sbc #$C1
        jsr ui_font_set_upper
        bra _udg8_draw

_udg8_screen_upper_check:
        cmp #$01
        bcc _udg8_digit_check
        cmp #$1B
        bcs _udg8_digit_check
        sec
        sbc #$01
        jsr ui_font_set_upper
        bra _udg8_draw

_udg8_digit_check:
        cmp #$30
        bcc _udg8_lower_check
        cmp #$3A
        bcs _udg8_lower_check
        sec
        sbc #$30
        jsr ui_font_set_digit
        bra _udg8_draw

_udg8_lower_check:
        cmp #$41
        bcc _udg8_ascii_lower_check
        cmp #$5B
        bcs _udg8_ascii_lower_check
        sec
        sbc #$41
        jsr ui_font_set_lower
        bra _udg8_draw

_udg8_ascii_lower_check:
        cmp #$61
        bcc _udg8_punct_check
        cmp #$7B
        bcs _udg8_punct_check
        sec
        sbc #$61
        jsr ui_font_set_lower
        bra _udg8_draw

_udg8_punct_check:
        cmp #$2C
        beq _udg8_comma
        cmp #$2E
        beq _udg8_dot
        cmp #$24
        beq _udg8_dollar
        cmp #$3A
        beq _udg8_colon
        cmp #$2F
        beq _udg8_slash
        cmp #$2D
        beq _udg8_hyphen
        cmp #$2A
        beq _udg8_degree
        bra _udg8_draw
_udg8_comma:
        lda #0
        bra _udg8_set_punct
_udg8_dot:
        lda #1
        bra _udg8_set_punct
_udg8_dollar:
        lda #2
        bra _udg8_set_punct
_udg8_colon:
        lda #3
        bra _udg8_set_punct
_udg8_slash:
        lda #4
        bra _udg8_set_punct
_udg8_hyphen:
        lda #5
        bra _udg8_set_punct
_udg8_degree:
        lda #6
_udg8_set_punct:
        jsr ui_font_set_punct

_udg8_draw:
        lda #0
        sta ui_font_row
_udg8_row:
        ldz ui_font_row
        lda [UI_FONT_PTR],z
        sta ui_font_bits
        lda #0
        sta ui_font_col
_udg8_col:
        asl ui_font_bits        ; bit7 is the leftmost pixel
        bcc _udg8_skip
        lda ui_txt_x
        clc
        adc ui_font_col
        sta plot_x
        lda ui_txt_x+1
        adc #0
        sta plot_x+1
        lda ui_txt_y
        clc
        adc ui_font_row
        sta plot_y
        lda ui_txt_col
        sta plot_col
        jsr plot_pixel
_udg8_skip:
        inc ui_font_col
        lda ui_font_col
        cmp #8
        bne _udg8_col
        inc ui_font_row
        lda ui_font_row
        cmp #8
        bne _udg8_row
        rts

ui_font_set_blank:
        lda #<(ATTIC_UI_FONT_ADDR + UI_FONT_BLANK_OFF)
        sta UI_FONT_PTR
        lda #>(ATTIC_UI_FONT_ADDR + UI_FONT_BLANK_OFF)
        sta UI_FONT_PTR+1
        bra ui_font_set_attic_high

ui_font_set_upper:
        jsr ui_font_index8
        clc
        adc #<(ATTIC_UI_FONT_ADDR + UI_FONT_UPPER_OFF)
        sta UI_FONT_PTR
        lda #>(ATTIC_UI_FONT_ADDR + UI_FONT_UPPER_OFF)
        adc #0
        sta UI_FONT_PTR+1
        bra ui_font_set_attic_high

ui_font_set_lower:
        jsr ui_font_index8
        clc
        adc #<(ATTIC_UI_FONT_ADDR + UI_FONT_LOWER_OFF)
        sta UI_FONT_PTR
        lda #>(ATTIC_UI_FONT_ADDR + UI_FONT_LOWER_OFF)
        adc #0
        sta UI_FONT_PTR+1
        bra ui_font_set_attic_high

ui_font_set_digit:
        jsr ui_font_index8
        clc
        adc #<(ATTIC_UI_FONT_ADDR + UI_FONT_DIGIT_OFF)
        sta UI_FONT_PTR
        lda #>(ATTIC_UI_FONT_ADDR + UI_FONT_DIGIT_OFF)
        adc #0
        sta UI_FONT_PTR+1
        bra ui_font_set_attic_high

ui_font_set_punct:
        jsr ui_font_index8
        clc
        adc #<(ATTIC_UI_FONT_ADDR + UI_FONT_PUNCT_OFF)
        sta UI_FONT_PTR
        lda #>(ATTIC_UI_FONT_ADDR + UI_FONT_PUNCT_OFF)
        adc #0
        sta UI_FONT_PTR+1

ui_font_set_attic_high:
        lda #ATTIC_UI_FONT_BANK
        sta UI_FONT_PTR+2
        lda #(ATTIC_UI_FONT_PHYS >> 24)
        sta UI_FONT_PTR+3
        rts

; A = 0-based glyph index -> A = index * 8.
ui_font_index8:
        asl
        asl
        asl
        rts
ui_panel:
        #FILL TOOLBOX_X, TITLEBAR_H, TOOLBOX_W, (SCREEN_H - TITLEBAR_H), TOOLBOX_BG
        rts

;---------------------------------------------------------------------------------------
; ui_brush_bank - draw the 24x16 DeluxePaint-style brush preview strip above the tools.
;---------------------------------------------------------------------------------------
ui_brush_bank:
        lda #<BRUSH_BANK_X
        sta bf_x
        lda #>BRUSH_BANK_X
        sta bf_x+1
        lda #BRUSH_BANK_Y
        sta bf_y
        lda #BRUSH_BANK_W
        sta bf_w
        lda #0
        sta bf_w+1
        lda #BRUSH_BANK_H
        sta bf_h
        lda #BTN_FACE
        sta bf_col
        jsr ui_box_fill

        ; Raised bevel for the whole brush bank: visual only, never inset/clicked.
        lda #<BRUSH_BANK_X
        sta bf_x
        lda #>BRUSH_BANK_X
        sta bf_x+1
        lda #BRUSH_BANK_Y
        sta bf_y
        lda #BRUSH_BANK_W
        sta bf_w
        lda #0
        sta bf_w+1
        lda #1
        sta bf_h
        lda #BTN_LIGHT
        sta bf_col
        jsr ui_box_fill

        lda #<BRUSH_BANK_X
        sta bf_x
        lda #>BRUSH_BANK_X
        sta bf_x+1
        lda #BRUSH_BANK_Y
        sta bf_y
        lda #1
        sta bf_w
        lda #0
        sta bf_w+1
        lda #BRUSH_BANK_H
        sta bf_h
        lda #BTN_LIGHT
        sta bf_col
        jsr ui_box_fill

        lda #<BRUSH_BANK_X
        sta bf_x
        lda #>BRUSH_BANK_X
        sta bf_x+1
        lda #(BRUSH_BANK_Y + BRUSH_BANK_H - 1)
        sta bf_y
        lda #BRUSH_BANK_W
        sta bf_w
        lda #0
        sta bf_w+1
        lda #1
        sta bf_h
        lda #BTN_DARK
        sta bf_col
        jsr ui_box_fill

        lda #<(BRUSH_BANK_X + BRUSH_BANK_W - 1)
        sta bf_x
        lda #>(BRUSH_BANK_X + BRUSH_BANK_W - 1)
        sta bf_x+1
        lda #BRUSH_BANK_Y
        sta bf_y
        lda #1
        sta bf_w
        lda #0
        sta bf_w+1
        lda #BRUSH_BANK_H
        sta bf_h
        lda #BTN_DARK
        sta bf_col
        jsr ui_box_fill

        lda #0
        sta br_idx
        sta br_row
_ubb_row:
        lda #0
        sta br_byte
_ubb_byte:
        ldx br_idx
        lda brush_bank_data,x
        sta br_bits
        inc br_idx
        lda #0
        sta br_bit
_ubb_bit:
        asl br_bits
        bcc _ubb_skip
        lda br_byte
        asl
        asl
        asl
        clc
        adc br_bit
        clc
        adc #<BRUSH_BANK_X
        sta plot_x
        lda #>BRUSH_BANK_X
        adc #0
        sta plot_x+1
        lda br_row
        clc
        adc #BRUSH_BANK_Y
        sta plot_y
        lda #ICON_COL
        sta plot_col
        jsr plot_pixel
_ubb_skip:
        inc br_bit
        lda br_bit
        cmp #8
        bne _ubb_bit
        inc br_byte
        lda br_byte
        cmp #3
        bne _ubb_byte
        inc br_row
        lda br_row
        cmp #BRUSH_BANK_H
        bne _ubb_row
        lda brush_shape
        cmp #BRUSH_CUSTOM
        beq _ubb_done
        jsr ui_brush_mark
_ubb_done:
        rts

;---------------------------------------------------------------------------------------
; ui_brush_mark - reverse-video selected brush cell (5 columns x 2 rows).
;---------------------------------------------------------------------------------------
ui_brush_mark:
        ldx brush_index

        lda brush_sel_xoff,x
        sta bm_xoff
        clc
        adc #<BRUSH_BANK_X
        sta bm_x
        lda #>BRUSH_BANK_X
        adc #0
        sta bm_x+1

        lda brush_sel_yoff,x
        sta bm_yoff
        clc
        adc #BRUSH_BANK_Y
        sta bm_y

        lda brush_sel_w,x
        sta bm_w
        lda brush_sel_h,x
        sta bm_h

        ; Black cell background; the brush pixels are redrawn in panel grey below.
        lda bm_x
        sta bf_x
        lda bm_x+1
        sta bf_x+1
        lda bm_y
        sta bf_y
        lda bm_w
        sta bf_w
        lda #0
        sta bf_w+1
        lda bm_h
        sta bf_h
        lda #ICON_COL
        sta bf_col
        jsr ui_box_fill

        lda #0
        sta bm_row
_ubm_row:
        lda bm_yoff
        clc
        adc bm_row
        sta bm_src_y
        lda #0
        sta bm_col
_ubm_col:
        lda bm_xoff
        clc
        adc bm_col
        sta bm_src_x

        lda bm_src_y
        asl
        clc
        adc bm_src_y             ; row * 3 bytes
        sta bm_idx
        lda bm_src_x
        lsr
        lsr
        lsr
        clc
        adc bm_idx
        tax
        lda brush_bank_data,x
        sta bm_bits
        lda bm_src_x
        and #7
        tax
        lda brush_bit_mask,x
        and bm_bits
        beq _ubm_skip

        lda bm_src_x
        clc
        adc #<BRUSH_BANK_X
        sta plot_x
        lda #>BRUSH_BANK_X
        adc #0
        sta plot_x+1
        lda bm_src_y
        clc
        adc #BRUSH_BANK_Y
        sta plot_y
        lda #BTN_FACE
        sta plot_col
        jsr plot_pixel

_ubm_skip:
        inc bm_col
        lda bm_col
        cmp bm_w
        bne _ubm_col
        inc bm_row
        lda bm_row
        cmp bm_h
        bne _ubm_row
        rts

;---------------------------------------------------------------------------------------
ui_tools_all:
        ldx #0
_uta:   stx ut_id
        jsr ui_draw_tool
        ldx ut_id
        inx
        cpx #TOOL_COUNT
        bne _uta
        rts

;---------------------------------------------------------------------------------------
; ui_draw_tool - draw one tool button + icon (X = tool id)
;---------------------------------------------------------------------------------------
ui_draw_tool:
        stx ut_id
        ; cell x: even id -> col0, odd id -> col1
        txa
        and #1
        beq _udt_c0
        lda #<TOOL_COL1_X
        sta ut_cx
        lda #>TOOL_COL1_X
        sta ut_cx+1
        bra _udt_row
_udt_c0:
        lda #<TOOL_COL0_X
        sta ut_cx
        lda #>TOOL_COL0_X
        sta ut_cx+1
_udt_row:
        ; ut_cy = TOOL_ROW0_Y + (id>>1)*10
        lda ut_id
        lsr
        sta ut_tmp              ; row
        asl
        asl
        asl                     ; row*8
        clc
        adc ut_tmp              ; row*9
        clc
        adc ut_tmp              ; row*10
        clc
        adc #TOOL_ROW0_Y
        sta ut_cy

        jsr ui_draw_button
        ldx ut_id
        jmp ui_draw_icon

;---------------------------------------------------------------------------------------
; ui_draw_button - 12x10 beveled button at (ut_cx, ut_cy); pressed if id == cur_tool
;---------------------------------------------------------------------------------------
ui_draw_button:
        ; right edge x = ut_cx + (TOOL_CELL_W-1), bottom edge y = ut_cy + (TOOL_CELL_H-1)
        clc
        lda ut_cx
        adc #TOOL_CELL_W-1
        sta ut_rx
        lda ut_cx+1
        adc #0
        sta ut_rx+1
        clc
        lda ut_cy
        adc #TOOL_CELL_H-1
        sta ut_by

        lda ut_id
        cmp cur_tool
        beq _ub_sel
        cmp #TOOL_GRID          ; Grid shows pressed while grid is on
        bne _ub_chksym
        lda grid_on
        bne _ub_sel
        bra _ub_raised
_ub_chksym:
        cmp #TOOL_SYMMETRY      ; SY shows pressed while symmetry is on
        bne _ub_chkmag
        lda sym_on
        bne _ub_sel
        bra _ub_raised
_ub_chkmag:
        cmp #TOOL_MAGNIFY       ; MG shows pressed while magnify is armed or on
        bne _ub_raised
        lda mag_on
        ora mag_pick
        bne _ub_sel
_ub_raised:
        lda #BTN_LIGHT
        sta ub_tl
        lda #BTN_DARK
        sta ub_br
        bra _ub_face
_ub_sel:
        lda #BTN_DARK
        sta ub_tl
        lda #BTN_LIGHT
        sta ub_br
_ub_face:
        ; face
        lda ut_cx
        sta bf_x
        lda ut_cx+1
        sta bf_x+1
        lda ut_cy
        sta bf_y
        lda #TOOL_CELL_W
        sta bf_w
        lda #0
        sta bf_w+1
        lda #TOOL_CELL_H
        sta bf_h
        lda #BTN_FACE
        sta bf_col
        jsr ui_box_fill
        ; top edge (tl)
        lda ut_cx
        sta bf_x
        lda ut_cx+1
        sta bf_x+1
        lda ut_cy
        sta bf_y
        lda #TOOL_CELL_W
        sta bf_w
        lda #0
        sta bf_w+1
        lda #1
        sta bf_h
        lda ub_tl
        sta bf_col
        jsr ui_box_fill
        ; left edge (tl)
        lda ut_cx
        sta bf_x
        lda ut_cx+1
        sta bf_x+1
        lda ut_cy
        sta bf_y
        lda #1
        sta bf_w
        lda #0
        sta bf_w+1
        lda #TOOL_CELL_H
        sta bf_h
        lda ub_tl
        sta bf_col
        jsr ui_box_fill
        ; bottom edge (br)
        lda ut_cx
        sta bf_x
        lda ut_cx+1
        sta bf_x+1
        lda ut_by
        sta bf_y
        lda #TOOL_CELL_W
        sta bf_w
        lda #0
        sta bf_w+1
        lda #1
        sta bf_h
        lda ub_br
        sta bf_col
        jsr ui_box_fill
        ; right edge (br)
        lda ut_rx
        sta bf_x
        lda ut_rx+1
        sta bf_x+1
        lda ut_cy
        sta bf_y
        lda #1
        sta bf_w
        lda #0
        sta bf_w+1
        lda #TOOL_CELL_H
        sta bf_h
        lda ub_br
        sta bf_col
        jsr ui_box_fill
        rts

;---------------------------------------------------------------------------------------
; ui_box_fill - filled rect from bf_x(w), bf_y, bf_w(w), bf_h, bf_col
;---------------------------------------------------------------------------------------
ui_box_fill:
        lda bf_x
        sta rect_x
        lda bf_x+1
        sta rect_x+1
        lda bf_y
        sta rect_y
        lda bf_w
        sta rect_w
        lda bf_w+1
        sta rect_w+1
        lda bf_h
        sta rect_h
        lda bf_col
        sta rect_col
        lda #0
        sta rect_grad
        sec
        jmp draw_rect

;---------------------------------------------------------------------------------------
; ui_draw_icon - blit the 10x8 pictograph for tool X at (ut_cx+1, ut_cy+1) in black.
; 2 bytes/row: left = cols 0..7 (bit7=col0), right = cols 8..9 (bit7=col8). id*16 fits X.
;---------------------------------------------------------------------------------------
ui_draw_icon:
        cpx #TOOL_RECT
        bne _udi_chk_cfreehand
        lda cur_tool
        cmp #TOOL_RECT
        bne _udi_chk_cfreehand
        ldx #TOOL_RECT
        lda shape_fill,x
        beq ui_draw_rect_outline_icon
        jmp ui_draw_rect_filled_icon
_udi_chk_cfreehand:
        cpx #TOOL_CIRCLE
        bne _udi_chk_cfreehand2
        lda cur_tool
        cmp #TOOL_CIRCLE
        bne _udi_chk_cfreehand2
        ldx #TOOL_CIRCLE
        lda shape_fill,x
        beq ui_draw_circle_outline_icon
        jmp ui_draw_circle_filled_icon
_udi_chk_cfreehand2:
        cpx #TOOL_ELLIPSE
        bne _udi_chk_cfreehand3
        lda cur_tool
        cmp #TOOL_ELLIPSE
        bne _udi_chk_cfreehand3
        ldx #TOOL_ELLIPSE
        lda shape_fill,x
        beq ui_draw_ellipse_outline_icon
        jmp ui_draw_ellipse_filled_icon
_udi_chk_cfreehand3:
        cpx #TOOL_POLYGON
        bne _udi_chk_cfreehand4
        lda cur_tool
        cmp #TOOL_POLYGON
        bne _udi_chk_cfreehand4
        ldx #TOOL_POLYGON
        lda shape_fill,x
        beq ui_draw_polygon_outline_icon
        jmp ui_draw_polygon_filled_icon
_udi_chk_cfreehand4:
        cpx #TOOL_CFREEHAND
        bne _udi_chk_text
        lda cfreehand_fill
        beq _udi_chk_text
        jmp ui_draw_cfreehand_filled_icon
_udi_chk_text:
        cpx #TOOL_BRUSHSEL
        bne _udi_chk_text2
        lda brushsel_poly_mode
        beq _udi_chk_text2
        jmp ui_draw_brushsel_poly_icon
_udi_chk_text2:
        cpx #TOOL_TEXT
        beq ui_draw_text_icon
        txa
        asl
        asl
        asl
        asl                     ; id*16
        sta ico_idx
        lda #0
        sta ico_row
_udi_row:
        ldx ico_idx
        lda icon_data,x         ; cols 0..7
        sta ico_hi8
        inx
        lda icon_data,x         ; cols 8..9 (top 2 bits)
        sta ico_lo8
        lda #0
        sta ico_col
_udi_bit:
        asl ico_lo8
        rol ico_hi8             ; carry = next leftmost pixel (col0 first)
        bcc _udi_skip
        ; plot_x = ut_cx + 1 + ico_col
        lda ico_col
        clc
        adc #1
        clc
        adc ut_cx
        sta plot_x
        lda ut_cx+1
        adc #0
        sta plot_x+1
        ; plot_y = ut_cy + 1 + ico_row
        lda ut_cy
        clc
        adc #1
        clc
        adc ico_row
        sta plot_y
        lda #ICON_COL
        sta plot_col
        jsr plot_pixel
_udi_skip:
        inc ico_col
        lda ico_col
        cmp #ICON_W
        bne _udi_bit
        inc ico_idx
        inc ico_idx
        inc ico_row
        lda ico_row
        cmp #ICON_H
        bne _udi_row
        rts

; Filled Freehand Shape icon: black field with the filled-shape bitmap knocked
; back to the normal grey button face, matching DPaint's inverted filled-tool cue.
ui_draw_cfreehand_filled_icon:
        clc
        lda ut_cx
        adc #1
        sta bf_x
        lda ut_cx+1
        adc #0
        sta bf_x+1
        clc
        lda ut_cy
        adc #1
        sta bf_y
        lda #ICON_W
        sta bf_w
        lda #0
        sta bf_w+1
        lda #ICON_H
        sta bf_h
        lda #ICON_COL
        sta bf_col
        jsr ui_box_fill

        lda #0
        sta ico_idx
        sta ico_row
_udcfi_row:
        ldx ico_idx
        lda icon_cfreehand_filled_data,x
        sta ico_hi8
        inx
        lda icon_cfreehand_filled_data,x
        sta ico_lo8
        lda #0
        sta ico_col
_udcfi_bit:
        asl ico_lo8
        rol ico_hi8
        bcc _udcfi_skip
        lda ico_col
        clc
        adc #1
        clc
        adc ut_cx
        sta plot_x
        lda ut_cx+1
        adc #0
        sta plot_x+1
        lda ut_cy
        clc
        adc #1
        clc
        adc ico_row
        sta plot_y
        lda #BTN_FACE
        sta plot_col
        jsr plot_pixel
_udcfi_skip:
        inc ico_col
        lda ico_col
        cmp #ICON_W
        bne _udcfi_bit
        inc ico_idx
        inc ico_idx
        inc ico_row
        lda ico_row
        cmp #ICON_H
        bne _udcfi_row
        rts

ui_draw_brushsel_poly_icon:
        lda #0
        sta ico_idx
        sta ico_row
_udbpi_row:
        ldx ico_idx
        lda icon_brushsel_poly_data,x
        sta ico_hi8
        inx
        lda icon_brushsel_poly_data,x
        sta ico_lo8
        lda #0
        sta ico_col
_udbpi_bit:
        asl ico_lo8
        rol ico_hi8
        bcc _udbpi_skip
        lda ico_col
        clc
        adc #1
        clc
        adc ut_cx
        sta plot_x
        lda ut_cx+1
        adc #0
        sta plot_x+1
        lda ut_cy
        clc
        adc #1
        clc
        adc ico_row
        sta plot_y
        lda #ICON_COL
        sta plot_col
        jsr plot_pixel
_udbpi_skip:
        inc ico_col
        lda ico_col
        cmp #ICON_W
        bne _udbpi_bit
        inc ico_idx
        inc ico_idx
        inc ico_row
        lda ico_row
        cmp #ICON_H
        bne _udbpi_row
        rts

ui_draw_rect_outline_icon:
        lda #0
        sta ico_idx
        sta ico_row
_udroi_row:
        ldx ico_idx
        lda icon_rect_outline_data,x
        sta ico_hi8
        inx
        lda icon_rect_outline_data,x
        sta ico_lo8
        lda #0
        sta ico_col
_udroi_bit:
        asl ico_lo8
        rol ico_hi8
        bcc _udroi_skip
        lda ico_col
        clc
        adc #1
        clc
        adc ut_cx
        sta plot_x
        lda ut_cx+1
        adc #0
        sta plot_x+1
        lda ut_cy
        clc
        adc #1
        clc
        adc ico_row
        sta plot_y
        lda #ICON_COL
        sta plot_col
        jsr plot_pixel
_udroi_skip:
        inc ico_col
        lda ico_col
        cmp #ICON_W
        bne _udroi_bit
        inc ico_idx
        inc ico_idx
        inc ico_row
        lda ico_row
        cmp #ICON_H
        bne _udroi_row
        rts

ui_draw_rect_filled_icon:
        lda #0
        sta ico_idx
        sta ico_row
_udrfi_row:
        ldx ico_idx
        lda icon_rect_filled_data,x
        sta ico_hi8
        inx
        lda icon_rect_filled_data,x
        sta ico_lo8
        lda #0
        sta ico_col
_udrfi_bit:
        asl ico_lo8
        rol ico_hi8
        bcc _udrfi_skip
        lda ico_col
        clc
        adc #1
        clc
        adc ut_cx
        sta plot_x
        lda ut_cx+1
        adc #0
        sta plot_x+1
        lda ut_cy
        clc
        adc #1
        clc
        adc ico_row
        sta plot_y
        lda #ICON_COL
        sta plot_col
        jsr plot_pixel
_udrfi_skip:
        inc ico_col
        lda ico_col
        cmp #ICON_W
        bne _udrfi_bit
        inc ico_idx
        inc ico_idx
        inc ico_row
        lda ico_row
        cmp #ICON_H
        bne _udrfi_row
        rts

ui_draw_circle_outline_icon:
        lda #0
        sta ico_idx
        sta ico_row
_udcoi_row:
        ldx ico_idx
        lda icon_circle_outline_data,x
        sta ico_hi8
        inx
        lda icon_circle_outline_data,x
        sta ico_lo8
        lda #0
        sta ico_col
_udcoi_bit:
        asl ico_lo8
        rol ico_hi8
        bcc _udcoi_skip
        lda ico_col
        clc
        adc #1
        clc
        adc ut_cx
        sta plot_x
        lda ut_cx+1
        adc #0
        sta plot_x+1
        lda ut_cy
        clc
        adc #1
        clc
        adc ico_row
        sta plot_y
        lda #ICON_COL
        sta plot_col
        jsr plot_pixel
_udcoi_skip:
        inc ico_col
        lda ico_col
        cmp #ICON_W
        bne _udcoi_bit
        inc ico_idx
        inc ico_idx
        inc ico_row
        lda ico_row
        cmp #ICON_H
        bne _udcoi_row
        rts

ui_draw_circle_filled_icon:
        lda #0
        sta ico_idx
        sta ico_row
_udcfi2_row:
        ldx ico_idx
        lda icon_circle_filled_data,x
        sta ico_hi8
        inx
        lda icon_circle_filled_data,x
        sta ico_lo8
        lda #0
        sta ico_col
_udcfi2_bit:
        asl ico_lo8
        rol ico_hi8
        bcc _udcfi2_skip
        lda ico_col
        clc
        adc #1
        clc
        adc ut_cx
        sta plot_x
        lda ut_cx+1
        adc #0
        sta plot_x+1
        lda ut_cy
        clc
        adc #1
        clc
        adc ico_row
        sta plot_y
        lda #ICON_COL
        sta plot_col
        jsr plot_pixel
_udcfi2_skip:
        inc ico_col
        lda ico_col
        cmp #ICON_W
        bne _udcfi2_bit
        inc ico_idx
        inc ico_idx
        inc ico_row
        lda ico_row
        cmp #ICON_H
        bne _udcfi2_row
        rts

ui_draw_ellipse_outline_icon:
        lda #0
        sta ico_idx
        sta ico_row
_udeoi_row:
        ldx ico_idx
        lda icon_ellipse_outline_data,x
        sta ico_hi8
        inx
        lda icon_ellipse_outline_data,x
        sta ico_lo8
        lda #0
        sta ico_col
_udeoi_bit:
        asl ico_lo8
        rol ico_hi8
        bcc _udeoi_skip
        lda ico_col
        clc
        adc #1
        clc
        adc ut_cx
        sta plot_x
        lda ut_cx+1
        adc #0
        sta plot_x+1
        lda ut_cy
        clc
        adc #1
        clc
        adc ico_row
        sta plot_y
        lda #ICON_COL
        sta plot_col
        jsr plot_pixel
_udeoi_skip:
        inc ico_col
        lda ico_col
        cmp #ICON_W
        bne _udeoi_bit
        inc ico_idx
        inc ico_idx
        inc ico_row
        lda ico_row
        cmp #ICON_H
        bne _udeoi_row
        rts

ui_draw_ellipse_filled_icon:
        lda #0
        sta ico_idx
        sta ico_row
_udefi_row:
        ldx ico_idx
        lda icon_ellipse_filled_data,x
        sta ico_hi8
        inx
        lda icon_ellipse_filled_data,x
        sta ico_lo8
        lda #0
        sta ico_col
_udefi_bit:
        asl ico_lo8
        rol ico_hi8
        bcc _udefi_skip
        lda ico_col
        clc
        adc #1
        clc
        adc ut_cx
        sta plot_x
        lda ut_cx+1
        adc #0
        sta plot_x+1
        lda ut_cy
        clc
        adc #1
        clc
        adc ico_row
        sta plot_y
        lda #ICON_COL
        sta plot_col
        jsr plot_pixel
_udefi_skip:
        inc ico_col
        lda ico_col
        cmp #ICON_W
        bne _udefi_bit
        inc ico_idx
        inc ico_idx
        inc ico_row
        lda ico_row
        cmp #ICON_H
        bne _udefi_row
        rts

ui_draw_polygon_outline_icon:
        lda #0
        sta ico_idx
        sta ico_row
_udpoi_row:
        ldx ico_idx
        lda icon_polygon_outline_data,x
        sta ico_hi8
        inx
        lda icon_polygon_outline_data,x
        sta ico_lo8
        lda #0
        sta ico_col
_udpoi_bit:
        asl ico_lo8
        rol ico_hi8
        bcc _udpoi_skip
        lda ico_col
        clc
        adc #1
        clc
        adc ut_cx
        sta plot_x
        lda ut_cx+1
        adc #0
        sta plot_x+1
        lda ut_cy
        clc
        adc #1
        clc
        adc ico_row
        sta plot_y
        lda #ICON_COL
        sta plot_col
        jsr plot_pixel
_udpoi_skip:
        inc ico_col
        lda ico_col
        cmp #ICON_W
        bne _udpoi_bit
        inc ico_idx
        inc ico_idx
        inc ico_row
        lda ico_row
        cmp #ICON_H
        bne _udpoi_row
        rts

ui_draw_polygon_filled_icon:
        lda #0
        sta ico_idx
        sta ico_row
_udpfi_row:
        ldx ico_idx
        lda icon_polygon_filled_data,x
        sta ico_hi8
        inx
        lda icon_polygon_filled_data,x
        sta ico_lo8
        lda #0
        sta ico_col
_udpfi_bit:
        asl ico_lo8
        rol ico_hi8
        bcc _udpfi_skip
        lda ico_col
        clc
        adc #1
        clc
        adc ut_cx
        sta plot_x
        lda ut_cx+1
        adc #0
        sta plot_x+1
        lda ut_cy
        clc
        adc #1
        clc
        adc ico_row
        sta plot_y
        lda #ICON_COL
        sta plot_col
        jsr plot_pixel
_udpfi_skip:
        inc ico_col
        lda ico_col
        cmp #ICON_W
        bne _udpfi_bit
        inc ico_idx
        inc ico_idx
        inc ico_row
        lda ico_row
        cmp #ICON_H
        bne _udpfi_row
        rts

; Text uses the boot-loaded UI font asset instead of a hand-coded pictograph.
ui_draw_text_icon:
        clc
        lda ut_cx
        adc #2
        sta ui_txt_x
        lda ut_cx+1
        adc #0
        sta ui_txt_x+1
        clc
        lda ut_cy
        adc #1
        sta ui_txt_y
        lda #ICON_COL
        sta ui_txt_col
        lda #$C1                ; uppercase A in the loaded UI font
        jmp ui_draw_glyph8

;---------------------------------------------------------------------------------------
; ui_draw_action_icon - blit the 10x8 action icon for X (0=UNDO, 1=CLR).
;---------------------------------------------------------------------------------------
ui_draw_action_icon:
        txa
        asl
        asl
        asl
        asl                     ; id*16
        sta ico_idx
        lda #0
        sta ico_row
_udai_row:
        ldx ico_idx
        lda action_icon_data,x
        sta ico_hi8
        inx
        lda action_icon_data,x
        sta ico_lo8
        lda #0
        sta ico_col
_udai_bit:
        asl ico_lo8
        rol ico_hi8
        bcc _udai_skip
        lda ico_col
        clc
        adc #1
        clc
        adc ut_cx
        sta plot_x
        lda ut_cx+1
        adc #0
        sta plot_x+1
        lda ut_cy
        clc
        adc #1
        clc
        adc ico_row
        sta plot_y
        lda #ICON_COL
        sta plot_col
        jsr plot_pixel
_udai_skip:
        inc ico_col
        lda ico_col
        cmp #ICON_W
        bne _udai_bit
        inc ico_idx
        inc ico_idx
        inc ico_row
        lda ico_row
        cmp #ICON_H
        bne _udai_row
        rts

;---------------------------------------------------------------------------------------
; ui_colorind - FG/BG colour indicator (BG behind, FG in front)
;---------------------------------------------------------------------------------------
ui_colorind:
        lda #<COLIND_BG_X
        sta rect_x
        lda #>COLIND_BG_X
        sta rect_x+1
        lda #COLIND_BG_Y
        sta rect_y
        lda #COLIND_RW
        sta rect_w
        lda #0
        sta rect_w+1
        lda #COLIND_RH
        sta rect_h
        lda cur_bg
        sta rect_col
        lda #0
        sta rect_grad
        sec
        jsr draw_rect

        lda #<COLIND_FG_X
        sta rect_x
        lda #>COLIND_FG_X
        sta rect_x+1
        lda #COLIND_FG_Y
        sta rect_y
        lda #COLIND_RW
        sta rect_w
        lda #0
        sta rect_w+1
        lda #COLIND_RH
        sta rect_h
        lda cur_fg
        sta rect_col
        lda #0
        sta rect_grad
        sec
        jmp draw_rect

;---------------------------------------------------------------------------------------
; ui_buttons - UNDO / CLR action row below the tool matrix.
;---------------------------------------------------------------------------------------
ui_buttons:
        lda #$FF                ; action buttons are raised, never selected/inset
        sta ut_id
        lda #<ACTION_UNDO_X
        sta ut_cx
        lda #>ACTION_UNDO_X
        sta ut_cx+1
        lda #ACTION_ROW_Y
        sta ut_cy
        jsr ui_draw_button
        ldx #0                  ; UNDO icon
        jsr ui_draw_action_icon

        lda #$FF
        sta ut_id
        lda #<ACTION_CLR_X
        sta ut_cx
        lda #>ACTION_CLR_X
        sta ut_cx+1
        lda #ACTION_ROW_Y
        sta ut_cy
        jsr ui_draw_button
        ldx #1                  ; CLR icon
        jmp ui_draw_action_icon

;---------------------------------------------------------------------------------------
; ui_palette - 16 swatches, 2 cols x 8 rows
;---------------------------------------------------------------------------------------
ui_palette:
        ldx #0
_up:    stx up_i
        ; x = PAL_X + (i & 1) * PAL_SW_W
        txa
        and #1
        beq _up_c0
        lda #PAL_SW_W
        bra _up_xset
_up_c0:
        lda #0
_up_xset:
        clc
        adc #<PAL_X
        sta rect_x
        lda #0
        adc #>PAL_X
        sta rect_x+1
        ; y = PAL_Y + (i>>1)*PAL_SW_H   (PAL_SW_H = 6)
        lda up_i
        lsr
        sta up_row              ; row
        asl                     ; 2*row
        clc
        adc up_row              ; 3*row
        asl                     ; 6*row
        clc
        adc #PAL_Y
        sta rect_y
        lda #PAL_SW_W
        sta rect_w
        lda #0
        sta rect_w+1
        lda #PAL_SW_H
        sta rect_h
        lda up_i                ; colour = index
        sta rect_col
        lda #0
        sta rect_grad
        sec
        jsr draw_rect
        ldx up_i
        inx
        cpx #PAL_COUNT
        bne _up
        rts

;---------------------------------------------------------------------------------------
; ui_clear_canvas - fill the page (left of toolbar) with the background colour
;---------------------------------------------------------------------------------------
ui_clear_canvas:
        jsr undo_capture
        lda #<CANVAS_X0
        sta rect_x
        lda #>CANVAS_X0
        sta rect_x+1
        lda #CANVAS_Y0
        sta rect_y
        lda #<TOOLBOX_X         ; width = canvas (x 0..CANVAS_X1)
        sta rect_w
        lda #>TOOLBOX_X
        sta rect_w+1
        lda #(SCREEN_H - CANVAS_Y0)
        sta rect_h
        lda cur_bg
        sta rect_col
        lda #0
        sta rect_grad
        sec
        jmp draw_rect

;---------------------------------------------------------------------------------------
; ui_colorpick_enter / ui_colorpick_update
; Click the colour indicator to arm the DPaint eyedropper. The next left/right click
; samples the visible screen pixel into foreground/background respectively.
;---------------------------------------------------------------------------------------
ui_colorpick_enter:
        jsr tool_cancel_edit
        lda #1
        sta color_pick_active
        rts

; Carry set if the picker is active and normal input should be skipped this frame.
ui_colorpick_update:
        lda color_pick_active
        bne _ucpu_active
        lda KEY_ASCII
        cmp #$2C                ; comma = DPaint eyedropper shortcut
        beq _ucpu_comma
        clc
        rts
_ucpu_comma:
        lda cur_tool
        cmp #TOOL_TEXT
        bne _ucpu_comma_open
        lda tx_active
        beq _ucpu_comma_open
        clc
        rts
_ucpu_comma_open:
        lda #0
        sta KEY_ASCII
        jsr ui_colorpick_enter
        sec
        rts
_ucpu_active:
        lda KEY_ASCII
        cmp #$1B                ; ESC cancels the eyedropper
        bne _ucpu_mouse
        lda #0
        sta KEY_ASCII
        sta color_pick_active
        sec
        rts
_ucpu_mouse:
        lda mouse_left_click
        beq _ucpu_right
        jsr ui_colorpick_sample
        sta cur_fg
        bra _ucpu_done
_ucpu_right:
        lda mouse_right_click
        beq _ucpu_still
        jsr ui_colorpick_sample
        sta cur_bg
_ucpu_done:
        lda #0
        sta color_pick_active
        jsr ui_colorind
        sec
        rts
_ucpu_still:
        sec
        rts

ui_colorpick_sample:
        lda mag_suppress
        sta ucp_saved_mag_suppress
        lda #1
        sta mag_suppress
        lda mouse_x
        sta plot_x
        lda mouse_x+1
        sta plot_x+1
        lda mouse_y
        sta plot_y
        jsr canvas_get_pixel
        pha
        lda ucp_saved_mag_suppress
        sta mag_suppress
        pla
        rts

; Carry set if the mouse is over the overlapping FG/BG colour indicator.
ui_colorind_hit:
        lda mouse_x+1
        cmp #>COLIND_FG_X
        bcc _ucih_no
        bne _ucih_chk_end
        lda mouse_x
        cmp #<COLIND_FG_X
        bcc _ucih_no
_ucih_chk_end:
        lda mouse_x+1
        cmp #>(COLIND_BG_X + COLIND_RW)
        bcc _ucih_y
        bne _ucih_no
        lda mouse_x
        cmp #<(COLIND_BG_X + COLIND_RW)
        bcs _ucih_no
_ucih_y:
        lda mouse_y
        cmp #COLIND_FG_Y
        bcc _ucih_no
        cmp #(COLIND_BG_Y + COLIND_RH)
        bcs _ucih_no
        sec
        rts
_ucih_no:
        clc
        rts

;=======================================================================================
; ui_handle_click - route a click in the toolbar (x >= TOOLBOX_X)
;=======================================================================================
ui_handle_click:
        ; --- built-in brush strip? ---
        lda mouse_y
        cmp #BRUSH_BANK_Y
        bcc _uhc_done
        cmp #TOOL_ROW0_Y
        bcs _uhc_tools
        jsr tool_cancel_edit
        jsr ui_handle_brush_click
        rts

        ; --- tool grid? ---
_uhc_tools:
        cmp #TOOLS_BOTTOM
        bcs _uhc_below
        ; row = (y - TOOL_ROW0_Y) / TOOL_CELL_H
        sec
        sbc #TOOL_ROW0_Y
        ldx #0
_uhc_rdiv:
        cmp #TOOL_CELL_H
        bcc _uhc_rdone
        sec
        sbc #TOOL_CELL_H
        inx
        bra _uhc_rdiv
_uhc_rdone:
        txa
        asl                     ; row*2 = col0 id
        sta uhc_tmp
        ; column: x >= TOOL_COL1_X ?
        lda mouse_x+1
        cmp #>TOOL_COL1_X
        bcc _uhc_col0
        bne _uhc_col1
        lda mouse_x
        cmp #<TOOL_COL1_X
        bcc _uhc_col0
_uhc_col1:
        inc uhc_tmp
_uhc_col0:
        lda uhc_tmp
        cmp #TOOL_COUNT
        bcs _uhc_done
        cmp #TOOL_GRID
        beq _uhc_grid
        cmp #TOOL_SYMMETRY
        beq _uhc_sym
        cmp #TOOL_MAGNIFY
        beq _uhc_mag
        cmp #TOOL_ZOOM
        beq _uhc_zoom
        ; normal tool select - leave magnify (or cancel its pick) first if active
        lda mag_on
        ora mag_pick
        beq _uhc_seltool
        jsr mag_leave
_uhc_seltool:
        jsr tool_cancel_edit
        lda uhc_tmp
        cmp #TOOL_CFREEHAND
        bne _uhc_storetool
        jsr ui_select_cfreehand
        jsr ui_tools_all
        rts
_uhc_storetool:
        cmp #TOOL_BRUSHSEL
        beq _uhc_brushsel
        cmp #TOOL_RECT
        beq _uhc_splitshape
        cmp #TOOL_CIRCLE
        beq _uhc_splitshape
        cmp #TOOL_ELLIPSE
        beq _uhc_splitshape
        cmp #TOOL_POLYGON
        beq _uhc_splitshape
        sta cur_tool
        jsr ui_tools_all
        rts
_uhc_splitshape:
        jsr ui_select_split_shape
        jsr ui_tools_all
        rts
_uhc_brushsel:
        lda cur_tool
        cmp #TOOL_BRUSHSEL
        beq _uhc_brushsel_poly
        lda #0
        sta brushsel_poly_mode
        lda #TOOL_BRUSHSEL
        sta cur_tool
        jsr ui_tools_all
        rts
_uhc_brushsel_poly:
        lda #1
        sta brushsel_poly_mode
        lda #TOOL_BRUSHSEL
        sta cur_tool
        jsr ui_tools_all
        rts
_uhc_grid:
        jsr tool_cancel_edit
        lda grid_on
        eor #1
        sta grid_on
        jsr ui_tools_all
        rts
_uhc_sym:
        jsr tool_cancel_edit
        lda sym_on              ; symmetry is a toggle, not a draw tool
        eor #1
        sta sym_on
        jsr ui_tools_all
        rts
_uhc_mag:
        jmp mag_toggle          ; magnify is modal: arm pick / exit (tools.asm)
_uhc_zoom:
        jsr tool_cancel_edit
        jsr mag_zoom_in
        jsr ui_tools_all
        rts

_uhc_below:
        ; --- UNDO / CLR action row ---
        lda mouse_y
        cmp #ACTION_ROW_Y
        bcc _uhc_done
        cmp #(ACTION_ROW_Y + ACTION_BUTTON_H)
        bcs _uhc_pal
        lda mouse_x+1
        cmp #>ACTION_CLR_X
        bcc _uhc_undo
        bne _uhc_clr
        lda mouse_x
        cmp #<ACTION_CLR_X
        bcc _uhc_undo
_uhc_clr:
        jmp ui_clear_canvas
_uhc_undo:
        jmp undo_perform

_uhc_pal:
        jsr ui_colorind_hit
        bcc _uhc_pal_swatches
        jmp ui_colorpick_enter
_uhc_pal_swatches:
        ; --- palette ---
        lda mouse_y
        cmp #PAL_Y
        bcc _uhc_done
        cmp #(PAL_Y + PAL_ROWS * PAL_SW_H)
        bcs _uhc_done
        sec
        sbc #PAL_Y
        ldx #0
_uhc_pdiv:
        cmp #PAL_SW_H
        bcc _uhc_pdone
        sec
        sbc #PAL_SW_H
        inx
        bra _uhc_pdiv
_uhc_pdone:
        txa
        asl                     ; row*2
        sta uhc_tmp
        ; column: x >= PAL_X + PAL_SW_W ?
        lda mouse_x+1
        cmp #>(PAL_X + PAL_SW_W)
        bcc _uhc_pcol0
        bne _uhc_pcol1
        lda mouse_x
        cmp #<(PAL_X + PAL_SW_W)
        bcc _uhc_pcol0
_uhc_pcol1:
        inc uhc_tmp
_uhc_pcol0:
        lda uhc_tmp
        cmp #PAL_COUNT
        bcs _uhc_done
        jsr tool_cancel_edit
        lda uhc_tmp
        sta cur_fg
        jsr ui_colorind
_uhc_done:
        rts

;---------------------------------------------------------------------------------------
; ui_select_cfreehand - CF icon is split by its diagonal:
; upper-left = Continuous Freehand, lower-right = Filled Freehand Shape.
;---------------------------------------------------------------------------------------
ui_select_cfreehand:
        lda #TOOL_CFREEHAND
        sta cur_tool

        lda mouse_x
        sec
        sbc #<TOOL_COL1_X
        sta ui_cf_sum
        lda mouse_y
        sec
        sbc #TOOL_ROW0_Y
        clc
        adc ui_cf_sum
        cmp #TOOL_CELL_H
        bcc _usc_cont
        lda #1
        bra _usc_store
_usc_cont:
        lda #0
_usc_store:
        sta cfreehand_fill
        rts

;---------------------------------------------------------------------------------------
; ui_select_split_shape - split shape icons select outline vs filled by the diagonal.
; upper-left = outline, lower-right/right filled side = filled shape.
;---------------------------------------------------------------------------------------
ui_select_split_shape:
        lda uhc_tmp
        sta cur_tool

        ; local x within the 12px tool cell
        lda uhc_tmp
        and #1
        bne _ussh_col1
        lda mouse_x
        sec
        sbc #<TOOL_COL0_X
        bra _ussh_xdone
_ussh_col1:
        lda mouse_x
        sec
        sbc #<TOOL_COL1_X
_ussh_xdone:
        sta ui_cf_sum

        ; local y within the 10px tool cell
        lda uhc_tmp
        lsr
        sta up_i                ; row
        asl
        asl
        asl                     ; row*8
        sta up_row
        lda up_i
        asl                     ; row*2
        clc
        adc up_row              ; row*10
        clc
        adc #TOOL_ROW0_Y
        sta up_row
        lda mouse_y
        sec
        sbc up_row
        clc
        adc ui_cf_sum
        cmp #TOOL_CELL_H
        bcc _ussh_outline
        lda #1
        bra _ussh_store
_ussh_outline:
        lda #0
_ussh_store:
        ldx uhc_tmp
        sta shape_fill,x
        rts

;---------------------------------------------------------------------------------------
; ui_handle_brush_click - select one of the ten built-in brushes in the 24x16 strip.
; Uses per-brush boxes so the compact DPaint-style layout can mix rows/dot clusters.
;---------------------------------------------------------------------------------------
ui_handle_brush_click:
        lda mouse_x+1
        cmp #>BRUSH_BANK_X
        bne _uhbc_done
        lda mouse_x
        sec
        sbc #<BRUSH_BANK_X
        cmp #BRUSH_BANK_W
        bcs _uhbc_done
        sta ubc_x

        lda mouse_y
        sec
        sbc #BRUSH_BANK_Y
        cmp #BRUSH_BANK_H
        bcs _uhbc_done
        sta ubc_y

        ldx #9                  ; later/lower dot boxes win if hit boxes touch
_uhbc_try:
        lda ubc_x
        cmp brush_sel_xoff,x
        bcc _uhbc_next
        sec
        sbc brush_sel_xoff,x
        cmp brush_sel_w,x
        bcs _uhbc_next

        lda ubc_y
        cmp brush_sel_yoff,x
        bcc _uhbc_next
        sec
        sbc brush_sel_yoff,x
        cmp brush_sel_h,x
        bcs _uhbc_next

        txa
        sta brush_index
        tax
        lda brush_pick_shape,x
        sta brush_shape
        lda brush_pick_size,x
        sta brush_size
        jsr ui_brush_bank
        rts
_uhbc_next:
        dex
        bpl _uhbc_try
_uhbc_done:
        rts

;=======================================================================================
; ui_handle_rclick - right-click in the toolbar:
; Palette swatches set BG colour. Outline tools open Spacing. Fill and
; filled-shape tools open Fill Type. Airbrush starts SIZE mode; Zoom shrinks scale.
;=======================================================================================
ui_handle_rclick:
        lda mouse_y
        cmp #TOOL_ROW0_Y
        bcc _uhr_done
        cmp #TOOLS_BOTTOM
        bcs _uhr_pal
        sec
        sbc #TOOL_ROW0_Y
        ldx #0
_uhr_rdiv:
        cmp #TOOL_CELL_H
        bcc _uhr_rdone
        sec
        sbc #TOOL_CELL_H
        inx
        bra _uhr_rdiv
_uhr_rdone:
        txa
        cmp #2                  ; row 2: Fill | Airbrush
        bne _uhr_not_airrow
        lda mouse_x+1
        cmp #>TOOL_COL1_X
        bcc _uhr_airrow_lo
        bne _uhr_airrow_force
        lda mouse_x
        cmp #<(TOOL_COL1_X-2)   ; forgive clicks on the shared bevel/divider
        bcc _uhr_airrow_lo
_uhr_airrow_force:
        lda #TOOL_AIRBRUSH
        sta uhc_tmp
        bra _uhr_col0
_uhr_airrow_lo:
        txa
_uhr_not_airrow:
        asl                     ; row*2 = col0 id
        sta uhc_tmp
        lda mouse_x+1
        cmp #>TOOL_COL1_X
        bcc _uhr_col0
        bne _uhr_col1
        lda mouse_x
        cmp #<TOOL_COL1_X
        bcc _uhr_col0
_uhr_col1:
        inc uhc_tmp
_uhr_col0:
        ldx uhc_tmp
        cpx #TOOL_COUNT
        bcs _uhr_done
        jsr tool_cancel_edit
        ldx uhc_tmp
        cpx #TOOL_ZOOM
        beq _uhr_zoomout
        cpx #TOOL_FILL
        beq _uhr_filltype
        cpx #TOOL_CFREEHAND
        beq _uhr_cfreehand
        cpx #TOOL_LINE
        beq _uhr_spacing
        cpx #TOOL_CURVE
        beq _uhr_spacing
        cpx #TOOL_AIRBRUSH
        beq _uhr_airbrush
        cpx #TOOL_GRID
        beq _uhr_gridcycle
        cpx #TOOL_BRUSHSEL
        beq _uhr_restore_brush
        cpx #TOOL_RECT
        beq _uhr_splitshape
        cpx #TOOL_CIRCLE
        beq _uhr_splitshape
        cpx #TOOL_ELLIPSE
        beq _uhr_splitshape
        cpx #TOOL_POLYGON
        beq _uhr_splitshape
        bra _uhr_done
_uhr_zoomout:
        jsr mag_zoom_out
        jsr ui_tools_all
        rts
_uhr_airbrush:
        jsr air_size_invoke
        jsr ui_tools_all
        rts
_uhr_spacing:
        jsr ovr_spacing_invoke
        jsr ui_tools_all
        rts
_uhr_gridcycle:
        jsr grid_cycle_spacing
        jsr ui_tools_all
        rts
_uhr_filltype:
        jsr ovr_filltype_invoke
        jsr ui_tools_all
        rts
_uhr_cfreehand:
        lda cfreehand_fill
        bne _uhr_filltype
        jsr ui_select_cfreehand
        lda cfreehand_fill
        bne _uhr_cfreehand_draw
        jsr ovr_spacing_invoke
_uhr_cfreehand_draw:
        jsr ui_tools_all
        rts
_uhr_splitshape:
        jsr ui_select_split_shape
        ldx uhc_tmp
        lda shape_fill,x
        bne _uhr_split_filltype
        jsr ovr_spacing_invoke
_uhr_splitdraw:
        jsr ui_tools_all
        rts
_uhr_split_filltype:
        jsr ovr_filltype_invoke
        bra _uhr_splitdraw
_uhr_restore_brush:
        lda custom_brush_valid
        beq _uhr_done
        lda #BRUSH_CUSTOM
        sta brush_shape
        lda #TOOL_DFREEHAND
        sta cur_tool
        jsr ui_tools_all
        jsr ui_brush_bank
_uhr_done:
        rts

_uhr_pal:
        jsr ui_colorind_hit
        bcc _uhr_pal_swatches
        jmp ui_colorpick_enter
_uhr_pal_swatches:
        lda mouse_y
        cmp #PAL_Y
        bcc _uhr_done
        cmp #(PAL_Y + PAL_ROWS * PAL_SW_H)
        bcs _uhr_done
        sec
        sbc #PAL_Y
        ldx #0
_uhr_pdiv:
        cmp #PAL_SW_H
        bcc _uhr_pdone
        sec
        sbc #PAL_SW_H
        inx
        bra _uhr_pdiv
_uhr_pdone:
        txa
        asl
        sta uhc_tmp
        lda mouse_x+1
        cmp #>(PAL_X + PAL_SW_W)
        bcc _uhr_pcol0
        bne _uhr_pcol1
        lda mouse_x
        cmp #<(PAL_X + PAL_SW_W)
        bcc _uhr_pcol0
_uhr_pcol1:
        inc uhc_tmp
_uhr_pcol0:
        lda uhc_tmp
        cmp #PAL_COUNT
        bcs _uhr_done
        jsr tool_cancel_edit
        lda uhc_tmp
        sta cur_bg
        jsr ui_colorind
        rts

;---------------------------------------------------------------------------------------
; Strings + icon data + scratch
;---------------------------------------------------------------------------------------
ui_title_str:   .text "DeluxePaint65", 0

; --- 24x16 brush bank preview (3 bytes/row; left byte bit7 = col0) ---
brush_bank_data:
        .byte $00, $00, $0E
        .byte $00, $0E, $1F
        .byte $01, $1F, $3F
        .byte $01, $1F, $3F
        .byte $03, $9F, $3F
        .byte $21, $1F, $3F
        .byte $01, $0E, $1F
        .byte $00, $00, $0E
        .byte $FC, $00, $00
        .byte $FC, $7C, $E6
        .byte $FC, $7C, $E6
        .byte $FC, $7C, $E0
        .byte $FC, $7C, $20
        .byte $FD, $00, $04
        .byte $04, $00, $10
        .byte $00, $80, $01

; Brush order: pixel, plus, circle, large circle, large/medium/small/2x2 squares, 3 dots, 4 dots.
brush_pick_shape:
        .byte BRUSH_ROUND,  BRUSH_SPARSE, BRUSH_ROUND,  BRUSH_ROUND,  BRUSH_SQUARE
        .byte BRUSH_SQUARE, BRUSH_SQUARE, BRUSH_SQUARE, BRUSH_SPARSE, BRUSH_SPARSE
brush_pick_size:
        .byte 0, 2, 2, 3, 3
        .byte 2, 1, 4, 0, 1

brush_sel_xoff:
        .byte 0, 5, 10, 17, 0, 7, 14, 19, 4, 17
brush_sel_yoff:
        .byte 0, 0, 0, 0, 8, 8, 8, 8, 12, 12
brush_sel_w:
        .byte 5, 5, 7, 7, 7, 7, 5, 5, 7, 7
brush_sel_h:
        .byte 8, 8, 8, 8, 7, 6, 5, 4, 4, 4
brush_bit_mask:
        .byte $80, $40, $20, $10, $08, $04, $02, $01

; --- 10x8 pictograph icons (2 bytes/row; left byte bit7 = col0), per tool 0..13 ---
icon_data:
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

icon_cfreehand_filled_data:
        .byte $00, $00, $78, $00, $FE, $00, $FF, $80
        .byte $7F, $80, $3F, $00, $1E, $00, $00, $00

icon_brushsel_poly_data:
        .byte $00, $00, $CC, $C0, $1E, $00, $7F, $80
        .byte $7F, $80, $7F, $80, $1E, $00, $CC, $C0

icon_rect_outline_data:
        .byte $00, $00, $7F, $80, $40, $80, $40, $80
        .byte $40, $80, $40, $80, $7F, $80, $00, $00

icon_rect_filled_data:
        .byte $00, $00, $7F, $80, $7F, $80, $7F, $80
        .byte $7F, $80, $7F, $80, $7F, $80, $00, $00

icon_circle_outline_data:
        .byte $00, $00, $3F, $00, $21, $00, $40, $80
        .byte $40, $80, $21, $00, $3F, $00, $00, $00

icon_circle_filled_data:
        .byte $00, $00, $3F, $00, $3F, $00, $7F, $80
        .byte $7F, $80, $3F, $00, $3F, $00, $00, $00

icon_ellipse_outline_data:
        .byte $00, $00, $3F, $00, $40, $80, $80, $40
        .byte $80, $40, $40, $80, $3F, $00, $00, $00

icon_ellipse_filled_data:
        .byte $00, $00, $3F, $00, $7F, $80, $FF, $C0
        .byte $FF, $C0, $7F, $80, $3F, $00, $00, $00

icon_polygon_outline_data:
        .byte $00, $00, $0C, $00, $12, $00, $40, $80
        .byte $80, $40, $40, $80, $12, $00, $0C, $00

icon_polygon_filled_data:
        .byte $00, $00, $0C, $00, $1E, $00, $7F, $80
        .byte $FF, $C0, $7F, $80, $1E, $00, $0C, $00

; --- 10x8 action icons (2 bytes/row; 0=UNDO, 1=CLR) ---
action_icon_data:
        ; UNDO, stacked UN / DO
        .byte $94, $80, $96, $80, $95, $80, $F4, $80
        .byte $E3, $00, $94, $80, $94, $80, $E3, $00
        ; CLR
        .byte $00, $00, $F3, $00, $92, $80, $93, $00
        .byte $92, $80, $FE, $80, $00, $00, $00, $00

ui_txt_x:     .word 0
ui_txt_y:     .byte 0
ui_txt_i:     .byte 0
ui_txt_col:   .byte 0
ui_font_char: .byte 0
ui_font_row:  .byte 0
ui_font_col:  .byte 0
ui_font_bits: .byte 0
ut_id:     .byte 0
ut_cx:     .word 0
ut_cy:     .byte 0
ut_tmp:    .byte 0
ut_rx:     .word 0
ut_by:     .byte 0
ub_tl:     .byte 0
ub_br:     .byte 0
bf_x:      .word 0
bf_y:      .byte 0
bf_w:      .word 0
bf_h:      .byte 0
bf_col:    .byte 0
up_i:      .byte 0
up_row:    .byte 0
uhc_tmp:   .byte 0
ui_cf_sum: .byte 0
ico_idx:   .byte 0
ico_row:   .byte 0
ico_col:   .byte 0
ico_hi8:   .byte 0
ico_lo8:   .byte 0
br_idx:    .byte 0
br_row:    .byte 0
br_byte:   .byte 0
br_bit:    .byte 0
br_bits:   .byte 0
bm_x:      .word 0
bm_y:      .byte 0
bm_w:      .byte 0
bm_h:      .byte 0
bm_xoff:   .byte 0
bm_yoff:   .byte 0
bm_row:    .byte 0
bm_col:    .byte 0
bm_src_x:  .byte 0
bm_src_y:  .byte 0
bm_idx:    .byte 0
bm_bits:   .byte 0
ubc_x:     .byte 0
ubc_y:     .byte 0
ubc_id:    .byte 0
ucp_saved_mag_suppress: .byte 0
