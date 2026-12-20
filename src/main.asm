;=======================================================================================
; DIGIPAINT 65 - Main resident entry point
;
; A Digi-Paint 3 style paint program for the MEGA65.
;
; MEMORY MAP (overlay-ready; see README / ARCHITECTURE):
;   $2001-$9FFF  Resident program: this file + paint modules + graphics library.
;                MUST stay below the overlay window -- guarded by .cerror at EOF.
;   $A000-$AFFF  MODAL OVERLAY WINDOW (OVR_WINDOW_*). One 4KB overlay at a time is
;                DMA'd here from its Attic slot and JMP'd into; it runs modal
;                (call -> return) and RTSes back. Requesters, workers, menus.
;   $B000-$BFFF  MODE OVERLAY WINDOW (OVR_MODE_WINDOW_*). Reserved for ONE persistent
;                paint mode (magnify; later stencil/perspective). A mode overlay stays
;                loaded while its mode is active, so modal overlays at $A000 can run
;                (e.g. flood fill inside magnify) without clobbering it. EXCEPTION:
;                the 8KB file requester spans $A000-$BFFF; its invoker deactivates any
;                active mode first (mode_leave_active).
;                Resident code is guarded so it never grows into $A000.
;   $10000-$11FFF RESERVED: C65 KERNAL DOS variables (clobbered by disk I/O) - DO NOT USE.
;   $12000       Screen RAM (char-code map for FCM bitmap mode); ends ~$13574 (80-col).
;   $1F800-$1FFFF C65 colour-RAM window (first 2K of colour RAM) - avoid.
;   $40000       Canvas: 320x200 256-colour bitmap framebuffer (64000 bytes).
;   $50000       Magnify/preview snapshot page (spare); colour RAM lives at $FF80000.
;   $80xxxxx     Attic megabyte slots holding staged overlay PRGs (future).
;   $8010000     Attic undo page: one full framebuffer for the last paint action.
;   $8020000     Attic custom brush page: row-major captured brush pixels.
;   $8030000     Modal save-under scratch for menus/requesters.
;   $8040000     Overlay assets, 4KB slots (About, Fill Type, ...).
;=======================================================================================

        .cpu "45gs02"
        .include "assets/ui_font_layout.asm"

;=======================================================================================
; Hardware constants (shared with the graphics library, mirrors src/main.asm)
;=======================================================================================
BORDERCOL               = $D020
BACKCOL                 = $D021
VIC4_KEY                = $D02F
VIC3_MMAP_CTRL          = $D030
VIC3_PAL_RAM_BIT        = $04
VIC3_CTRL               = $D031
CPU_40MHZ_BIT           = $40
VIC_TBDRPOS             = $D048
VIC_BBDRPOS             = $D049
VIC4_CTRL               = $D054
VIC4_LINESTPLSB         = $D058
VIC4_LINESTPMSB         = $D059
VIC_SDBDRWD             = $D05C
VIC4_HOTREGS            = $D05D
VIC4_SCRNPTRLSB         = $D060
VIC4_SCRNPTRMSB         = $D061
VIC4_SCRBPTRBNK         = $D062
VIC4_COLPTRLSB          = $D064
VIC4_COLPTRMSB          = $D065
VIC4_TEXTXPOS           = $D04C
VIC4_TEXTYPOS           = $D04E
VIC4_CHRCOUNT           = $D05E
VIC4_DISPROWS           = $D07B

; Hardware math registers (used by the graphics library)
MULTINA     = $D770
MULTINB     = $D774
MULTOUT     = $D778
DIVOUT      = $D768
DIVBUSY     = $D70F

; VIC-IV sprite registers (hardware mouse pointer = sprite 0)
SPRITE0_X               = $D000
SPRITE0_Y               = $D001
SPRITE_X_MSB            = $D010
SPRITE_ENABLE           = $D015
SPRITE_Y_EXPAND         = $D017
SPRITE_PRIORITY         = $D01B
SPRITE_MULTICOLOR       = $D01C
SPRITE_X_EXPAND         = $D01D
SPRITE0_COLOR           = $D027
VIC4_SPRXMSB9           = $D05F
VIC4_SPRPTRADRLSB       = $D06C
VIC4_SPRPTRADRMSB       = $D06D
VIC4_SPRPTRBNK          = $D06E
VIC4_SPRYMSB8           = $D077
VIC4_SPRYMSB9           = $D078

; CIA1 / POT (1351-compatible mouse on control port 1)
CIA1_PORT_A             = $DC00
CIA1_PORT_B             = $DC01
CIA1_DDRA               = $DC02
CIA1_DDRB               = $DC03
M65_POT_PORT_A_X        = $D620
M65_POT_PORT_A_Y        = $D621

; Screen RAM (FCM char-code map). MUST avoid $10000-$11FFF (reserved for C65 KERNAL
; DOS variables - clobbered by any disk I/O) and $1F800-$1FFFF (C65 colour-RAM window).
; Placed at $12000 (free, just past the DOS area; 80-col map = 5500 bytes -> ends $13574).
SCREEN_RAM              = $12000
CHAR_DATA               = $40000        ; bitmap framebuffer base (the canvas)
CHAR_CODE_BASE          = $1000         ; $40000/64
PTR                     = $FC           ; 4-byte zero-page pointer (graphics lib)
CB_PTR                  = $F0           ; 4-byte Attic pointer for custom brush pixels

; KERNAL calls used by the boot asset loader and picture save/load plumbing.
KERNAL_SETBNK           = $FF6B
KERNAL_SETLFS           = $FFBA
KERNAL_SETNAM           = $FFBD
KERNAL_OPEN             = $FFC0
KERNAL_CLOSE            = $FFC3
KERNAL_CHKIN            = $FFC6
KERNAL_CHKOUT           = $FFC9
KERNAL_CLRCHN           = $FFCC
KERNAL_CHRIN            = $FFCF
KERNAL_CHROUT           = $FFD2
KERNAL_LOAD             = $FFD5

; Boot asset staging and Attic slots.
ASSET_STAGE_BANK        = $05           ; $50000 staging, before snapshot use
ASSET_STAGE_ADDR        = $0000
ATTIC_UI_FONT_MB        = $80
ATTIC_UI_FONT_BANK      = $00
ATTIC_UI_FONT_ADDR      = $0000
ATTIC_UI_FONT_PHYS      = $8000000
ATTIC_UNDO_MB           = $80
ATTIC_UNDO_BANK         = $01
ATTIC_UNDO_ADDR         = $0000
ATTIC_UNDO_PHYS         = $8010000
ATTIC_CUSTOM_BRUSH_MB   = $80
ATTIC_CUSTOM_BRUSH_BANK = $02
ATTIC_CUSTOM_BRUSH_ADDR = $0000
ATTIC_CUSTOM_BRUSH_PHYS = $8020000
ATTIC_MODAL_SAVE_MB     = $80
ATTIC_MODAL_SAVE_BANK   = $03
ATTIC_MODAL_SAVE_ADDR   = $0000
ATTIC_MODAL_SAVE_PHYS   = $8030000
ATTIC_OVR_ABOUT_MB      = $80
ATTIC_OVR_ABOUT_BANK    = $04
ATTIC_OVR_ABOUT_ADDR    = $0000
ATTIC_OVR_ABOUT_PHYS    = $8040000
ATTIC_OVR_FILLTYPE_MB   = $80
ATTIC_OVR_FILLTYPE_BANK = $04
ATTIC_OVR_FILLTYPE_ADDR = $1000
ATTIC_OVR_FILLTYPE_PHYS = $8041000
ATTIC_OVR_FILE_MB       = $80
ATTIC_OVR_FILE_BANK     = $04
ATTIC_OVR_FILE_ADDR     = $2000
ATTIC_OVR_FILE_PHYS     = $8042000
ATTIC_OVR_FLOOD_MB      = $80
ATTIC_OVR_FLOOD_BANK    = $04
ATTIC_OVR_FLOOD_ADDR    = $4000
ATTIC_OVR_FLOOD_PHYS    = $8044000
ATTIC_OVR_QUIT_MB       = $80
ATTIC_OVR_QUIT_BANK     = $04
ATTIC_OVR_QUIT_ADDR     = $5000
ATTIC_OVR_QUIT_PHYS     = $8045000
ATTIC_OVR_FLIP_MB       = $80
ATTIC_OVR_FLIP_BANK     = $04
ATTIC_OVR_FLIP_ADDR     = $6000
ATTIC_OVR_FLIP_PHYS     = $8046000
ATTIC_OVR_NOTIMPL_MB    = $80
ATTIC_OVR_NOTIMPL_BANK  = $04
ATTIC_OVR_NOTIMPL_ADDR  = $7000
ATTIC_OVR_NOTIMPL_PHYS  = $8047000
ATTIC_OVR_SPACING_MB    = $80
ATTIC_OVR_SPACING_BANK  = $04
ATTIC_OVR_SPACING_ADDR  = $8000
ATTIC_OVR_SPACING_PHYS  = $8048000
ATTIC_OVR_MENU_MB       = $80
ATTIC_OVR_MENU_BANK     = $04
ATTIC_OVR_MENU_ADDR     = $9000
ATTIC_OVR_MENU_PHYS     = $8049000
ATTIC_OVR_MAG_MB        = $80
ATTIC_OVR_MAG_BANK      = $04
ATTIC_OVR_MAG_ADDR      = $A000
ATTIC_OVR_MAG_PHYS      = $804A000
ATTIC_OVR_RANGE_MB      = $80
ATTIC_OVR_RANGE_BANK    = $04
ATTIC_OVR_RANGE_ADDR    = $B000
ATTIC_OVR_RANGE_PHYS    = $804B000
ATTIC_OVR_SYMM_MB       = $80
ATTIC_OVR_SYMM_BANK     = $04
ATTIC_OVR_SYMM_ADDR     = $C000
ATTIC_OVR_SYMM_PHYS     = $804C000
OVR_SYMM_SIN_OFF        = $0E00         ; sin*127 table inside the parked overlay image
ATTIC_OVR_TEXT_MB       = $80
ATTIC_OVR_TEXT_BANK     = $04
ATTIC_OVR_TEXT_ADDR     = $D000
ATTIC_OVR_TEXT_PHYS     = $804D000
ATTIC_OVR_SHAPE_MB      = $80
ATTIC_OVR_SHAPE_BANK    = $04
ATTIC_OVR_SHAPE_ADDR    = $E000
ATTIC_OVR_SHAPE_PHYS    = $804E000
ATTIC_OVR_SPARE_MB      = $80
ATTIC_OVR_SPARE_BANK    = $04
ATTIC_OVR_SPARE_ADDR    = $F000
ATTIC_OVR_SPARE_PHYS    = $804F000
ATTIC_OVR_IFF_MB        = $80
ATTIC_OVR_IFF_BANK      = $07
ATTIC_OVR_IFF_ADDR      = $0000
ATTIC_OVR_IFF_PHYS      = $8070000
ATTIC_OVR_PALETTE_MB    = $80
ATTIC_OVR_PALETTE_BANK  = $07
ATTIC_OVR_PALETTE_ADDR  = $1000
ATTIC_OVR_PALETTE_PHYS  = $8071000
ATTIC_OVR_GRID_MB       = $80
ATTIC_OVR_GRID_BANK     = $07
ATTIC_OVR_GRID_ADDR     = $2000
ATTIC_OVR_GRID_PHYS     = $8072000
ATTIC_OVR_CURVE_MB      = $80
ATTIC_OVR_CURVE_BANK    = $07
ATTIC_OVR_CURVE_ADDR    = $3000
ATTIC_OVR_CURVE_PHYS    = $8073000
ATTIC_MIXLUT_MB         = $80
ATTIC_MIXLUT_BANK       = $05
ATTIC_MIXLUT_ADDR       = $0000
ATTIC_MIXLUT_PHYS       = $8050000      ; 64x64 mix table, 256-byte stride (a,b)
ATTIC_PANEL_MB          = $80
ATTIC_PANEL_BANK        = $06
ATTIC_PANEL_BAR_ADDR    = $0000         ; page strip under the title bar (2560B)
ATTIC_PANEL_TOOLS_ADDR  = $0A00         ; page strips under the toolbox (24x192B)
ATTIC_SPARE_MB          = $80           ; Picture>Spare: the second 320x200 page
ATTIC_SPARE_BANK        = $08
ATTIC_SPARE_ADDR        = $0000
ATTIC_SPARE_PHYS        = $8080000

; Screen modes (graphics library)
MODE_BASIC      = 0
; Mode slots 1 and 2 were retired with the old character-mode text renderer.
MODE_BITMAP40   = 3
MODE_BITMAP80   = 4

;=======================================================================================
; Overlay window + Attic slots (reserved now; populated as overlays are added)
;=======================================================================================
OVR_WINDOW_ADDR         = $A000
OVR_WINDOW_SIZE         = $1000         ; 4 KB MODAL window shared by call-return overlays
OVR_ASSET_SIZE          = OVR_WINDOW_SIZE
OVR_FILE_WINDOW_SIZE    = $2000         ; 8 KB CPU window used only by ovr-file
OVR_FILE_ASSET_SIZE     = OVR_FILE_WINDOW_SIZE
OVR_IFF_WINDOW_SIZE     = $1000         ; 4 KB CPU window for the IFF load/save worker
OVR_IFF_ASSET_SIZE      = OVR_IFF_WINDOW_SIZE
OVR_MODE_WINDOW_ADDR    = $B000         ; 4 KB MODE window: one persistent paint mode
OVR_MODE_WINDOW_SIZE    = $1000         ; (magnify; later stencil/perspective). Only
                                        ; ovr-file may trespass here, after
                                        ; mode_leave_active deactivates the mode.

; Screen geometry (DeluxePaint IV layout) lives in paint/layout.asm, included
; with the paint modules below.

; Sprite pointer placement: VIC sprite coords = canvas pixel + these offsets.
SPRITE_SCREEN_X         = $18           ; 24 = standard sprite-X at screen left edge
SPRITE_SCREEN_Y         = 50

; Optional real-HW sprite-X correction. PLATFORM_FLAGS bit5 = 1 on real HW (and in
; mega65-emu, which identifies as real HW by default), 0 under Xemu; detect_platform
; adds SPRITE_X_HW_FIX to the pointer sprite X when it is set. The +16 shift some
; projects needed (mega-simcity) is NOT settled (see .template MEGA65_NOTES
; "Hardware sprites": ms-pacman-mega65 found it puts sprites right of true on HW),
; and mega65-emu renders sprites exactly like Xemu while reporting real HW, so +16
; drew the pointer 16px right of where clicks/painting land. Hit-testing always uses
; mouse_x (unshifted). Kept at 0; set back to 16 only if hardware proves it needed.
PLATFORM_FLAGS          = $D60F
PLATFORM_REAL_HW_BIT    = $20
SPRITE_X_HW_FIX         = 0

;=======================================================================================
; BASIC stub : SYS 8210 ($2012)
;=======================================================================================
        * = $2001
        .word (+), 2025
        .byte $fe, $02, $30             ; BANK 0
        .byte ':'
        .byte $9e                       ; SYS
        .text "8210"
        .byte 0
+       .word 0

        * = $2012

;=======================================================================================
; main entry
;=======================================================================================
main:
        cld
        ; Capture what Quit must hand back to BASIC, before anything changes it:
        ; the SYS stack level, the base page we borrow ($F0-$FF) and the boot font
        ; pointer CHARPTR ($D068-$D06B; on real HW the font is in WOM, not $02D000).
        tsx
        stx boot_sp
        ldx #15
-       lda $F0,x
        sta boot_zp,x
        dex
        bpl -
        ldx #3
-       lda $D068,x
        sta boot_charptr,x
        dex
        bpl -
        cli
        jsr assets_boot_load
        sei
        jsr enable_40mhz
        jsr detect_platform             ; sprite_x_fix = SPRITE_X_HW_FIX on real HW
                                        ; (currently 0 - see the constant). Must follow
                                        ; the enable_40mhz VIC-IV I/O unlock.

        ; Bring up the 320x200 256-colour bitmap canvas (clears to colour 0).
        lda #MODE_BITMAP40
        jsr set_screen_mode
        jsr restore_default_palette     ; standard 16 colours visible as 0..15
        jsr canvas_mode_init            ; active canvas mode descriptor = Lo-Res FCM8

        lda #UI_BLACK
        sta BORDERCOL
        sta BACKCOL

        ; Paint state + UI (defaults + mix LUT live in ovr-text's boot entry).
        jsr ovr_text_boot
        jsr panel_save_all              ; capture the page strips beneath the chrome
        jsr ui_draw                     ; DeluxePaint chrome (titlebar, toolbox, palette)
        jsr mouse_init
        jsr pointer_sprite_init

        ; Empty the $D610 hardware key queue: it still holds what was typed to
        ; start us (RUN"..." / an emulator's autoload text). Write = dequeue.
-       lda KEY_ASCII
        beq +
        sta KEY_ASCII
        bra -
+       sta key_offered                 ; A = 0

main_loop:
        lda quit_requested
        beq _ml_run
        jmp app_exit
_ml_run:
        ; Every key reader takes only its own keys, so a key nobody wants would sit
        ; at the head of the queue and block all later shortcuts. If the head key is
        ; the one every handler was offered last pass, drop it.
        lda KEY_ASCII
        beq _ml_key_set
        cmp key_offered
        bne _ml_key_set
        sta KEY_ASCII                   ; unclaimed: dequeue
        lda KEY_ASCII                   ; the next key (or 0) is offered this pass
_ml_key_set:
        sta key_offered
        ; Poll the mouse while the previous frame is still on screen, so the whole
        ; vblank window is free for the expensive restore+redraw below.
        jsr mouse_poll
        jsr pointer_position            ; reflect mouse onto sprite 0

        jsr wait_raster                 ; now enter vblank, then mutate the page

        jsr ui_colorpick_update         ; eyedropper from the FG/BG colour indicator
        bcs main_loop

        jsr sym_place_update            ; Symmetry requester Place: click re-centres
        bcs main_loop

        jsr menu_shortcut_update        ; DPaint shortcuts: About/Quit, etc.
        jsr menu_bar_update             ; brand name <-> menu titles on hover

        ; SIZE/nozzle mode owns input until it is committed, so a held/right click
        ; cannot be reinterpreted as another toolbar requester.
        lda air_size_active
        beq _ml_regular_input
        jsr tool_handle
        jmp main_loop

_ml_regular_input:
        ; --- left-click (edge): toolbar select / actions / palette (x >= TOOLBOX_X) ---
        lda mouse_left_click
        beq _ml_rclick
        lda mouse_y
        cmp canvas_top                  ; 0 while the bar is hidden -> never a menu hit
        bcs _ml_chktoolbar
        jsr menu_bar_click              ; over the visible menu bar
        jmp main_loop
_ml_chktoolbar:
        lda mouse_x+1                   ; toolbar = x > canvas_right (only possible
        cmp canvas_right+1              ; while the toolbox is visible)
        bcc _ml_rclick
        bne _ml_uihc
        lda mouse_x
        cmp canvas_right
        bcc _ml_rclick
        beq _ml_rclick
_ml_uihc:
        jsr ui_handle_click             ; x >= TOOLBOX_X -> toolbar (select / actions / palette)
        jmp main_loop

_ml_rclick:
        ; --- right-click on the toolbar: tool-specific modifier action ---
        lda mouse_right_click
        beq _ml_tool
        lda bar_hidden                  ; hidden menu bar: right-click along the top
        beq _ml_rcbar                   ; edge re-opens it (manual p.205)
        lda mouse_y
        cmp #4
        bcs _ml_rcbar
        jsr panel_bar_show
        jmp main_loop
_ml_rcbar:
        lda mouse_y
        cmp canvas_top
        bcc _ml_tool
        lda mouse_x+1
        cmp canvas_right+1
        bcc _ml_tool
        bne _ml_rdo
        lda mouse_x
        cmp canvas_right
        bcc _ml_tool
        beq _ml_tool
_ml_rdo:
        jsr ui_handle_rclick
        jmp main_loop

_ml_tool:
        ; --- canvas tool interaction (freehand / shapes / fill) ---
        jsr tool_handle
        jmp main_loop

; Quit: return to BASIC's READY by RTS from the SYS - no reset (with AUTOBOOT.C65
; on the disk a reset would just restart the program). .template MEGA65_NOTES
; "Returning to BASIC": on real HW the font is in WOM, and CINT leaves CHARPTR at
; $021800 (ROM code), so the boot CHARPTR is written back AFTER CINT; the old
; hardcoded $02D000 garbled the text on hardware.
app_exit:
        sei
        lda #0
        sta SPRITE_ENABLE               ; drop the pointer sprite
        jsr KERNAL_CLRCHN               ; reset KERNAL I/O channels
        ldx #15                         ; BASIC/KERNAL's base page as it was at SYS
-       lda boot_zp,x                   ; (before CINT, which rebuilds the editor's
        sta $F0,x                       ; own pointers there)
        dex
        bpl -
        lda #$37                        ; map BASIC ROM + KERNAL + I/O back in
        sta $01                         ; BEFORE CINT, which needs the full ROM map
        jsr restore_default_screen      ; text mode, CINT + IOINIT
        ldx #3                          ; boot font pointer, after CINT recomputed it
-       lda boot_charptr,x
        sta $D068,x
        dex
        bpl -
        ldx #15                         ; the ROM's 16 colours (restore_default_palette
-       lda rom_pal_r,x                 ; loads the DPaint ramp: colour 6 = red)
        sta $D100,x
        lda rom_pal_g,x
        sta $D200,x
        lda rom_pal_b,x
        sta $D300,x
        dex
        bpl -
        lda #6
        sta BORDERCOL
        sta BACKCOL
        ldx boot_sp                     ; back to the SYS's stack level
        txs
        cli
        rts                             ; -> BASIC READY

key_offered:    .byte 0             ; head of $D610 when the last main-loop pass began
boot_sp:        .byte 0
boot_zp:        .fill 16
boot_charptr:   .fill 4
; MEGA65 ROM colours 0-15, nibble-swapped register values (.template kst_to_basic)
rom_pal_r:      .byte $00,$FF,$FF,$00,$FF,$00,$00,$FF,$FF,$AA,$FF,$55,$88,$99,$99,$BB
rom_pal_g:      .byte $00,$FF,$00,$FF,$00,$FF,$00,$FF,$66,$44,$77,$55,$88,$FF,$99,$BB
rom_pal_b:      .byte $00,$FF,$00,$FF,$FF,$00,$FF,$00,$00,$00,$77,$55,$88,$99,$FF,$BB

;---------------------------------------------------------------------------------------
; enable_40mhz - full 40MHz mode
;---------------------------------------------------------------------------------------
enable_40mhz:
        lda #65
        sta $00
        lda #$47
        sta VIC4_KEY
        lda #$53
        sta VIC4_KEY
        lda #CPU_40MHZ_BIT
        tsb VIC3_CTRL
        lda #$80
        tsb VIC4_HOTREGS
        rts

;---------------------------------------------------------------------------------------
; wait_raster - sync each frame to the start of vertical blank (raster >= 256).
;
; The shape tools restore + redraw the whole 64000-byte canvas page every frame
; while a drag is in progress. If that happens mid-canvas it races the raster beam
; and the lower part of shapes tears/drops out. Syncing to vblank gives the loop
; the whole blank + top border (~7ms) to finish the restore+redraw before the beam
; scans the canvas, so the display stays clean during drags.
;
; $D011 bit 7 = raster bit 8 (VIC-II/III compat); set when raster >= 256, which is
; safely below the ~200-line PAL display window.
;---------------------------------------------------------------------------------------
wait_raster:
_wr_inview:
        lda $D011
        bmi _wr_inview          ; still in vblank from last frame -> let it pass
_wr_wait:
        lda $D011
        bpl _wr_wait            ; wait for raster to re-enter vblank (>= 256)
        rts

;=======================================================================================
; Paint modules
;=======================================================================================
        .include "paint/assets.asm"
        .include "paint/canvas_mode.asm"
        .include "paint/layout.asm"
        .include "paint/state.asm"
        .include "paint/mouse.asm"
        .include "paint/pointer.asm"
        .include "paint/canvas.asm"
        .include "paint/tools.asm"
        .include "paint/undo.asm"
        .include "paint/modal.asm"
        .include "paint/overlays.asm"
        .include "paint/ui.asm"
        .include "paint/menu.asm"
        .include "paint/panels.asm"
        .include "paint/spare.asm"

;=======================================================================================
; Graphics library (canvas engine)
;=======================================================================================
        .include "graphics/fcm.asm"
        .include "graphics/bitmap.asm"
        .include "graphics/rectangle.asm"
        .include "graphics/circle.asm"
        .include "graphics/ellipse.asm"
        .include "graphics/polygon.asm"
        .include "graphics/floodfill.asm"
        .include "graphics/gradient.asm"
        .include "graphics/gradfill.asm"

;=======================================================================================
; Build-time guard: resident code must not grow into the overlay window at $A000.
;=======================================================================================
resident_end_marker:
        .cerror * > OVR_WINDOW_ADDR, "resident code grew past OVR_WINDOW_ADDR ($A000); scuttle a feature to an overlay"
