;=======================================================================================
; Palette requester overlay (MODAL window, $A000) - Color > Palette.
;
; DPaint IV's Palette Mixer edits RGB components on a 0..15 scale. This first MEGA65
; requester keeps that direct RGB edit model and pages through the 256 hardware palette
; entries in four 64-colour banks. UI-reserved colours ($F0-$F7) and $FF are displayed
; by the hardware palette but are not selectable/editable as paint colours.
;=======================================================================================

        .cpu "45gs02"
        .include "../../target/main.lbl"

        * = OVR_WINDOW_ADDR

        jmp palette_req_open

PALREQ_X        = 28
PALREQ_Y        = 18
PALREQ_W        = 264
PALREQ_H        = 156

PALREQ_GRID_X   = PALREQ_X + 12
PALREQ_GRID_Y   = PALREQ_Y + 25
PALREQ_CELL_W   = 8
PALREQ_CELL_H   = 8
PALREQ_GRID_COLS = 16
PALREQ_GRID_ROWS = 4

PALREQ_PREV_X   = PALREQ_X + 152
PALREQ_NEXT_X   = PALREQ_X + 182
PALREQ_PAGE_Y   = PALREQ_Y + 28
PALREQ_BTN_W    = 24
PALREQ_BTN_H    = 12

PALREQ_PREV_X2  = PALREQ_PREV_X + PALREQ_BTN_W
PALREQ_NEXT_X2  = PALREQ_NEXT_X + PALREQ_BTN_W

PALREQ_PREVIEW_X = PALREQ_X + 210
PALREQ_PREVIEW_Y = PALREQ_Y + 28
PALREQ_PREVIEW_W = 34
PALREQ_PREVIEW_H = 24
PALREQ_INDEX_X   = PALREQ_PREVIEW_X - 8
PALREQ_INDEX_VAL_X = PALREQ_INDEX_X + 32

PALREQ_SLIDER_X = PALREQ_X + 58
PALREQ_SLIDER_W = 96
PALREQ_SLIDER_CELL = 6
PALREQ_R_Y      = PALREQ_Y + 76
PALREQ_G_Y      = PALREQ_Y + 96
PALREQ_B_Y      = PALREQ_Y + 116
PALREQ_SLIDER_H = 8
PALREQ_LABEL_X  = PALREQ_X + 18
PALREQ_VALUE_X  = PALREQ_SLIDER_X + PALREQ_SLIDER_W + 10

PALREQ_OK_X     = PALREQ_X + PALREQ_W - 52
PALREQ_OK_Y     = PALREQ_Y + PALREQ_H - 20
PALREQ_OK_W     = 38
PALREQ_OK_H     = 12
PALREQ_DEF_W    = 44
PALREQ_DEF_X    = PALREQ_OK_X - PALREQ_DEF_W - 8
PALREQ_DEF_Y    = PALREQ_OK_Y

PAL_TEXT .macro str, x, y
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

PAL_RECT .macro x, y, w, h, col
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
        lda #\col
        sta modal_col
        jsr modal_rect
.endmacro

PAL_BOX .macro x, y, w, h, face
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
        lda #BTN_DARK
        sta modal_dark_col
        jsr modal_bevel_box
.endmacro

PAL_HIT .macro x, y, w, h
        lda #<(\x)
        sta pr_hit_x
        lda #>(\x)
        sta pr_hit_x+1
        lda #\y
        sta pr_hit_y
        lda #<(\w)
        sta pr_hit_w
        lda #>(\w)
        sta pr_hit_w+1
        lda #\h
        sta pr_hit_h
        jsr pr_hit_box
.endmacro

;---------------------------------------------------------------------------------------
; Entry
;---------------------------------------------------------------------------------------
palette_req_open:
        lda #0
        sta clip_enable

        lda cur_fg
        sta pr_sel
        lda #0
        sta pr_drag_active
        lsr
        lsr
        lsr
        lsr
        lsr
        lsr
        and #3
        sta palette_page
        jsr pr_load_rgb

        jsr pr_set_panel
        jsr modal_save_under
        jsr pr_draw_dialog

pr_loop:
        jsr mouse_poll
        jsr pointer_position
        jsr wait_raster

        lda KEY_ASCII
        beq pr_mouse
        cmp #$1B
        beq pr_close_key
        cmp #$0D
        beq pr_close_key
        bra pr_mouse

pr_close_key:
        lda #0
        sta KEY_ASCII
        bra pr_close

pr_mouse:
        lda pr_drag_active
        beq pr_mouse_click
        lda mouse_buttons
        and #MOUSE_BUTTON_LEFT
        beq pr_drag_done
        jsr pr_hit_slider
        bcc pr_loop
        bra pr_set_component
pr_drag_done:
        lda #0
        sta pr_drag_active

pr_mouse_click:
        lda mouse_left_click
        beq pr_loop

        #PAL_HIT PALREQ_OK_X, PALREQ_OK_Y, PALREQ_OK_W, PALREQ_OK_H
        bcs pr_close
        #PAL_HIT PALREQ_DEF_X, PALREQ_DEF_Y, PALREQ_DEF_W, PALREQ_OK_H
        bcs pr_do_default
        #PAL_HIT PALREQ_PREV_X, PALREQ_PAGE_Y, PALREQ_BTN_W, PALREQ_BTN_H
        bcs pr_page_prev
        #PAL_HIT PALREQ_NEXT_X, PALREQ_PAGE_Y, PALREQ_BTN_W, PALREQ_BTN_H
        bcs pr_page_next

        jsr pr_hit_grid
        bcs pr_select_colour
        jsr pr_hit_slider
        bcc pr_loop
        lda #1
        sta pr_drag_active
        bra pr_set_component
        bra pr_loop

pr_do_default:
        jsr restore_default_palette     ; resident: ramped default + UI colours
        jsr pr_load_rgb                 ; reload the selected colour into the sliders
        jsr ui_colorind
        jsr ui_palette
        jsr pr_draw_all_dynamic
        jmp pr_loop

pr_page_prev:
        lda palette_page
        beq pr_page_prev_wrap
        dec palette_page
        bra pr_page_changed
pr_page_prev_wrap:
        lda #3
        sta palette_page
        bra pr_page_changed

pr_page_next:
        inc palette_page
        lda palette_page
        cmp #4
        bcc pr_page_changed
        lda #0
        sta palette_page

pr_page_changed:
        lda palette_page
        asl
        asl
        asl
        asl
        asl
        asl
        sta pr_sel
        sta cur_fg
        jsr pr_load_rgb
        jsr ui_colorind
        jsr ui_palette
        jsr pr_draw_all_dynamic
        bra pr_loop

pr_select_colour:
        sta pr_sel
        sta cur_fg
        jsr range_select_for_fg
        jsr pr_load_rgb
        jsr ui_colorind
        jsr ui_palette
        jsr pr_draw_all_dynamic
        bra pr_loop

pr_set_component:
        lda pr_slider_val
        ldx pr_slider_chan
        beq pr_set_r
        cpx #1
        beq pr_set_g
        sta pr_b
        bra pr_apply
pr_set_r:
        sta pr_r
        bra pr_apply
pr_set_g:
        sta pr_g
pr_apply:
        jsr pr_apply_rgb
        jsr pr_draw_all_dynamic
        bra pr_loop

pr_close:
        jsr pr_set_panel
        jsr modal_restore_under
        jmp modal_wait_left_release

;---------------------------------------------------------------------------------------
; Drawing
;---------------------------------------------------------------------------------------
pr_set_panel:
        lda #<PALREQ_X
        sta modal_x
        lda #>PALREQ_X
        sta modal_x+1
        lda #PALREQ_Y
        sta modal_y
        lda #<PALREQ_W
        sta modal_w
        lda #>PALREQ_W
        sta modal_w+1
        lda #PALREQ_H
        sta modal_h
        rts

pr_draw_dialog:
        jsr pr_set_panel
        lda #BTN_FACE
        sta modal_face_col
        lda #BTN_LIGHT
        sta modal_light_col
        lda #BTN_DARK
        sta modal_dark_col
        jsr modal_bevel_box

        #PAL_TEXT pr_title, PALREQ_X + 8, PALREQ_Y + 5
        #PAL_TEXT pr_page, PALREQ_X + 150, PALREQ_Y + 15
        #PAL_TEXT pr_rgb, PALREQ_LABEL_X, PALREQ_Y + 58
        #PAL_TEXT pr_red, PALREQ_LABEL_X, PALREQ_R_Y
        #PAL_TEXT pr_green, PALREQ_LABEL_X, PALREQ_G_Y
        #PAL_TEXT pr_blue, PALREQ_LABEL_X, PALREQ_B_Y

        #PAL_BOX PALREQ_PREV_X, PALREQ_PAGE_Y, PALREQ_BTN_W, PALREQ_BTN_H, BTN_FACE
        #PAL_TEXT pr_prev, PALREQ_PREV_X + 5, PALREQ_PAGE_Y + 2
        #PAL_BOX PALREQ_NEXT_X, PALREQ_PAGE_Y, PALREQ_BTN_W, PALREQ_BTN_H, BTN_FACE
        #PAL_TEXT pr_next, PALREQ_NEXT_X + 5, PALREQ_PAGE_Y + 2
        #PAL_BOX PALREQ_OK_X, PALREQ_OK_Y, PALREQ_OK_W, PALREQ_OK_H, BTN_FACE
        #PAL_TEXT pr_ok, PALREQ_OK_X + 10, PALREQ_OK_Y + 2
        #PAL_BOX PALREQ_DEF_X, PALREQ_DEF_Y, PALREQ_DEF_W, PALREQ_OK_H, BTN_FACE
        #PAL_TEXT pr_def, PALREQ_DEF_X + 2, PALREQ_DEF_Y + 2

        ; static slider wells
        #PAL_BOX PALREQ_SLIDER_X - 1, PALREQ_R_Y - 1, PALREQ_SLIDER_W + 2, PALREQ_SLIDER_H + 2, BTN_FACE
        #PAL_BOX PALREQ_SLIDER_X - 1, PALREQ_G_Y - 1, PALREQ_SLIDER_W + 2, PALREQ_SLIDER_H + 2, BTN_FACE
        #PAL_BOX PALREQ_SLIDER_X - 1, PALREQ_B_Y - 1, PALREQ_SLIDER_W + 2, PALREQ_SLIDER_H + 2, BTN_FACE

        ; preview frame
        #PAL_BOX PALREQ_PREVIEW_X - 2, PALREQ_PREVIEW_Y - 2, PALREQ_PREVIEW_W + 4, PALREQ_PREVIEW_H + 4, BTN_FACE
        ; fall through

pr_draw_all_dynamic:
        jsr pr_draw_grid
        jsr pr_draw_selected
        jsr pr_draw_preview
        jmp pr_draw_sliders

pr_draw_grid:
        lda palette_page
        asl
        asl
        asl
        asl
        asl
        asl
        sta pr_base
        ldx #0
prdg_loop:
        stx pr_i
        jsr pr_cell_xy
        lda pr_base
        clc
        adc pr_i
        sta modal_col
        lda pr_cell_x
        sta modal_x
        lda pr_cell_x+1
        sta modal_x+1
        lda pr_cell_y
        sta modal_y
        lda #PALREQ_CELL_W
        sta modal_w
        lda #0
        sta modal_w+1
        lda #PALREQ_CELL_H
        sta modal_h
        jsr modal_rect
        ldx pr_i
        inx
        cpx #64
        bne prdg_loop
        rts

pr_draw_selected:
        lda palette_page
        asl
        asl
        asl
        asl
        asl
        asl
        sta pr_base
        lda pr_sel
        sec
        sbc pr_base
        cmp #64
        bcs prds_done
        sta pr_i
        jsr pr_cell_xy

        lda pr_cell_x
        sta modal_x
        lda pr_cell_x+1
        sta modal_x+1
        lda pr_cell_y
        sta modal_y
        lda #PALREQ_CELL_W
        sta modal_w
        lda #0
        sta modal_w+1
        lda #1
        sta modal_h
        lda #UI_WHITE
        sta modal_col
        jsr modal_rect

        lda pr_cell_x
        sta modal_x
        lda pr_cell_x+1
        sta modal_x+1
        lda pr_cell_y
        sta modal_y
        lda #1
        sta modal_w
        lda #0
        sta modal_w+1
        lda #PALREQ_CELL_H
        sta modal_h
        lda #UI_WHITE
        sta modal_col
        jsr modal_rect

        clc
        lda pr_cell_y
        adc #PALREQ_CELL_H-1
        sta modal_y
        lda pr_cell_x
        sta modal_x
        lda pr_cell_x+1
        sta modal_x+1
        lda #PALREQ_CELL_W
        sta modal_w
        lda #0
        sta modal_w+1
        lda #1
        sta modal_h
        lda #UI_BLACK
        sta modal_col
        jsr modal_rect

        clc
        lda pr_cell_x
        adc #PALREQ_CELL_W-1
        sta modal_x
        lda pr_cell_x+1
        adc #0
        sta modal_x+1
        lda pr_cell_y
        sta modal_y
        lda #1
        sta modal_w
        lda #0
        sta modal_w+1
        lda #PALREQ_CELL_H
        sta modal_h
        lda #UI_BLACK
        sta modal_col
        jsr modal_rect
prds_done:
        rts

pr_draw_preview:
        lda #PALREQ_PREVIEW_X
        sta modal_x
        lda #0
        sta modal_x+1
        lda #PALREQ_PREVIEW_Y
        sta modal_y
        lda #PALREQ_PREVIEW_W
        sta modal_w
        lda #0
        sta modal_w+1
        lda #PALREQ_PREVIEW_H
        sta modal_h
        lda pr_sel
        sta modal_col
        jsr modal_rect

        lda #<PALREQ_INDEX_X
        sta modal_x
        lda #>PALREQ_INDEX_X
        sta modal_x+1
        lda #PALREQ_PREVIEW_Y + PALREQ_PREVIEW_H + 6
        sta modal_y
        lda #56
        sta modal_w
        lda #0
        sta modal_w+1
        lda #8
        sta modal_h
        lda #BTN_FACE
        sta modal_col
        jsr modal_rect

        jsr pr_make_hex2
        #PAL_TEXT pr_idx, PALREQ_INDEX_X, PALREQ_PREVIEW_Y + PALREQ_PREVIEW_H + 6
        lda #<pr_hexbuf
        sta $FA
        lda #>pr_hexbuf
        sta $FB
        lda #<PALREQ_INDEX_VAL_X
        sta modal_text_x
        lda #>PALREQ_INDEX_VAL_X
        sta modal_text_x+1
        lda #PALREQ_PREVIEW_Y + PALREQ_PREVIEW_H + 6
        sta modal_text_y
        lda #0
        sta modal_text_col
        jmp modal_draw_text_zp

pr_draw_sliders:
        lda #PALREQ_R_Y
        sta pr_slider_y
        lda pr_r
        sta pr_slider_val
        jsr pr_draw_one_slider
        lda pr_r
        ldy #PALREQ_R_Y
        jsr pr_draw_value

        lda #PALREQ_G_Y
        sta pr_slider_y
        lda pr_g
        sta pr_slider_val
        jsr pr_draw_one_slider
        lda pr_g
        ldy #PALREQ_G_Y
        jsr pr_draw_value

        lda #PALREQ_B_Y
        sta pr_slider_y
        lda pr_b
        sta pr_slider_val
        jsr pr_draw_one_slider
        lda pr_b
        ldy #PALREQ_B_Y
        jmp pr_draw_value

pr_draw_one_slider:
        ldx #0
prdos_loop:
        stx pr_i
        txa
        asl
        sta pr_tmp
        asl
        clc
        adc pr_tmp              ; *6
        clc
        adc #PALREQ_SLIDER_X
        sta modal_x
        lda #0
        adc #0
        sta modal_x+1
        lda pr_slider_y
        sta modal_y
        lda #PALREQ_SLIDER_CELL
        sta modal_w
        lda #0
        sta modal_w+1
        lda #PALREQ_SLIDER_H
        sta modal_h
        ldx pr_i
        cpx pr_slider_val
        bcc prdos_fill
        beq prdos_fill
        lda #UI_LIGHT_GREY
        bra prdos_col
prdos_fill:
        lda #UI_HILITE
prdos_col:
        sta modal_col
        jsr modal_rect
        ldx pr_i
        inx
        cpx #16
        bne prdos_loop
        rts

pr_draw_value:
        sty pr_value_y
        ; format A (0..15) as decimal into pr_hexbuf
        cmp #10
        bcc _pdv_ones
        pha                     ; 10..15 -> "1" + ones
        lda #$31                ; '1'
        sta pr_hexbuf
        pla
        sec
        sbc #10
        clc
        adc #$30
        sta pr_hexbuf+1
        lda #0
        sta pr_hexbuf+2
        bra _pdv_box
_pdv_ones:
        clc
        adc #$30
        sta pr_hexbuf
        lda #0
        sta pr_hexbuf+1
_pdv_box:
        lda #<PALREQ_VALUE_X
        sta modal_x
        lda #>PALREQ_VALUE_X
        sta modal_x+1
        lda pr_value_y
        sta modal_y
        lda #16                 ; two digits fit a 16px box
        sta modal_w
        lda #0
        sta modal_w+1
        lda #8
        sta modal_h
        lda #BTN_FACE
        sta modal_col
        jsr modal_rect
        lda pr_value_y
        sta modal_text_y
        lda #<pr_hexbuf
        sta $FA
        lda #>pr_hexbuf
        sta $FB
        lda #<PALREQ_VALUE_X
        sta modal_text_x
        lda #>PALREQ_VALUE_X
        sta modal_text_x+1
        lda #0
        sta modal_text_col
        jmp modal_draw_text_zp

;---------------------------------------------------------------------------------------
; Hit tests / geometry
;---------------------------------------------------------------------------------------
pr_hit_grid:
        #PAL_HIT PALREQ_GRID_X, PALREQ_GRID_Y, PALREQ_GRID_COLS * PALREQ_CELL_W, PALREQ_GRID_ROWS * PALREQ_CELL_H
        bcc prhg_no
        lda mouse_y
        sec
        sbc #PALREQ_GRID_Y
        lsr
        lsr
        lsr
        asl
        asl
        asl
        asl                     ; row * 16
        sta pr_tmp
        lda mouse_x
        sec
        sbc #PALREQ_GRID_X
        lsr
        lsr
        lsr
        clc
        adc pr_tmp
        sta pr_tmp
        lda palette_page
        asl
        asl
        asl
        asl
        asl
        asl
        clc
        adc pr_tmp
        jsr pr_selectable
        bcc prhg_no
        lda pr_tmp2
        sec
        rts
prhg_no:
        clc
        rts

pr_hit_slider:
        #PAL_HIT PALREQ_SLIDER_X, PALREQ_R_Y, PALREQ_SLIDER_W, PALREQ_SLIDER_H
        bcs prhs_r
        #PAL_HIT PALREQ_SLIDER_X, PALREQ_G_Y, PALREQ_SLIDER_W, PALREQ_SLIDER_H
        bcs prhs_g
        #PAL_HIT PALREQ_SLIDER_X, PALREQ_B_Y, PALREQ_SLIDER_W, PALREQ_SLIDER_H
        bcs prhs_b
        clc
        rts
prhs_r:
        lda #0
        bra prhs_set_chan
prhs_g:
        lda #1
        bra prhs_set_chan
prhs_b:
        lda #2
prhs_set_chan:
        sta pr_slider_chan
        lda mouse_x
        sec
        sbc #PALREQ_SLIDER_X
        ldx #0
prhs_div:
        cmp #PALREQ_SLIDER_CELL
        bcc prhs_done
        sec
        sbc #PALREQ_SLIDER_CELL
        inx
        cpx #15
        bcc prhs_div
        ldx #15
prhs_done:
        stx pr_slider_val
        sec
        rts

pr_hit_box:
        lda mouse_x
        sec
        sbc pr_hit_x
        sta pr_hit_dx
        lda mouse_x+1
        sbc pr_hit_x+1
        bcc prhb_no
        sta pr_hit_dx+1
        lda pr_hit_dx+1
        cmp pr_hit_w+1
        bcc prhb_y
        bne prhb_no
        lda pr_hit_dx
        cmp pr_hit_w
        bcs prhb_no
prhb_y:
        lda mouse_y
        cmp pr_hit_y
        bcc prhb_no
        sec
        sbc pr_hit_y
        cmp pr_hit_h
        bcs prhb_no
        sec
        rts
prhb_no:
        clc
        rts

pr_cell_xy:
        lda pr_i
        and #15
        asl
        asl
        asl
        clc
        adc #PALREQ_GRID_X
        sta pr_cell_x
        lda #0
        adc #0
        sta pr_cell_x+1
        lda pr_i
        lsr
        lsr
        lsr
        lsr
        asl
        asl
        asl
        clc
        adc #PALREQ_GRID_Y
        sta pr_cell_y
        rts

; A = palette index. Carry set if selectable; pr_tmp2 = A.
pr_selectable:
        sta pr_tmp2
        cmp #$FF
        beq prs_no
        cmp #UI_RESERVED_FIRST
        bcc prs_yes
        cmp #UI_RESERVED_REMAP
        bcc prs_no
prs_yes:
        sec
        rts
prs_no:
        clc
        rts

;---------------------------------------------------------------------------------------
; Palette register helpers
;---------------------------------------------------------------------------------------
pr_load_rgb:
        ldx pr_sel
        lda $D100,x
        and #$0F
        sta pr_r
        lda $D200,x
        and #$0F
        sta pr_g
        lda $D300,x
        and #$0F
        sta pr_b
        rts

pr_apply_rgb:
        lda pr_sel
        jsr pr_selectable
        bcc prar_done
        lda pr_sel
        ldx pr_r
        ldy pr_g
        ldz pr_b
        jsr set_palette_color
prar_done:
        rts

pr_make_hex2:
        lda pr_sel
        lsr
        lsr
        lsr
        lsr
        tax
        lda pr_hexchars,x
        sta pr_hexbuf
        lda pr_sel
        and #$0F
        tax
        lda pr_hexchars,x
        sta pr_hexbuf+1
        lda #0
        sta pr_hexbuf+2
        rts

;---------------------------------------------------------------------------------------
; Strings/state
;---------------------------------------------------------------------------------------
pr_title:    .text "Palette", 0
pr_page:     .text "Page", 0
pr_rgb:      .text "RGB 0-15", 0
pr_red:      .text "R", 0
pr_green:    .text "G", 0
pr_blue:     .text "B", 0
pr_prev:     .text "<", 0
pr_next:     .text ">", 0
pr_ok:       .text "Ok", 0
pr_def:      .text "Reset", 0
pr_idx:      .text "Idx", 0
pr_hexchars: .text "0123456789ABCDEF"
pr_hexbuf:   .byte 0,0,0

pr_sel:      .byte 0
pr_base:     .byte 0
pr_r:        .byte 0
pr_g:        .byte 0
pr_b:        .byte 0
pr_i:        .byte 0
pr_tmp:      .byte 0
pr_tmp2:     .byte 0
pr_cell_x:   .word 0
pr_cell_y:   .byte 0
pr_slider_y: .byte 0
pr_slider_val: .byte 0
pr_slider_chan: .byte 0
pr_value_y:  .byte 0
pr_drag_active: .byte 0
pr_hit_x:    .word 0
pr_hit_y:    .byte 0
pr_hit_w:    .word 0
pr_hit_h:    .byte 0
pr_hit_dx:   .word 0

        .cerror * > OVR_WINDOW_ADDR + OVR_WINDOW_SIZE, "palette overlay exceeds OVR_WINDOW_SIZE"
        .fill OVR_WINDOW_ADDR + OVR_WINDOW_SIZE - *, 0
