;=======================================================================================
; NCM Smooth Scrolling Library
;
; Provides smooth pixel-by-pixel scrolling in all 4 directions for NCM mode.
; Uses hardware fine scroll (0-15 pixels) combined with coarse scroll (shift screen RAM)
;
; Before calling ncm_scroll_init, set:
;   ncm_scroll_row_start = first row to scroll (0-24)
;   ncm_scroll_row_end   = row after last (1-25), e.g. 25 means through row 24
;   ncm_scroll_col_start = first backing screen position
;   ncm_scroll_col_end   = position after last (NCM40: 1-40, NCM80: 1-80)
;   ncm_scroll_speed     = pixels per scroll call (default 1)
;                          Keep <=16 for horizontal-only scrolling, <=8 if using
;                          vertical scrolling too. The return value only reports
;                          whether one coarse cell boundary was crossed.
;
; The scroll region is the rectangle [col_start,col_end) x [row_start,row_end).
; Coarse shifts AND the fill helpers all honor this rectangle.
; No runtime clipping is performed: callers must keep row_start < row_end,
; col_start < col_end, rows within 0..25, and columns within the active mode's
; backing width (NCM40: 0..40, NCM80: 0..80, with end exclusive).
;
; NCM characters are 16 pixels wide x 8 pixels tall.
; Region columns are underlying backing screen positions, not just visible
; non-overlapping NCM cells. In NCM40 there are 40 backing positions per row,
; although full-width 16-pixel art is often easier to think about as 20 visible
; cells. In NCM80 there are 80 backing positions / 40 visible cells. Keep that
; distinction in mind when choosing col_start/col_end for a visual region.
;=======================================================================================

;---------------------------------------------------------------------------------------
; Scroll region configuration - SET THESE BEFORE CALLING ncm_scroll_init
;---------------------------------------------------------------------------------------
ncm_scroll_row_start:   .byte 0      ; First row to scroll (0-24)
ncm_scroll_row_end:     .byte 25     ; Row after last (exclusive), 25 = all rows
ncm_scroll_col_start:   .byte 0      ; First backing position
ncm_scroll_col_end:     .byte 40     ; Position after last (default full NCM40 row)
ncm_scroll_speed:       .byte 1      ; Pixels per scroll call

;---------------------------------------------------------------------------------------
; Scroll state variables
;---------------------------------------------------------------------------------------
scroll_x:       .byte 0         ; Fine X scroll position in visible pixels (0-15)
scroll_y:       .byte 0         ; Fine Y scroll position in visible pixels (0-7)
coarse_x:       .word 0         ; Coarse X position (for map tracking)
coarse_y:       .word 0         ; Coarse Y position (for map tracking)

; original border size
orig_sdbdrwd: .byte 0

; Base text position (default values)
base_textxpos:  .word $0050     ; Default TEXTXPOS
base_textypos:  .byte $69       ; Default TEXTYPOS
ncm_scroll_row_stride: .byte 80  ; Bytes per backing row: NCM40=80, NCM80=160

;=======================================================================================
; ncm_scroll_init - Initialize scrolling system
;
; Set ncm_scroll_row_start/end and ncm_scroll_col_start/end before calling.
; The default col_end is 40 because the primary demos are NCM40; NCM80 callers
; should set col_end to 80 when they want a full backing row.
;
; Saves the current TEXTXPOS/TEXTYPOS as the fine-scroll base and restores them
; in ncm_scroll_end, so apps may position the character layer before init.
;=======================================================================================
ncm_scroll_init:
        lda #0
        sta scroll_x
        sta scroll_y
        sta coarse_x
        sta coarse_x+1
        sta coarse_y
        sta coarse_y+1

        ; Save the current text-layer origin as the fine-scroll base. The demos
        ; use the standard $0050/$69 origin, but apps may intentionally position
        ; the layer elsewhere before enabling scroll.
        lda VIC4_TEXTXPOS
        sta base_textxpos
        lda VIC4_TEXTXPOS+1
        sta base_textxpos+1
        lda VIC4_TEXTYPOS
        sta base_textypos

        ; screen_mode stores visible NCM cells: 20 for NCM40, 40 for NCM80.
        ; Backing positions per row are screen_mode*2, and each screen entry is
        ; 2 bytes, so byte stride = screen_mode*4 (80 or 160).
        lda screen_mode
        asl
        asl
        sta ncm_scroll_row_stride

        ; Save original border width
        lda VIC_SDBDRWD
        sta orig_sdbdrwd

        ; Increase side border width for the maximum horizontal fine-scroll offset.
        ; TEXTXPOS/SDBDRWD use H640 units, so H320 modes need double padding.
        lda VIC3_CTRL
        and #%10000000
        bne _nsi_h640_border
        lda orig_sdbdrwd
        clc
        adc #32
        jmp _nsi_store_border
_nsi_h640_border:
        lda orig_sdbdrwd
        clc
        adc #16
_nsi_store_border:
        sta VIC_SDBDRWD

        rts

;=======================================================================================
; ncm_scroll_end - Restore original border size
;=======================================================================================
ncm_scroll_end:
        lda orig_sdbdrwd
        sta VIC_SDBDRWD
        lda base_textxpos
        sta VIC4_TEXTXPOS
        lda base_textxpos+1
        sta VIC4_TEXTXPOS+1
        lda base_textypos
        sta VIC4_TEXTYPOS
        rts

;=======================================================================================
; ncm_scroll_left - Scroll screen left by speed pixels
; Returns: A = 1 if coarse scroll happened, 0 if only fine scroll
;=======================================================================================
ncm_scroll_left:
        clc
        lda scroll_x
        adc ncm_scroll_speed        ; Add speed
        sta scroll_x

        cmp #16                 ; NCM chars are 16 pixels wide
        bcc _sl_fine_only

        ; Crossed a char boundary: carry overshoot into next char
        ; (carry is set here from cmp, so sbc #16 = result - 16)
        sec
        sbc #16
        sta scroll_x
        jsr ncm_scroll_coarse_left

        ; Increment coarse position
        inc coarse_x
        bne +
        inc coarse_x+1
+
        lda #1                  ; Signal coarse scroll happened
        jmp _sl_update

_sl_fine_only:
        lda #0

_sl_update:
        pha
        jsr update_scroll_hw
        pla
        rts

;=======================================================================================
; ncm_scroll_right - Scroll screen right by speed pixels
; Returns: A = 1 if coarse scroll happened, 0 if only fine scroll
;=======================================================================================
ncm_scroll_right:
        sec
        lda scroll_x
        sbc ncm_scroll_speed        ; Subtract speed
        sta scroll_x

        bpl _sr_fine_only

        ; Underflowed below 0: wrap into previous char (result + 16),
        ; preserving the fractional overshoot
        clc
        adc #16
        sta scroll_x
        jsr ncm_scroll_coarse_right

        ; Decrement coarse position
        lda coarse_x
        bne +
        dec coarse_x+1
+       dec coarse_x

        lda #1
        jmp _sr_update

_sr_fine_only:
        lda #0

_sr_update:
        pha
        jsr update_scroll_hw
        pla
        rts

;=======================================================================================
; ncm_scroll_up - Scroll screen up by speed pixels
; Returns: A = 1 if coarse scroll happened, 0 if only fine scroll
;=======================================================================================
ncm_scroll_up:
        clc
        lda scroll_y
        adc ncm_scroll_speed        ; Add speed
        sta scroll_y

        cmp #8                  ; Characters are 8 pixels tall
        bcc _su_fine_only

        ; Crossed a char boundary: carry overshoot into next char
        ; (carry is set here from cmp, so sbc #8 = result - 8)
        sec
        sbc #8
        sta scroll_y
        jsr ncm_scroll_coarse_up

        ; Increment coarse Y position
        inc coarse_y
        bne +
        inc coarse_y+1
+
        lda #1
        jmp _su_update

_su_fine_only:
        lda #0

_su_update:
        pha
        jsr update_scroll_hw
        pla
        rts

;=======================================================================================
; ncm_scroll_down - Scroll screen down by speed pixels
; Returns: A = 1 if coarse scroll happened, 0 if only fine scroll
;=======================================================================================
ncm_scroll_down:
        sec
        lda scroll_y
        sbc ncm_scroll_speed        ; Subtract speed
        sta scroll_y

        bpl _sd_fine_only

        ; Underflowed below 0: wrap into previous char (result + 8),
        ; preserving the fractional overshoot
        clc
        adc #8
        sta scroll_y
        jsr ncm_scroll_coarse_down

        ; Decrement coarse Y position
        lda coarse_y
        bne +
        dec coarse_y+1
+       dec coarse_y

        lda #1
        jmp _sd_update

_sd_fine_only:
        lda #0

_sd_update:
        pha
        jsr update_scroll_hw
        pla
        rts

;=======================================================================================
; update_scroll_hw - Update hardware scroll registers
; Uses TEXTXPOS/TEXTYPOS for fine scrolling
;=======================================================================================
update_scroll_hw:
        ; Update X scroll (TEXTXPOS)
        ; TEXTXPOS uses H640 units. In H320 mode, one visible pixel is 2 units.
        lda VIC3_CTRL
        and #%10000000
        bne _ush_x_h640
        lda scroll_x
        asl
        jmp _ush_x_ready
_ush_x_h640:
        lda scroll_x
_ush_x_ready:
        sta _ush_xoff

        ; Subtract fine X offset from base position to scroll left
        sec
        lda base_textxpos
        sbc _ush_xoff
        sta VIC4_TEXTXPOS
        lda base_textxpos+1
        sbc #0
        sta VIC4_TEXTXPOS+1

        ; Update Y scroll (TEXTYPOS)
        ; TEXTYPOS uses V400 units. In V200 mode, one visible pixel is 2 units.
        lda VIC3_CTRL
        and #%00001000
        bne _ush_y_v400
        lda scroll_y
        asl
        jmp _ush_y_ready
_ush_y_v400:
        lda scroll_y
_ush_y_ready:
        sta _ush_yoff

        ; Subtract fine Y offset from base position to scroll up
        sec
        lda base_textypos
        sbc _ush_yoff
        sta VIC4_TEXTYPOS

        rts

_ush_xoff: .byte 0
_ush_yoff: .byte 0

;=======================================================================================
; ncms_calc_region - Compute byte geometry of the scroll column region.
;   ncms_reg_coloff = col_start * 2            (byte offset of first region column)
;   ncms_reg_wbytes = (col_end - col_start)*2  (region width in bytes)
;=======================================================================================
ncms_calc_region:
        lda ncm_scroll_col_start
        asl
        sta ncms_reg_coloff
        lda ncm_scroll_col_end
        sec
        sbc ncm_scroll_col_start
        asl
        sta ncms_reg_wbytes
        rts

ncms_reg_coloff:  .byte 0
ncms_reg_wbytes:  .byte 0

;=======================================================================================
; ncm_scroll_coarse_left - Shift screen columns left within the scroll region
; Shifts positions [col_start+1 .. col_end-1] into [col_start .. col_end-2].
; The exposed column (col_end-1) is left for a fill helper to refill.
;=======================================================================================
ncm_scroll_coarse_left:
        jsr ncms_calc_region
        lda ncms_reg_wbytes
        cmp #4                  ; need >= 2 positions to have anything to shift
        bcc _csl_ret
        sec
        sbc #2
        sta _csl_cnt            ; count = (width-1) positions * 2 bytes

        lda ncm_scroll_row_start
        sta _csl_row
_csl_row_loop:
        lda _csl_row
        sta MULTINA
        lda #0
        sta MULTINA+1
        sta MULTINA+2
        sta MULTINA+3
        lda ncm_scroll_row_stride
        sta MULTINB
        lda #0
        sta MULTINB+1
        sta MULTINB+2
        sta MULTINB+3
        nop                     ; let multiplier result settle

        ; Dest = SCREEN_RAM + row*stride + coloff
        clc
        lda MULTOUT
        adc #<SCREEN_RAM
        sta _csl_dest
        lda MULTOUT+1
        adc #>SCREEN_RAM
        sta _csl_dest+1
        clc
        lda _csl_dest
        adc ncms_reg_coloff
        sta _csl_dest
        bcc +
        inc _csl_dest+1
+
        ; Source = Dest + 2 (one position to the right)
        clc
        lda _csl_dest
        adc #2
        sta _csl_src
        lda _csl_dest+1
        adc #0
        sta _csl_src+1

        lda #0
        sta $D707               ; DMA trigger register
        .byte $80, $00          ; Source MB = 0
        .byte $81, $00          ; Dest MB = 0
        .byte $00               ; End of options
        .byte $00               ; Copy command
_csl_cnt:
        .word 0                 ; Count (low byte self-modified, high stays 0)
_csl_src:
        .word $0000             ; Source address (modified)
        .byte `SCREEN_RAM       ; Source bank
_csl_dest:
        .word $0000             ; Dest address (modified)
        .byte `SCREEN_RAM       ; Dest bank
        .byte $00               ; Command MSB
        .word $0000             ; Modulo (not used)

        inc _csl_row
        lda _csl_row
        cmp ncm_scroll_row_end
        bne _csl_row_loop

        jsr ncm_scroll_coarse_left_color
_csl_ret:
        rts

_csl_row: .byte 0

;---------------------------------------------------------------------------------------
; ncm_scroll_coarse_left_color - Shift color RAM columns left (same region)
; Region geometry already computed by ncm_scroll_coarse_left.
;---------------------------------------------------------------------------------------
ncm_scroll_coarse_left_color:
        lda ncms_reg_wbytes
        sec
        sbc #2
        sta _cslc_cnt

        lda ncm_scroll_row_start
        sta _cslc_row
_cslc_row_loop:
        lda _cslc_row
        sta MULTINA
        lda #0
        sta MULTINA+1
        sta MULTINA+2
        sta MULTINA+3
        lda ncm_scroll_row_stride
        sta MULTINB
        lda #0
        sta MULTINB+1
        sta MULTINB+2
        sta MULTINB+3
        nop                     ; let multiplier result settle

        ; Dest = $FF80000 + row*stride + coloff ; Source = Dest + 2
        clc
        lda MULTOUT
        adc ncms_reg_coloff
        sta _cslc_dest
        lda MULTOUT+1
        adc #0
        sta _cslc_dest+1
        clc
        lda _cslc_dest
        adc #2
        sta _cslc_src
        lda _cslc_dest+1
        adc #0
        sta _cslc_src+1

        lda #0
        sta $D707
        .byte $80, $FF          ; Source MB = $FF
        .byte $81, $FF          ; Dest MB = $FF
        .byte $00
        .byte $00               ; Copy
_cslc_cnt:
        .word 0
_cslc_src:
        .word $0000
        .byte $08               ; Bank 8 for color RAM
_cslc_dest:
        .word $0000
        .byte $08
        .byte $00
        .word $0000

        inc _cslc_row
        lda _cslc_row
        cmp ncm_scroll_row_end
        bne _cslc_row_loop
        rts

_cslc_row: .byte 0

;=======================================================================================
; ncm_scroll_coarse_right - Shift screen columns right within the scroll region
; Shifts positions [col_start .. col_end-2] into [col_start+1 .. col_end-1].
; The exposed column (col_start) is left for a fill helper to refill.
;=======================================================================================
ncm_scroll_coarse_right:
        jsr ncms_calc_region
        lda ncms_reg_wbytes
        cmp #4
        bcc _csr_ret            ; < 2 positions: nothing to shift
        lda ncm_scroll_col_end
        sec
        sbc #2
        sta _csr_xstart         ; highest source column = col_end-2

        lda ncm_scroll_row_start
        sta _csr_row
_csr_row_loop:
        lda _csr_row
        sta MULTINA
        lda #0
        sta MULTINA+1
        sta MULTINA+2
        sta MULTINA+3
        lda ncm_scroll_row_stride
        sta MULTINB
        lda #0
        sta MULTINB+1
        sta MULTINB+2
        sta MULTINB+3
        nop                     ; let multiplier result settle

        ; PTR = SCREEN_RAM + row*stride (row base, position 0)
        clc
        lda MULTOUT
        adc #<SCREEN_RAM
        sta PTR
        lda MULTOUT+1
        adc #>SCREEN_RAM
        sta PTR+1
        lda #`SCREEN_RAM
        sta PTR+2
        lda #0
        sta PTR+3

        ldx _csr_xstart
_csr_copy_loop:
        ; Offset of position X = X * 2
        txa
        asl
        taz

        ; Read 2 bytes from position X
        lda [PTR],z
        sta _csr_temp
        inz
        lda [PTR],z
        sta _csr_temp+1

        ; Write to position X+1
        inz
        lda _csr_temp
        sta [PTR],z
        inz
        lda _csr_temp+1
        sta [PTR],z

        cpx ncm_scroll_col_start
        beq _csr_row_next       ; just copied col_start -> row done
        dex
        jmp _csr_copy_loop
_csr_row_next:
        inc _csr_row
        lda _csr_row
        cmp ncm_scroll_row_end
        bne _csr_row_loop

        jsr ncm_scroll_coarse_right_color
_csr_ret:
        rts

_csr_row:      .byte 0
_csr_xstart:   .byte 0
_csr_temp:     .word 0

;---------------------------------------------------------------------------------------
; ncm_scroll_coarse_right_color - Shift color RAM columns right (same region)
;---------------------------------------------------------------------------------------
ncm_scroll_coarse_right_color:
        lda ncm_scroll_col_end
        sec
        sbc #2
        sta _csrc_xstart

        lda ncm_scroll_row_start
        sta _csrc_row
_csrc_row_loop:
        lda _csrc_row
        sta MULTINA
        lda #0
        sta MULTINA+1
        sta MULTINA+2
        sta MULTINA+3
        lda ncm_scroll_row_stride
        sta MULTINB
        lda #0
        sta MULTINB+1
        sta MULTINB+2
        sta MULTINB+3
        nop                         ; Let multiplier result settle

        ; PTR = $FF80000 + row*stride (color RAM row base)
        lda MULTOUT
        sta PTR
        lda MULTOUT+1
        sta PTR+1
        lda #$F8                ; color RAM CPU pointer = $0FF80000 (linear)
        sta PTR+2
        lda #$0F
        sta PTR+3

        ldx _csrc_xstart
_csrc_copy_loop:
        txa
        asl
        taz

        lda [PTR],z
        sta _csrc_temp
        inz
        lda [PTR],z
        sta _csrc_temp+1

        inz
        lda _csrc_temp
        sta [PTR],z
        inz
        lda _csrc_temp+1
        sta [PTR],z

        cpx ncm_scroll_col_start
        beq _csrc_row_next
        dex
        jmp _csrc_copy_loop
_csrc_row_next:
        inc _csrc_row
        lda _csrc_row
        cmp ncm_scroll_row_end
        bne _csrc_row_loop
        rts

_csrc_row:    .byte 0
_csrc_xstart: .byte 0
_csrc_temp:   .word 0

;=======================================================================================
; ncm_scroll_coarse_up - Shift screen rows up within the scroll region
; Copies the region of row r+1 into row r for r in [row_start, row_end-1).
;=======================================================================================
ncm_scroll_coarse_up:
        jsr ncms_calc_region
        lda ncms_reg_wbytes
        beq _csu_ret            ; empty column region
        sta _csu_cnt

        lda ncm_scroll_row_start
        sta _csu_row
_csu_row_loop:
        ; Check if next row is past end
        lda _csu_row
        clc
        adc #1
        cmp ncm_scroll_row_end
        bcs _csu_done

        ; Source = SCREEN_RAM + (row+1)*stride + coloff
        sta MULTINA
        lda #0
        sta MULTINA+1
        sta MULTINA+2
        sta MULTINA+3
        lda ncm_scroll_row_stride
        sta MULTINB
        lda #0
        sta MULTINB+1
        sta MULTINB+2
        sta MULTINB+3
        nop
        clc
        lda MULTOUT
        adc #<SCREEN_RAM
        sta _csu_src
        lda MULTOUT+1
        adc #>SCREEN_RAM
        sta _csu_src+1
        clc
        lda _csu_src
        adc ncms_reg_coloff
        sta _csu_src
        bcc +
        inc _csu_src+1
+
        ; Dest = SCREEN_RAM + row*stride + coloff
        lda _csu_row
        sta MULTINA
        nop
        clc
        lda MULTOUT
        adc #<SCREEN_RAM
        sta _csu_dest
        lda MULTOUT+1
        adc #>SCREEN_RAM
        sta _csu_dest+1
        clc
        lda _csu_dest
        adc ncms_reg_coloff
        sta _csu_dest
        bcc +
        inc _csu_dest+1
+
        lda #0
        sta $D707
        .byte $80, $00
        .byte $81, $00
        .byte $00
        .byte $00               ; Copy
_csu_cnt:
        .word 0
_csu_src:
        .word $0000
        .byte `SCREEN_RAM
_csu_dest:
        .word $0000
        .byte `SCREEN_RAM
        .byte $00
        .word $0000

        inc _csu_row
        jmp _csu_row_loop
_csu_done:
        jsr ncm_scroll_coarse_up_color
_csu_ret:
        rts

_csu_row: .byte 0

;---------------------------------------------------------------------------------------
; ncm_scroll_coarse_up_color - Shift color RAM rows up (same region)
;---------------------------------------------------------------------------------------
ncm_scroll_coarse_up_color:
        lda ncms_reg_wbytes
        sta _csuc_cnt
        lda ncm_scroll_row_start
        sta _csuc_row
_csuc_row_loop:
        lda _csuc_row
        clc
        adc #1
        cmp ncm_scroll_row_end
        bcs _csuc_done

        ; Source = row + 1
        sta MULTINA
        lda #0
        sta MULTINA+1
        sta MULTINA+2
        sta MULTINA+3
        lda ncm_scroll_row_stride
        sta MULTINB
        lda #0
        sta MULTINB+1
        sta MULTINB+2
        sta MULTINB+3
        nop                         ; Let multiplier result settle
        clc
        lda MULTOUT
        adc ncms_reg_coloff
        sta _csuc_src
        lda MULTOUT+1
        adc #0
        sta _csuc_src+1

        ; Dest = row
        lda _csuc_row
        sta MULTINA
        nop                         ; Let multiplier result settle
        clc
        lda MULTOUT
        adc ncms_reg_coloff
        sta _csuc_dest
        lda MULTOUT+1
        adc #0
        sta _csuc_dest+1

        lda #0
        sta $D707
        .byte $80, $FF
        .byte $81, $FF
        .byte $00
        .byte $00
_csuc_cnt:
        .word 0
_csuc_src:
        .word $0000
        .byte $08
_csuc_dest:
        .word $0000
        .byte $08
        .byte $00
        .word $0000

        inc _csuc_row
        jmp _csuc_row_loop
_csuc_done:
        rts

_csuc_row: .byte 0

;=======================================================================================
; ncm_scroll_coarse_down - Shift screen rows down within the scroll region
; Copies the region of row r into row r+1 for r from row_end-2 down to row_start.
;=======================================================================================
ncm_scroll_coarse_down:
        jsr ncms_calc_region
        lda ncms_reg_wbytes
        beq _csd_ret            ; empty column region
        sta _csd_cnt
        ; Need at least 2 rows in the region to have anything to shift
        lda ncm_scroll_row_end
        sec
        sbc ncm_scroll_row_start
        cmp #2
        bcc _csd_ret

        ; Start from bottom row and work up
        lda ncm_scroll_row_end
        sec
        sbc #2
        sta _csd_row
_csd_row_loop:
        ; Source = SCREEN_RAM + row*stride + coloff
        lda _csd_row
        sta MULTINA
        lda #0
        sta MULTINA+1
        sta MULTINA+2
        sta MULTINA+3
        lda ncm_scroll_row_stride
        sta MULTINB
        lda #0
        sta MULTINB+1
        sta MULTINB+2
        sta MULTINB+3
        nop
        clc
        lda MULTOUT
        adc #<SCREEN_RAM
        sta _csd_src
        lda MULTOUT+1
        adc #>SCREEN_RAM
        sta _csd_src+1
        clc
        lda _csd_src
        adc ncms_reg_coloff
        sta _csd_src
        bcc +
        inc _csd_src+1
+
        ; Dest = SCREEN_RAM + (row+1)*stride + coloff
        lda _csd_row
        clc
        adc #1
        sta MULTINA
        nop
        clc
        lda MULTOUT
        adc #<SCREEN_RAM
        sta _csd_dest
        lda MULTOUT+1
        adc #>SCREEN_RAM
        sta _csd_dest+1
        clc
        lda _csd_dest
        adc ncms_reg_coloff
        sta _csd_dest
        bcc +
        inc _csd_dest+1
+
        lda #0
        sta $D707
        .byte $80, $00
        .byte $81, $00
        .byte $00
        .byte $00
_csd_cnt:
        .word 0
_csd_src:
        .word $0000
        .byte `SCREEN_RAM
_csd_dest:
        .word $0000
        .byte `SCREEN_RAM
        .byte $00
        .word $0000

        ; Stop after processing the top region row (avoids underflow at row 0)
        lda _csd_row
        cmp ncm_scroll_row_start
        beq _csd_done
        dec _csd_row
        jmp _csd_row_loop
_csd_done:
        jsr ncm_scroll_coarse_down_color
_csd_ret:
        rts

_csd_row: .byte 0

;---------------------------------------------------------------------------------------
; ncm_scroll_coarse_down_color - Shift color RAM rows down (same region)
;---------------------------------------------------------------------------------------
ncm_scroll_coarse_down_color:
        lda ncms_reg_wbytes
        sta _csdc_cnt
        lda ncm_scroll_row_end
        sec
        sbc #2
        sta _csdc_row
_csdc_row_loop:
        ; Source = row
        lda _csdc_row
        sta MULTINA
        lda #0
        sta MULTINA+1
        sta MULTINA+2
        sta MULTINA+3
        lda ncm_scroll_row_stride
        sta MULTINB
        lda #0
        sta MULTINB+1
        sta MULTINB+2
        sta MULTINB+3
        nop                         ; Let multiplier result settle
        clc
        lda MULTOUT
        adc ncms_reg_coloff
        sta _csdc_src
        lda MULTOUT+1
        adc #0
        sta _csdc_src+1

        ; Dest = row + 1
        lda _csdc_row
        clc
        adc #1
        sta MULTINA
        nop                         ; Let multiplier result settle
        clc
        lda MULTOUT
        adc ncms_reg_coloff
        sta _csdc_dest
        lda MULTOUT+1
        adc #0
        sta _csdc_dest+1

        lda #0
        sta $D707
        .byte $80, $FF
        .byte $81, $FF
        .byte $00
        .byte $00
_csdc_cnt:
        .word 0
_csdc_src:
        .word $0000
        .byte $08
_csdc_dest:
        .word $0000
        .byte $08
        .byte $00
        .word $0000

        lda _csdc_row
        cmp ncm_scroll_row_start
        beq _csdc_done
        dec _csdc_row
        jmp _csdc_row_loop
_csdc_done:
        rts

_csdc_row: .byte 0

;=======================================================================================
; Fill helpers
;
; All four refill an edge revealed by a coarse scroll. They honor the scroll region
; bounds and write BOTH screen RAM (the character code) and color RAM (the NCM
; attribute, so the revealed cells render correctly in NCM mode).
;
; Call a fill helper only when ncm_scroll_left/right/up/down returns A=1.
; A=0 means only fine scroll changed, so no new edge cell is exposed yet.
;
; Input: A = tile/character index, X = palette base (0-15)
;=======================================================================================

;---------------------------------------------------------------------------------------
; ncms_fill_prep - Build the screen code and color attribute byte shared by all fills.
;   A = tile index, X = palette base (0-15)
;   ncms_code  = CHAR_CODE_BASE + tile (16-bit screen code)
;   ncms_color = (palette << 4) | $0F  (color RAM byte 1)
;---------------------------------------------------------------------------------------
ncms_fill_prep:
        sta ncms_tile
        clc
        lda #<CHAR_CODE_BASE
        adc ncms_tile
        sta ncms_code
        lda #>CHAR_CODE_BASE
        adc #0
        sta ncms_code+1
        txa
        and #$0F
        asl
        asl
        asl
        asl
        ora #$0F                ; Let nibble $F map to palette base + $F
        sta ncms_color
        rts

ncms_tile:      .byte 0
ncms_code:      .word 0
ncms_color:     .byte 0
ncms_base:      .word 0
ncms_coloff:    .byte 0
ncms_rowidx:    .byte 0
ncms_colidx:    .byte 0
ncms_targetrow: .byte 0

;---------------------------------------------------------------------------------------
; ncms_fill_column - Fill one column over rows [row_start,row_end).
;   ncms_coloff = column byte offset within a row (col * 2)
; Writes both screen RAM and color RAM.
;---------------------------------------------------------------------------------------
ncms_fill_column:
        ; ncms_base = row_start*stride + coloff
        lda ncm_scroll_row_start
        sta MULTINA
        lda #0
        sta MULTINA+1
        sta MULTINA+2
        sta MULTINA+3
        lda ncm_scroll_row_stride
        sta MULTINB
        lda #0
        sta MULTINB+1
        sta MULTINB+2
        sta MULTINB+3
        nop
        clc
        lda MULTOUT
        adc ncms_coloff
        sta ncms_base
        lda MULTOUT+1
        adc #0
        sta ncms_base+1

        ; --- screen RAM pass ---
        clc
        lda ncms_base
        adc #<SCREEN_RAM
        sta PTR
        lda ncms_base+1
        adc #>SCREEN_RAM
        sta PTR+1
        lda #`SCREEN_RAM
        sta PTR+2
        lda #0
        sta PTR+3
        lda ncm_scroll_row_start
        sta ncms_rowidx
_fcol_s_loop:
        lda ncms_rowidx
        cmp ncm_scroll_row_end
        bcs _fcol_s_done
        ldz #0
        lda ncms_code
        sta [PTR],z
        inz
        lda ncms_code+1
        sta [PTR],z
        clc
        lda PTR
        adc ncm_scroll_row_stride
        sta PTR
        bcc +
        inc PTR+1
+
        inc ncms_rowidx
        jmp _fcol_s_loop
_fcol_s_done:

        ; --- color RAM pass ---
        lda ncms_base
        sta PTR
        lda ncms_base+1
        sta PTR+1
        lda #$F8                ; color RAM CPU pointer = $0FF80000 (linear)
        sta PTR+2
        lda #$0F
        sta PTR+3
        lda ncm_scroll_row_start
        sta ncms_rowidx
_fcol_c_loop:
        lda ncms_rowidx
        cmp ncm_scroll_row_end
        bcs _fcol_c_done
        ldz #0
        lda #$08                ; color RAM byte 0: NCM bit
        sta [PTR],z
        inz
        lda ncms_color
        sta [PTR],z
        clc
        lda PTR
        adc ncm_scroll_row_stride
        sta PTR
        bcc +
        inc PTR+1
+
        inc ncms_rowidx
        jmp _fcol_c_loop
_fcol_c_done:
        rts

;---------------------------------------------------------------------------------------
; ncms_fill_row - Fill one row (ncms_targetrow) over columns [col_start,col_end).
; Writes both screen RAM and color RAM.
;---------------------------------------------------------------------------------------
ncms_fill_row:
        ; ncms_base = targetrow*stride + col_start*2
        lda ncms_targetrow
        sta MULTINA
        lda #0
        sta MULTINA+1
        sta MULTINA+2
        sta MULTINA+3
        lda ncm_scroll_row_stride
        sta MULTINB
        lda #0
        sta MULTINB+1
        sta MULTINB+2
        sta MULTINB+3
        nop
        lda ncm_scroll_col_start
        asl
        sta ncms_coloff
        clc
        lda MULTOUT
        adc ncms_coloff
        sta ncms_base
        lda MULTOUT+1
        adc #0
        sta ncms_base+1

        ; --- screen RAM pass ---
        clc
        lda ncms_base
        adc #<SCREEN_RAM
        sta PTR
        lda ncms_base+1
        adc #>SCREEN_RAM
        sta PTR+1
        lda #`SCREEN_RAM
        sta PTR+2
        lda #0
        sta PTR+3
        lda ncm_scroll_col_start
        sta ncms_colidx
_frow_s_loop:
        lda ncms_colidx
        cmp ncm_scroll_col_end
        bcs _frow_s_done
        ldz #0
        lda ncms_code
        sta [PTR],z
        inz
        lda ncms_code+1
        sta [PTR],z
        clc
        lda PTR
        adc #2
        sta PTR
        bcc +
        inc PTR+1
+
        inc ncms_colidx
        jmp _frow_s_loop
_frow_s_done:

        ; --- color RAM pass ---
        lda ncms_base
        sta PTR
        lda ncms_base+1
        sta PTR+1
        lda #$F8                ; color RAM CPU pointer = $0FF80000 (linear)
        sta PTR+2
        lda #$0F
        sta PTR+3
        lda ncm_scroll_col_start
        sta ncms_colidx
_frow_c_loop:
        lda ncms_colidx
        cmp ncm_scroll_col_end
        bcs _frow_c_done
        ldz #0
        lda #$08                ; color RAM byte 0: NCM bit
        sta [PTR],z
        inz
        lda ncms_color
        sta [PTR],z
        clc
        lda PTR
        adc #2
        sta PTR
        bcc +
        inc PTR+1
+
        inc ncms_colidx
        jmp _frow_c_loop
_frow_c_done:
        rts

;=======================================================================================
; ncm_scroll_fill_column_right - Fill the right edge column (col_end-1) of the region
; Input: A = tile/character index, X = palette base (0-15)
;=======================================================================================
ncm_scroll_fill_column_right:
        jsr ncms_fill_prep
        lda ncm_scroll_col_end
        sec
        sbc #1
        asl                     ; (col_end-1) * 2
        sta ncms_coloff
        jmp ncms_fill_column

;=======================================================================================
; ncm_scroll_fill_column_left - Fill the left edge column (col_start) of the region
; Input: A = tile/character index, X = palette base (0-15)
;=======================================================================================
ncm_scroll_fill_column_left:
        jsr ncms_fill_prep
        lda ncm_scroll_col_start
        asl                     ; col_start * 2
        sta ncms_coloff
        jmp ncms_fill_column

;=======================================================================================
; ncm_scroll_fill_row_bottom - Fill the bottom edge row (row_end-1) of the region
; Input: A = tile/character index, X = palette base (0-15)
;=======================================================================================
ncm_scroll_fill_row_bottom:
        jsr ncms_fill_prep
        lda ncm_scroll_row_end
        sec
        sbc #1
        sta ncms_targetrow
        jmp ncms_fill_row

;=======================================================================================
; ncm_scroll_fill_row_top - Fill the top edge row (row_start) of the region
; Input: A = tile/character index, X = palette base (0-15)
;=======================================================================================
ncm_scroll_fill_row_top:
        jsr ncms_fill_prep
        lda ncm_scroll_row_start
        sta ncms_targetrow
        jmp ncms_fill_row
