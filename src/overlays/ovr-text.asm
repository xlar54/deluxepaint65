;=======================================================================================
; Text tool overlay - the full text tool, evicted from the resident (it was the
; designated reserve). Invoked TRANSIENTLY through the $A000 modal window: the
; resident th_text gate DMAs this in only for clicks, keypresses, and blink
; toggles, then it RTSes straight back. ALL tx_* state lives resident (this RAM
; resets on every DMA); only code and per-call scratch live here.
;
; Entry table (fixed offsets, called by the resident stubs in paint/tools.asm):
;   +0  oxt_handler  - per-frame work: place/move cursor, type, blink sync
;   +3  oxt_hide     - erase the blink cursor if it is on screen
;=======================================================================================

        .cpu "45gs02"
        .include "../../target/main.lbl"

        * = OVR_WINDOW_ADDR

        jmp oxt_handler
        jmp oxt_hide
        jmp oxt_boot

oxt_handler:
        ; left/right click in the canvas (re)places the text cursor
        lda mouse_left_click
        beq _tht_chkr
        lda cur_fg
        sta draw_color
        bra _tht_place
_tht_chkr:
        lda mouse_right_click
        beq _tht_type
        lda cur_bg
        sta draw_color
_tht_place:
        jsr tool_in_canvas
        bcc _tht_type
        jsr oxt_hide        ; wipe the cursor at its OLD cell before moving it
        jsr tool_clamp_cursor
        ; tx_col = snapped/clamped x / 8, tx_row = snapped/clamped y / 8
        lda cur_cx+1
        sta tx_tmp
        lda cur_cx
        lsr tx_tmp
        ror
        lsr tx_tmp
        ror
        lsr tx_tmp
        ror
        pha
        jsr tx_max_col          ; dynamic: col 36 panelled, 39 full-screen
        sta tx_tmp
        pla
        cmp tx_tmp
        bcc _tht_colok
        beq _tht_colok
        lda tx_tmp
_tht_colok:
        sta tx_col
        sta tx_start_col
        lda cur_cy
        lsr
        lsr
        lsr
        sta tx_row
        lda #1
        sta tx_active
        lda #0
        sta tx_curs_phase       ; show the cursor at the new cell right away

_tht_type:
        lda tx_active
        beq _tht_done
        lda KEY_ASCII
        beq _tht_done
        cmp #$F1                ; function keys belong to the shortcut handler
        bcs _tht_done           ; (F1-F8 modes, F9/F10 panels) - leave them queued
        sta tx_key
        lda #0
        sta KEY_ASCII           ; acknowledge (advance keyboard queue)
        jsr oxt_hide        ; key may draw/move - take the cursor off screen first
        lda #0
        sta tx_curs_phase       ; restart blink ON so the cursor reappears promptly
        lda tx_key
        cmp #$0D                ; RETURN
        beq _tht_enter
        cmp #$14                ; DEL
        beq _tht_back
        cmp #$1B                ; ESC -> finish
        beq _tht_esc
        cmp #$20
        bcc _tht_done           ; control chars: ignore
        cmp #$7B
        bcs _tht_done           ; >= '{' : ignore
        ; printable - case preserved (shift -> uppercase via $D610), drawn as pixels
        sta tx_key
        jsr undo_capture
        jsr tool_text_drawchar
        inc tx_col
        jsr tx_max_col          ; wrap at the dynamic right edge
        cmp tx_col
        bcs _tht_done           ; max >= col -> still fits on the line
        ; hit the toolbar edge -> wrap to next line at start column
        lda tx_start_col
        sta tx_col
        inc tx_row
        bra _tht_clamprow
_tht_enter:
        lda tx_start_col
        sta tx_col
        inc tx_row
_tht_clamprow:
        lda tx_row
        cmp #25
        bcc _tht_done
        lda #24
        sta tx_row
        bra _tht_done
_tht_back:
        lda tx_col
        beq _tht_done
        dec tx_col
        bra _tht_done
_tht_esc:
        lda #0
        sta tx_active
_tht_done:
        lda tx_active           ; blink the insertion cursor while text entry is live
        beq +
        jmp oxt_tick_sync
+       rts

;---------------------------------------------------------------------------------------
; tool_text_drawchar - render tx_key as PIXELS at char cell (tx_col,tx_row) in draw_color.
; Reads the 8x8 1bpp glyph from the MEGA65 char ROM mixed-case set ($FF7E800), so both
; lowercase (a-z) and uppercase (A-Z, shifted) print. Only lit pixels are plotted, so
; text overlays the existing image and becomes part of the bitmap.
;---------------------------------------------------------------------------------------
tool_text_drawchar:
        jsr tool_clip_canvas
        ; charset offset: a-z ($61-$7A) -> 1..26; everything else as-is (A-Z=65..90, etc.)
        lda tx_key
        cmp #$61
        bcc _tdc_off
        cmp #$7B
        bcs _tdc_off
        sec
        sbc #$60
_tdc_off:
        jsr tool_glyph_load             ; A = offset -> glyph_buf[0..7]
        ; base pixel x = tx_col*8 (16-bit) -> gl_tmp ; base y = tx_row*8 -> gl_basey
        lda tx_col
        sta gl_tmp
        lda #0
        sta gl_tmp+1
        asl gl_tmp
        rol gl_tmp+1
        asl gl_tmp
        rol gl_tmp+1
        asl gl_tmp
        rol gl_tmp+1
        lda tx_row
        asl
        asl
        asl
        sta gl_basey
        lda #0
        sta gl_row
_tdc_row:
        ldx gl_row
        lda glyph_buf,x
        sta gl_bits
        lda #0
        sta gl_col
_tdc_col:
        asl gl_bits                     ; bit7 (leftmost) -> carry
        bcc _tdc_skip
        lda gl_tmp                      ; plot_x = base x + col
        clc
        adc gl_col
        sta plot_x
        lda gl_tmp+1
        adc #0
        sta plot_x+1
        lda gl_basey                    ; plot_y = base y + row
        clc
        adc gl_row
        sta plot_y
        lda draw_color
        sta plot_col
        jsr plot_pixel
_tdc_skip:
        inc gl_col
        lda gl_col
        cmp #8
        bne _tdc_col
        inc gl_row
        lda gl_row
        cmp #8
        bne _tdc_row
        jmp tool_clip_off


;---------------------------------------------------------------------------------------
; tool_glyph_load - A = charset offset; DMA the 8-byte glyph from char ROM to glyph_buf.
; Char ROM mixed-case set is at $FF7E800 (= MB $FF, bank $07, addr $E800).
;---------------------------------------------------------------------------------------
tool_glyph_load:
        sta gl_tmp                      ; offset * 8
        lda #0
        sta gl_tmp+1
        asl gl_tmp
        rol gl_tmp+1
        asl gl_tmp
        rol gl_tmp+1
        asl gl_tmp
        rol gl_tmp+1
        clc
        lda gl_tmp
        adc #<$E800
        sta gl_src
        lda gl_tmp+1
        adc #>$E800
        sta gl_src+1
        lda #$00
        sta $D707
        .byte $80, $FF                  ; source megabyte = $FF
        .byte $81, $00                  ; dest megabyte = 0
        .byte $00                       ; end of options
        .byte $00                       ; command = COPY
        .word 8                         ; count
gl_src:
        .word 0                         ; source address (self-modified)
        .byte $07                       ; source bank ($FF7xxxx)
        .word glyph_buf                 ; dest address (bank 0)
        .byte $00                       ; dest bank
        .byte $00                       ; command high
        .word $0000                     ; modulo
        rts

;=======================================================================================
; Text insertion cursor - blinking 8x2 underscore at the bottom of cell
; (tx_col,tx_row), drawn in draw_color. Normal mode saves/restores the pixels
; beneath it; magnify mode reuses the rubber-band machinery (mag_preview draws the
; views only, mag_erase restores them from the source) so the cursor can never be
; baked into the picture. tool_clear_edit_state erases it before any state reset,
; which also runs before the magnify-entry page snapshot.
;=======================================================================================
; tx_max_col - A = last usable text column = canvas_right / 8
; (36 with the toolbox visible, 39 in full-screen mode)
tx_max_col:
        lda canvas_right+1
        lsr
        lda canvas_right
        ror
        lsr
        lsr
        rts

oxt_tick_sync:                  ; phase already advanced by the resident gate
        lda tx_curs_phase
        and #(TX_CURS_PERIOD-1)
        cmp #(TX_CURS_PERIOD/2)
        bcs _ots_offhalf
        lda tx_curs_vis         ; ON half-cycle: draw once
        bne _ots_done
        jmp tx_curs_draw
_ots_offhalf:
        lda tx_curs_vis         ; OFF half-cycle: erase once
        beq _ots_done
        jmp tx_curs_erase
_ots_done:
        rts

oxt_hide:                       ; erase immediately if visible (before move/type)
        lda tx_curs_vis
        beq +
        jmp tx_curs_erase
+       rts

tx_curs_draw:
        ; pixel origin from the CURRENT cell - stored so the erase hits the same spot
        lda tx_col
        sta tx_curs_x
        lda #0
        sta tx_curs_x+1
        asl tx_curs_x
        rol tx_curs_x+1
        asl tx_curs_x
        rol tx_curs_x+1
        asl tx_curs_x
        rol tx_curs_x+1
        lda tx_row
        asl
        asl
        asl
        clc
        adc #6                  ; underscore rows 6..7 of the cell
        sta tx_curs_y
        lda mag_on
        bne _tcd_mag
        jsr tx_curs_save_under
        jsr tx_curs_bar
        bra _tcd_vis
_tcd_mag:
        lda #1
        sta mag_preview         ; both views only - never into the source page
        jsr tx_curs_bar
        lda #0
        sta mag_preview
_tcd_vis:
        lda #1
        sta tx_curs_vis
        rts

tx_curs_erase:
        lda mag_on
        bne _tce_mag
        jsr tx_curs_restore_under
        bra _tce_novis
_tce_mag:
        lda #1
        sta mag_erase           ; restore both views from the committed source
        jsr tx_curs_bar
        lda #0
        sta mag_erase
_tce_novis:
        lda #0
        sta tx_curs_vis
        rts

; tx_curs_bar - plot the 8x2 underscore at (tx_curs_x, tx_curs_y) in draw_color
tx_curs_bar:
        lda #0
        sta tx_ci
_tcb_row:
        lda #0
        sta tx_cj
_tcb_col:
        clc
        lda tx_curs_x
        adc tx_cj
        sta plot_x
        lda tx_curs_x+1
        adc #0
        sta plot_x+1
        clc
        lda tx_curs_y
        adc tx_ci
        sta plot_y
        lda draw_color
        sta plot_col
        jsr plot_pixel
        inc tx_cj
        lda tx_cj
        cmp #8
        bne _tcb_col
        inc tx_ci
        lda tx_ci
        cmp #2
        bne _tcb_row
        rts

; tx_curs_save_under / tx_curs_restore_under - the 16 pixels beneath the cursor
; (normal mode only; magnify erases from the source instead)
tx_curs_save_under:
        lda #0
        sta tx_ci
        sta tx_ck
_tcsu_row:
        lda #0
        sta tx_cj
_tcsu_col:
        jsr tx_curs_pixpos
        jsr get_pixel
        ldx tx_ck
        sta tx_curs_buf,x
        inc tx_ck
        inc tx_cj
        lda tx_cj
        cmp #8
        bne _tcsu_col
        inc tx_ci
        lda tx_ci
        cmp #2
        bne _tcsu_row
        rts

tx_curs_restore_under:
        lda #0
        sta tx_ci
        sta tx_ck
_tcru_row:
        lda #0
        sta tx_cj
_tcru_col:
        jsr tx_curs_pixpos
        ldx tx_ck
        lda tx_curs_buf,x
        sta plot_col
        jsr plot_pixel
        inc tx_ck
        inc tx_cj
        lda tx_cj
        cmp #8
        bne _tcru_col
        inc tx_ci
        lda tx_ci
        cmp #2
        bne _tcru_row
        rts

; tx_curs_pixpos - plot_x/plot_y = cursor origin + (tx_cj, tx_ci)
tx_curs_pixpos:
        clc
        lda tx_curs_x
        adc tx_cj
        sta plot_x
        lda tx_curs_x+1
        adc #0
        sta plot_x+1
        clc
        lda tx_curs_y
        adc tx_ci
        sta plot_y
        rts


; per-call scratch (transient within one invocation - safe in overlay RAM)
tx_ci:            .byte 0       ; cursor blit loop counters
tx_cj:            .byte 0
tx_ck:            .byte 0
glyph_buf:        .byte 0,0,0,0,0,0,0,0   ; 8x8 glyph (1bpp) read from char ROM
gl_tmp:           .word 0
gl_basey:         .byte 0
gl_row:           .byte 0
gl_col:           .byte 0
gl_bits:          .byte 0

;---------------------------------------------------------------------------------------
; Boot entry (+6): one-shot init evicted from the resident. Called once from
; main boot (after assets_boot_load parked this overlay), and again on a soft
; RUN re-entry - the loader runs first either way.
;---------------------------------------------------------------------------------------
oxt_boot:
        jsr paint_state_init
        jmp mixlut_build

paint_state_init:
        lda #4                  ; foreground = white (grey-ramp top)
        sta cur_fg
        sta draw_color          ; current draw colour (left=fg / right=bg)
        lda #0                  ; background = black
        sta cur_bg
        lda #TOOL_DFREEHAND
        sta cur_tool
        lda #0
        sta grid_on
        sta sym_on
        sta sym_mode
        sta sym_place
        sta mag_on
        sta bar_hidden
        sta tools_hidden
        lda #1
        sta sym_order
        lda #<(SCREEN_W/2)
        sta sym_cx
        lda #>(SCREEN_W/2)
        sta sym_cx+1
        lda #(SCREEN_H/2)
        sta sym_cy
        lda #TITLEBAR_H
        sta canvas_top
        lda #<CANVAS_X1
        sta canvas_right
        lda #>CANVAS_X1
        sta canvas_right+1
        lda #0
        sta brush_index
        sta brush_shape
        sta custom_brush_valid
        lda #1                  ; built-in brushes paint in FG = Color mode (title status)
        sta brush_paint_mode
        lda #0
        sta cfreehand_fill
        sta brushsel_poly_mode
        lda #1                  ; default grid spacing index = 8x8
        sta grid_spacing_idx
        jsr grid_load_spacing
        lda #1                  ; default airbrush nozzle = normal
        sta air_nozzle_idx
        jsr air_load_nozzle
        lda #0                  ; default spacing = every pixel
        sta spacing_mode
        sta spacing_idx
        sta spacing_air_idx
        jsr spacing_load
        lda #4                  ; default N Total table index = 40
        sta spacing_total_idx
        lda #40
        sta spacing_total
        lda #1
        sta spacing_air_count
        lda #FILL_TYPE_SOLID
        sta fill_type_mode
        sta gf_mode             ; solid fill means no gradient dispatcher
        sta fill_type_wrap
        sta fill_type_random
        sta fill_type_dither
        sta fill_type_grad
        sta fill_type_apply
        sta file_req_result
        sta file_req_mode
        sta quit_req_result
        sta quit_requested
        sta file_save_status
        sta file_load_status
        sta flip_req_result
        sta flip_axis
        sta color_pick_active
        lda #8                  ; MEGA65/C64 default device
        sta file_req_drive
        lda #0                  ; default DPaint brush: single pixel
        sta brush_size
        ; clear per-tool filled/unfilled flags
        ldx #TOOL_COUNT-1
        lda #0
_psi_clr:
        sta shape_fill,x
        dex
        bpl _psi_clr
        rts

mixlut_build:
        ldx #63
_mlb_pal:
        lda $D100,x
        and #$0F
        sta ml_r,x
        lda $D200,x
        and #$0F
        sta ml_g,x
        lda $D300,x
        and #$0F
        sta ml_b,x
        dex
        bpl _mlb_pal

        lda #ATTIC_MIXLUT_BANK  ; PTR high half stays on the Attic LUT bank
        sta PTR+2
        lda #(ATTIC_MIXLUT_PHYS >> 24)
        sta PTR+3
        lda #0
        sta PTR
        sta ml_a
_mlb_a:
        lda ml_a
        sta PTR+1               ; row a -> address bits 8..13
        lda #0
        sta ml_bcol
_mlb_b:
        ldx ml_a                ; target = per-channel average of a and b
        ldy ml_bcol
        clc
        lda ml_r,x
        adc ml_r,y
        adc #1                  ; round-to-nearest: repeated truncating averages
        lsr                     ; ratcheted every blend pass darker toward black
        sta ml_tr
        clc
        lda ml_g,x
        adc ml_g,y
        adc #1
        lsr
        sta ml_tg
        clc
        lda ml_b,x
        adc ml_b,y
        adc #1
        lsr
        sta ml_tb
        lda #$7F
        sta ml_best
        lda #0
        sta ml_c
_mlb_c:
        ldx ml_c
        lda ml_r,x
        sec
        sbc ml_tr
        bcs +
        eor #$FF
        adc #1
+       sta ml_d
        lda ml_g,x
        sec
        sbc ml_tg
        bcs +
        eor #$FF
        adc #1
+       clc
        adc ml_d
        sta ml_d
        lda ml_b,x
        sec
        sbc ml_tb
        bcs +
        eor #$FF
        adc #1
+       clc
        adc ml_d
        cmp ml_best
        bcs _mlb_next
        sta ml_best
        lda ml_c
        sta ml_pick
_mlb_next:
        inc ml_c
        lda ml_c
        cmp #64
        bne _mlb_c
        ldz ml_bcol             ; entry [a*256 + b] in the Attic table
        lda ml_pick
        sta [PTR],z
        inc ml_bcol
        lda ml_bcol
        cmp #64
        bne _mlb_b
        inc ml_a
        lda ml_a
        cmp #64
        bne _mlb_a
        rts

ml_r:           .fill 64, 0     ; linear 4-bit palette shadow (entries 0-63)
ml_g:           .fill 64, 0
ml_b:           .fill 64, 0
ml_a:           .byte 0
ml_bcol:        .byte 0
ml_c:           .byte 0
ml_tr:          .byte 0
ml_tg:          .byte 0
ml_tb:          .byte 0
ml_d:           .byte 0
ml_best:        .byte 0
ml_pick:        .byte 0

        .cerror * > OVR_WINDOW_ADDR + OVR_WINDOW_SIZE, "text overlay exceeds OVR_WINDOW_SIZE"
        .fill OVR_WINDOW_ADDR + OVR_WINDOW_SIZE - *, 0
