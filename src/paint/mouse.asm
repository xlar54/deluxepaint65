;=======================================================================================
; paint/mouse.asm - 1351-compatible mouse on control port 1.
;
; Reads the analog POTs, tracks a logical pointer in canvas pixel space
; (mouse_x 0..319 16-bit, mouse_y 0..199 8-bit), and exposes the left button.
; The POT-read sequence (DDR flip, port-1 select, settle, double-read retry)
; follows the proven mega-simcity approach; the delta math here is the standard
; 1351 7-bit signed-wrap formula.
;
; If an axis tracks backwards on real hardware, flip MOUSE_INVERT_X/Y below.
;=======================================================================================

MOUSE_BUTTON_LEFT       = $10
MOUSE_BUTTON_RIGHT      = $01           ; 1351 right button = joystick "up" (bit 0)
MOUSE_BUTTON_SETTLE     = $40
MOUSE_POT_READ_TRIES    = $20
MOUSE_POT_PORT1_SELECT  = $7F

; --- Which control port the 1351 is plugged into (1 or 2) ----------------------
; The C64/MEGA65 CIA reverses the joystick ports: CIA1 Port A ($DC00) = joystick
; port 2, Port B ($DC01) = joystick port 1. The MEGA65 pot registers are
; $D620/$D621 = port 1 pots (POT A), $D622/$D623 = port 2 pots (POT B). Flip
; MOUSE_PORT and rebuild to move motion + buttons to the other port together.
MOUSE_PORT              = 1
.if MOUSE_PORT == 2
MOU_POT_X               = $D622
MOU_POT_Y               = $D623
MOU_POT_SELECT          = $BF           ; CIA1 PRA bits 7,6 = %10 -> port 2 pots
MOU_BUTTON_PORT         = CIA1_PORT_A   ; joystick port 2
.else
MOU_POT_X               = M65_POT_PORT_A_X
MOU_POT_Y               = M65_POT_PORT_A_Y
MOU_POT_SELECT          = MOUSE_POT_PORT1_SELECT  ; PRA bits 7,6 = %01 -> port 1
MOU_BUTTON_PORT         = CIA1_PORT_B   ; joystick port 1
.endif
MOUSE_MAX_DELTA         = 24
MOUSE_MAX_X             = CVM_LORES_W-1     ; 319 - full-screen pointer bounds
MOUSE_MAX_Y             = CVM_LORES_H-1     ; 199
MOUSE_START_X           = 160
MOUSE_START_Y           = 100
MOUSE_INVERT_X          = 0
MOUSE_INVERT_Y          = 1     ; 1351 POTY rises as the mouse moves up

;---------------------------------------------------------------------------------------
; mouse_init
;---------------------------------------------------------------------------------------
mouse_init:
        lda #0
        sta mouse_buttons
        sta mouse_left_click
        sta mouse_left_release
        sta mouse_left_down
        sta mouse_left_debounce
        sta mouse_right_click
        sta mouse_right_release
        sta mouse_right_down
        sta mouse_right_debounce
        lda #<MOUSE_START_X
        sta mouse_x
        lda #>MOUSE_START_X
        sta mouse_x+1
        lda #MOUSE_START_Y
        sta mouse_y
        jsr mouse_seed_baseline
        rts

;---------------------------------------------------------------------------------------
; mouse_poll - call once per frame
;---------------------------------------------------------------------------------------
mouse_poll:
        lda #0
        sta mouse_left_click
        sta mouse_left_release
        sta mouse_right_click
        sta mouse_right_release
        jsr mouse_read_motion
        jsr mouse_read_buttons
        jsr mouse_update_click
        rts

;---------------------------------------------------------------------------------------
; mouse_seed_baseline - prime old-pot samples so the first poll yields no motion
;---------------------------------------------------------------------------------------
mouse_seed_baseline:
        php
        sei
        jsr mou_save_cia
        jsr mou_prepare_1351
        jsr mou_select_pots
        jsr mou_settle
        jsr mou_read_pot_x
        sta mouse_old_pot_x
        jsr mou_read_pot_y
        sta mouse_old_pot_y
        jsr mou_restore_cia
        plp
        rts

;---------------------------------------------------------------------------------------
; mouse_read_motion - sample both pots, apply signed deltas to mouse_x / mouse_y
;---------------------------------------------------------------------------------------
mouse_read_motion:
        php
        sei
        jsr mou_save_cia
        jsr mou_prepare_1351
        jsr mou_select_pots
        jsr mou_settle
        jsr mou_read_pot_x
        sta mouse_potx_sample
        jsr mou_read_pot_y
        sta mouse_poty_sample
        jsr mou_restore_cia
        plp

        ; --- X delta ---
        lda mouse_potx_sample
        ldx mouse_old_pot_x
        stx mouse_old_pot_x         ; (old already stored; updated below)
        jsr mou_signed_delta        ; A = signed movement (-64..63)/2
        sta mouse_old_pot_x_tmp      ; stash movement
        lda mouse_potx_sample
        sta mouse_old_pot_x
.if MOUSE_INVERT_X
        lda mouse_old_pot_x_tmp
        jsr mou_negate
        sta mouse_old_pot_x_tmp
.endif
        lda mouse_old_pot_x_tmp
        jsr mouse_apply_dx

        ; --- Y delta ---
        lda mouse_poty_sample
        ldx mouse_old_pot_y
        jsr mou_signed_delta
        sta mouse_dy_tmp
        lda mouse_poty_sample
        sta mouse_old_pot_y
.if MOUSE_INVERT_Y
        lda mouse_dy_tmp
        jsr mou_negate
        sta mouse_dy_tmp
.endif
        lda mouse_dy_tmp
        jsr mouse_apply_dy
        rts

;---------------------------------------------------------------------------------------
; mou_signed_delta - A=new sample, X=old sample -> A = signed movement, halved.
; Maps (new-old) mod 128 into -64..63, then arithmetic-halves it.
;---------------------------------------------------------------------------------------
mou_signed_delta:
        stx _msd_old
        sec
        sbc _msd_old            ; raw diff
        clc
        adc #64
        and #$7F
        sec
        sbc #64                 ; A now in -64..63 (two's complement byte)
        asr a                   ; signed /2 (45GS02 arithmetic shift right)
        rts
_msd_old: .byte 0

mou_negate:
        eor #$FF
        clc
        adc #1
        rts

;---------------------------------------------------------------------------------------
; mouse_apply_dx - add signed byte A to mouse_x (16-bit), clamp 0..MOUSE_MAX_X
;---------------------------------------------------------------------------------------
mouse_apply_dx:
        ; clamp magnitude to +/-MOUSE_MAX_DELTA
        jsr mou_clamp_delta
        ; sign-extend A into X
        ldx #0
        cmp #$80
        bcc +
        ldx #$FF
+
        clc
        adc mouse_x
        sta _madx
        txa
        adc mouse_x+1
        sta _madx+1
        ; clamp 0..MOUSE_MAX_X
        lda _madx+1
        bmi _madx_zero          ; negative -> 0
        cmp #>MOUSE_MAX_X
        bcc _madx_store
        bne _madx_max
        lda _madx
        cmp #<MOUSE_MAX_X
        bcc _madx_store
        beq _madx_store
_madx_max:
        lda #<MOUSE_MAX_X
        sta mouse_x
        lda #>MOUSE_MAX_X
        sta mouse_x+1
        rts
_madx_zero:
        lda #0
        sta mouse_x
        sta mouse_x+1
        rts
_madx_store:
        lda _madx
        sta mouse_x
        lda _madx+1
        sta mouse_x+1
        rts
_madx: .word 0

;---------------------------------------------------------------------------------------
; mouse_apply_dy - add signed byte A to mouse_y (8-bit), clamp 0..MOUSE_MAX_Y
;---------------------------------------------------------------------------------------
mouse_apply_dy:
        jsr mou_clamp_delta
        ; sign-extend into X, do 16-bit add against mouse_y
        ldx #0
        cmp #$80
        bcc +
        ldx #$FF
+
        clc
        adc mouse_y
        sta _mady
        txa
        adc #0
        sta _mady+1
        lda _mady+1
        bmi _mady_zero
        bne _mady_max           ; high byte >=1 -> >255 -> clamp max
        lda _mady
        cmp #MOUSE_MAX_Y+1
        bcs _mady_max
        sta mouse_y
        rts
_mady_max:
        lda #MOUSE_MAX_Y
        sta mouse_y
        rts
_mady_zero:
        lda #0
        sta mouse_y
        rts
_mady: .word 0

;---------------------------------------------------------------------------------------
; mou_clamp_delta - clamp signed byte A to +/-MOUSE_MAX_DELTA
;---------------------------------------------------------------------------------------
mou_clamp_delta:
        cmp #$80
        bcs _mcd_neg
        ; positive
        cmp #MOUSE_MAX_DELTA+1
        bcc _mcd_done
        lda #MOUSE_MAX_DELTA
        rts
_mcd_neg:
        cmp #256-MOUSE_MAX_DELTA
        bcs _mcd_done
        lda #256-MOUSE_MAX_DELTA
_mcd_done:
        rts

;---------------------------------------------------------------------------------------
; POT plumbing
;---------------------------------------------------------------------------------------
mou_save_cia:
        lda CIA1_PORT_A
        sta mouse_saved_pra
        lda CIA1_DDRA
        sta mouse_saved_ddra
        lda CIA1_DDRB
        sta mouse_saved_ddrb
        rts

mou_restore_cia:
        lda mouse_saved_pra
        sta CIA1_PORT_A
        lda mouse_saved_ddra
        sta CIA1_DDRA
        lda mouse_saved_ddrb
        sta CIA1_DDRB
        rts

mou_prepare_1351:
        lda #0
        sta CIA1_DDRB
        sta CIA1_DDRA
        rts

mou_select_pots:
        lda CIA1_DDRA
        ora #%11000000
        sta CIA1_DDRA
        lda #MOU_POT_SELECT
        sta CIA1_PORT_A
        rts

mou_settle:
        ldy #24
_mse_o: ldx #0
_mse_i: dex
        bne _mse_i
        dey
        bne _mse_o
        rts

mou_read_pot_x:
        ldy #MOUSE_POT_READ_TRIES
_mrpx:  lda MOU_POT_X
        cmp MOU_POT_X
        beq _mrpx_ok
        dey
        bne _mrpx
        lda mouse_old_pot_x
_mrpx_ok:
        and #$7F
        rts

mou_read_pot_y:
        ldy #MOUSE_POT_READ_TRIES
_mrpy:  lda MOU_POT_Y
        cmp MOU_POT_Y
        beq _mrpy_ok
        dey
        bne _mrpy
        lda mouse_old_pot_y
_mrpy_ok:
        and #$7F
        rts

;---------------------------------------------------------------------------------------
; mouse_read_buttons - left button on CIA1 PORT_B bit 4
;---------------------------------------------------------------------------------------
mouse_read_buttons:
        php
        sei
        jsr mou_save_cia
        jsr mou_prepare_1351
        ldx #MOUSE_BUTTON_SETTLE
_mrb:   dex
        bne _mrb
        lda MOU_BUTTON_PORT
        eor #$FF
        and #(MOUSE_BUTTON_LEFT | MOUSE_BUTTON_RIGHT)
        sta mouse_buttons
        jsr mou_restore_cia
        plp
        rts

;---------------------------------------------------------------------------------------
; mouse_update_click - edge-triggered click (set for one frame on confirmed press)
;---------------------------------------------------------------------------------------
mouse_update_click:
        ; --- left ---
        lda mouse_buttons
        and #MOUSE_BUTTON_LEFT
        beq _mucl_rel
        lda mouse_left_debounce
        cmp #2
        bcs _muc_right
        inc mouse_left_debounce
        lda mouse_left_debounce
        cmp #2
        bne _muc_right
        lda #1
        sta mouse_left_click
        sta mouse_left_down
        bra _muc_right
_mucl_rel:
        lda mouse_left_down
        beq _mucl_relc
        lda #1
        sta mouse_left_release
        lda #0
        sta mouse_left_down
_mucl_relc:
        lda #0
        sta mouse_left_debounce

_muc_right:
        ; --- right ---
        lda mouse_buttons
        and #MOUSE_BUTTON_RIGHT
        beq _mucr_rel
        lda mouse_right_debounce
        cmp #2
        bcs _muc_done
        inc mouse_right_debounce
        lda mouse_right_debounce
        cmp #2
        bne _muc_done
        lda #1
        sta mouse_right_click
        sta mouse_right_down
_muc_done:
        rts
_mucr_rel:
        lda mouse_right_down
        beq _mucr_relc
        lda #1
        sta mouse_right_release
        lda #0
        sta mouse_right_down
_mucr_relc:
        lda #0
        sta mouse_right_debounce
        rts

;---------------------------------------------------------------------------------------
; Variables
;---------------------------------------------------------------------------------------
mouse_x:            .word 0
mouse_y:            .byte 0
mouse_buttons:      .byte 0
mouse_left_click:   .byte 0         ; 1 for one frame on debounced press edge
mouse_left_release: .byte 0         ; 1 for one frame on release edge
mouse_left_down:    .byte 0         ; internal: confirmed-press latch
mouse_left_debounce: .byte 0
mouse_right_click:   .byte 0        ; right-button debounced press edge
mouse_right_release: .byte 0
mouse_right_down:    .byte 0
mouse_right_debounce: .byte 0
mouse_old_pot_x:    .byte 0
mouse_old_pot_y:    .byte 0
mouse_old_pot_x_tmp: .byte 0
mouse_dy_tmp:       .byte 0
mouse_potx_sample:  .byte 0
mouse_poty_sample:  .byte 0
mouse_saved_pra:    .byte 0
mouse_saved_ddra:   .byte 0
mouse_saved_ddrb:   .byte 0
