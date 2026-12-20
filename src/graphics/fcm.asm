screen_mode:
        ; Bitmap modes store visible columns (40 or 80).
        .byte $00

ssm_mode: .byte 0

;=======================================================================================
; set_screen_mode - Initialize screen mode
; Input: A = mode (0, 3-4; other values restore default screen)
; Destroys: A, X, Y, Z, PTR
;=======================================================================================
set_screen_mode:
        ; Validate mode
        cmp #5
        bcc _ssm_valid
        lda #0                  ; Invalid mode -> BASIC
_ssm_valid:
        sta ssm_mode
        
        ; Mode 0 = exit to BASIC
        cmp #0
        bne _ssm_fcm_init
        jmp restore_default_screen

_ssm_fcm_init:
        ; Enable MEGA65 VIC-IV registers
        lda #$47
        sta VIC4_KEY
        lda #$53
        sta VIC4_KEY

        ; Make custom RAM palette entries visible for colors 0-15.
        lda #VIC3_PAL_RAM_BIT
        tsb VIC3_MMAP_CTRL

        ; Disable hot registers
        lda #$80
        trb $D05D

        ; Enable SEAM mode
        lda #%00000101
        sta VIC4_CTRL

        ; turn off screen while clearing RAM
        jsr _ssm_screen_off

        ; Branch based on mode
        lda ssm_mode
        cmp #MODE_BITMAP40
        beq _ssm_bitmap40
        cmp #MODE_BITMAP80
        beq _ssm_bitmap80
        jmp restore_default_screen     ; Fallback

;---------------------------------------------------------------------------------------
; Bitmap 40-column mode (320×200)
;---------------------------------------------------------------------------------------
_ssm_bitmap40:
        lda #40
        sta screen_mode

        lda VIC3_CTRL
        and #%01111111          ; Clear H640
        ora #%00100000          ; Set ATTR
        sta VIC3_CTRL

        lda #80
        sta VIC4_LINESTPLSB
        lda #0
        sta VIC4_LINESTPMSB

        lda #40
        sta VIC4_CHRCOUNT               ; CHRCOUNT

        lda #25
        sta VIC4_DISPROWS               ; CHRCOUNT_V - number of rows 

        lda #$50
        sta VIC4_TEXTXPOS
        lda #0
        sta VIC4_TEXTXPOS+1
        lda #$69
        sta VIC4_TEXTYPOS

        jmp _ssm_finish_bitmap

;---------------------------------------------------------------------------------------
; Bitmap 80-column mode (640×200)
;---------------------------------------------------------------------------------------
_ssm_bitmap80:

        lda #80
        sta screen_mode

        lda VIC3_CTRL
        and #%01011111          ; Clear H640 and ATTR first
        ora #%10100000          ; Then set H640 + ATTR
        sta VIC3_CTRL

        lda #160
        sta VIC4_LINESTPLSB
        lda #0
        sta VIC4_LINESTPMSB

        lda #80
        sta VIC4_CHRCOUNT               ; CHRCOUNT

        lda #25
        sta VIC4_DISPROWS               ; CHRCOUNT_V - number of rows 

        lda #$50
        sta VIC4_TEXTXPOS
        lda #0
        sta VIC4_TEXTXPOS+1
        lda #$69
        sta VIC4_TEXTYPOS

        jmp _ssm_finish_bitmap

;---------------------------------------------------------------------------------------
; Common setup for bitmap modes
;---------------------------------------------------------------------------------------
_ssm_finish_bitmap:
        jsr _ssm_setup_pointers

        ; Then set the correct $00/$01 pattern
        jsr clear_color_ram

        jsr init_bitmap
        
        lda #$00
        jsr clear_bitmap
        
        jmp _ssm_screen_on

;---------------------------------------------------------------------------------------
; Setup screen/color/char pointers (common to all FCM modes)
;---------------------------------------------------------------------------------------
_ssm_setup_pointers:
        ; Screen RAM pointer
        lda #<SCREEN_RAM
        sta VIC4_SCRNPTRLSB
        lda #>SCREEN_RAM
        sta VIC4_SCRNPTRMSB
        lda #`SCREEN_RAM
        sta VIC4_SCRBPTRBNK
        lda #0                  ; never STZ: it stores the Z register (real HW
        sta $D063               ; then leaves the screen megabyte nonzero)

        ; Color RAM pointer
        lda #$00
        sta VIC4_COLPTRLSB
        sta VIC4_COLPTRMSB

        ; CHARPTR = $2D800 (unused by the FCM canvas, whose glyphs are its own
        ; char codes; Quit puts the boot CHARPTR back - see app_exit)
        lda #$00
        sta $D068
        lda #$d8
        sta $D069
        lda #$02
        sta $D06A
        
        rts

;---------------------------------------------------------------------------------------
; Enable screen display
;---------------------------------------------------------------------------------------
_ssm_screen_on:
        lda $D011
        and #%01111111          ; never copy bit 7 back: reads = beam line bit 8,
        ora #%00010000          ; writes = raster-compare bit 8. Set DEN bit
        sta $D011
        rts

;---------------------------------------------------------------------------------------
; Disable screen display
;---------------------------------------------------------------------------------------
_ssm_screen_off:
        lda $D011
        and #%01101111          ; Clear DEN bit (and raster-compare bit 8, see above)
        sta $D011
        rts

;---------------------------------------------------------------------------------------
; restore_default_screen - switching modes or returning to BASIC
;---------------------------------------------------------------------------------------
restore_default_screen:
        ; Enable VIC-IV
        lda #$47
        sta VIC4_KEY
        lda #$53
        sta VIC4_KEY

        ; Re-enable hot registers FIRST
        lda #$80
        tsb $D05D

        ; NOW disable FCM/SEAM (with hot registers on, write sticks)
        lda #$00
        sta VIC4_CTRL

        ; Restore VIC3_CTRL - clear ATTR, set H640
        lda VIC3_CTRL
        ora #%10000000
        and #%11011111
        sta VIC3_CTRL

        ; Restore LINESTEP
        lda #80
        sta VIC4_LINESTPLSB
        lda #0
        sta VIC4_LINESTPMSB

        ; Restore CHRCOUNT
        lda #80
        sta VIC4_CHRCOUNT

        ; Restore screen pointer to $0800
        lda #$00
        sta VIC4_SCRNPTRLSB
        lda #$08
        sta VIC4_SCRNPTRMSB
        lda #$00
        sta VIC4_SCRBPTRBNK
        sta $D063               ; (not STZ: that stores the Z register)

        ; CHARPTR to the C65 ROM charset ($2D000) for mode switches; Quit
        ; (app_exit) overrides it with the boot CHARPTR after CINT
        lda #$00
        sta $D068
        lda #$D0
        sta $D069
        lda #$02
        sta $D06A

        ; Restore DISPROWS
        lda #25
        sta VIC4_DISPROWS

        ; Restore text position
        lda #$50
        sta VIC4_TEXTXPOS
        lda #0
        sta VIC4_TEXTXPOS+1
        lda #$68
        sta VIC4_TEXTYPOS

        ; DMA: Reset color RAM
        lda #$00
        sta $D707
        .byte $80, $00
        .byte $81, $FF
        .byte $00
        .byte $03
        .word 5632
        .byte $05, $00
        .byte $00
        .word $0000
        .byte $08
        .byte $00
        .word $0000

        ; Restore palette
        jsr restore_default_palette

        ; CINT + clear screen
        jsr $FF81
        jsr $FF84

        ; Restore default colors
        lda #$06
        sta BORDERCOL
        sta BACKCOL

        rts

;===========================================================================================
; sets the palette of colors
; $00 is always transparent
; $FF is special and is foreground color
;
;       $D100-$D1FF : red
;       $D200-$D2FF : green
;       $D300-$D3FF : blue
;
; load a color from $00-$FF into A
; then STA to the RGB color registers, 
; EXCEPT +$00 (always transparent) or +$FF (always color RAM foreground)
;===========================================================================================
init_palette:
        ; establish the color BLACK
        ; $AA is picked abritrarily to stand out in the character definition below
        lda #$00
        sta $D100+$AA           ; $AA in char data for RED is set to $00
        sta $D200+$AA           ; $AA in char data for RED is set to $00
        sta $D300+$AA           ; $AA in char data for RED is set to $00

        rts

;---------------------------------------------------------------------------------------
; restore_default_palette - Restore default C64/MEGA65 colours plus a 48-colour ramp.
;---------------------------------------------------------------------------------------
restore_default_palette:
        ldx #0
_ssm_rp_loop:
        lda _ssm_rp_defaults,x
        jsr palette_nibble_to_byte
        sta $D100,x             ; Red
        lda _ssm_rp_defaults+16,x
        jsr palette_nibble_to_byte
        sta $D200,x             ; Green  
        lda _ssm_rp_defaults+32,x
        jsr palette_nibble_to_byte
        sta $D300,x             ; Blue
        inx
        cpx #16
        bne _ssm_rp_loop
        lda #16
        sta _ssm_rp_idx
        lda #0
        sta _ssm_rp_ramp
_ssm_rp_ramp_loop:
        lda _ssm_rp_ramp
        and #3
        tax
        lda _ssm_rp_level4,x
        tax

        lda _ssm_rp_ramp
        lsr
        lsr
        and #3
        tay
        lda _ssm_rp_level4,y
        sta _ssm_rp_g

        lda _ssm_rp_ramp
        lsr
        lsr
        lsr
        lsr
        tay
        lda _ssm_rp_level3,y
        taz

        ldy _ssm_rp_g
        lda _ssm_rp_idx
        jsr set_palette_color
        inc _ssm_rp_idx
        inc _ssm_rp_ramp
        lda _ssm_rp_ramp
        cmp #48
        bne _ssm_rp_ramp_loop
        jmp restore_ui_palette

_ssm_rp_defaults:
        ; DPaint-style RAMPED default palette (replaces the old C64 set) so the
        ; painting modes behave like the original:
        ;   0-4  grey ramp   black, dk grey, grey, lt grey, white
        ;   5-8  fire ramp   dk red, red, orange, yellow
        ;   9-11 green ramp  dk green, green, lt green
        ;  12-14 blue ramp   dk blue, blue, lt blue
        ;  15    tan/skin
        ; Default cycle ranges (state.asm) and the UI chrome constants
        ; (layout.asm BTN_*/TITLEBAR_COL etc.) match these indices.
        ; Red channel
        .byte $00,$04,$08,$0C,$0F,$08,$0D,$0F
        .byte $0F,$00,$02,$07,$00,$03,$07,$0C
        ; Green channel
        .byte $00,$04,$08,$0C,$0F,$00,$01,$07
        .byte $0E,$06,$0A,$0E,$02,$06,$0C,$09
        ; Blue channel
        .byte $00,$04,$08,$0C,$0F,$00,$01,$00
        .byte $02,$00,$02,$07,$08,$0E,$0F,$05
_ssm_rp_level4: .byte $00,$05,$0A,$0F
_ssm_rp_level3: .byte $00,$08,$0F
_ssm_rp_idx:    .byte 0
_ssm_rp_ramp:   .byte 0
_ssm_rp_g:      .byte 0

;=======================================================================================
; set_palette_color - Set a single palette entry to an RGB color
; Input: A = palette index (0-255)
;        X = red (0-15)
;        Y = green (0-15)
;        Z = blue (0-15)
; Values are expanded to VIC-IV palette bytes: $0->$00, $8->$88, $F->$FF.
; Note: Index $00 is always transparent, $FF is always color RAM foreground
; Destroys: A
;=======================================================================================
set_palette_color:
        sta _spc_idx
        stx _spc_r
        sty _spc_g
        tza
        sta _spc_b
        ldx _spc_idx
        lda _spc_r
        jsr palette_nibble_to_byte
        sta $D100,x
        lda _spc_g
        jsr palette_nibble_to_byte
        sta $D200,x
        lda _spc_b
        jsr palette_nibble_to_byte
        sta $D300,x
        rts

_spc_idx: .byte 0
_spc_r:   .byte 0
_spc_g:   .byte 0
_spc_b:   .byte 0

;---------------------------------------------------------------------------------------
; restore_ui_palette - Repaint the reserved 240..247 UI palette slots.
; Picture/IFF loads may replace the hardware palette; call this afterwards so the
; resident chrome remains stable.
;---------------------------------------------------------------------------------------
restore_ui_palette:
        lda #$00
        sta $D100+UI_BLACK
        sta $D200+UI_BLACK
        sta $D300+UI_BLACK

        lda #$44
        sta $D100+UI_DARK_GREY
        sta $D200+UI_DARK_GREY
        sta $D300+UI_DARK_GREY

        lda #$99
        sta $D100+UI_GREY
        sta $D200+UI_GREY
        sta $D300+UI_GREY

        lda #$CC
        sta $D100+UI_LIGHT_GREY
        sta $D200+UI_LIGHT_GREY
        sta $D300+UI_LIGHT_GREY

        lda #$FF
        sta $D100+UI_WHITE
        sta $D200+UI_WHITE
        sta $D300+UI_WHITE

        lda #$FF
        sta $D100+UI_RED
        lda #$00
        sta $D200+UI_RED
        sta $D300+UI_RED

        lda #$77
        sta $D100+UI_HILITE
        lda #$99
        sta $D200+UI_HILITE
        lda #$FF
        sta $D300+UI_HILITE

        lda #$DD
        sta $D100+UI_SPARE
        lda #$77
        sta $D200+UI_SPARE
        lda #$CC
        sta $D300+UI_SPARE

        lda #UI_BLACK
        sta BORDERCOL
        sta BACKCOL
        rts

;---------------------------------------------------------------------------------------
; palette_nibble_to_byte - Convert a 0-15 RGB component to VIC-IV byte format.
; Input: A = component nibble
; Output: A = repeated nibble ($0->$00, $F->$FF)
; Destroys: A
;---------------------------------------------------------------------------------------
palette_nibble_to_byte:
        and #$0F
        sta _pntb_tmp
        asl
        asl
        asl
        asl
        ora _pntb_tmp
        rts

_pntb_tmp: .byte 0
