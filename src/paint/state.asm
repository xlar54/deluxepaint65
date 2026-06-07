;=======================================================================================
; paint/state.asm - Global paint state (resident).
;
; Kept tiny: only what the core paint loop needs every frame. Tool-specific
; state that belongs to an overlay (menus, modes, ranges, etc.) lives there.
;=======================================================================================

; Tool IDs -- order matches the DeluxePaint IV toolbox grid (col0 then col1,
; row by row). See paint/ui.asm tool_* tables.
TOOL_DFREEHAND  = 0     ; dotted freehand
TOOL_CFREEHAND  = 1     ; continuous freehand / filled shape
TOOL_LINE       = 2     ; straight line
TOOL_CURVE      = 3     ; curve
TOOL_FILL       = 4     ; flood fill
TOOL_AIRBRUSH   = 5     ; airbrush
TOOL_RECT       = 6     ; rectangle (unfilled/filled)
TOOL_CIRCLE     = 7     ; circle
TOOL_ELLIPSE    = 8     ; ellipse
TOOL_POLYGON    = 9     ; polygon
TOOL_BRUSHSEL   = 10    ; brush selector (pick up custom brush)
TOOL_TEXT       = 11    ; text
TOOL_GRID       = 12    ; grid constraint toggle
TOOL_SYMMETRY   = 13    ; symmetry
TOOL_MAGNIFY    = 14    ; magnify / fat bits
TOOL_ZOOM       = 15    ; magnify scale up/down

BRUSH_ROUND     = 0
BRUSH_SQUARE    = 1
BRUSH_SPARSE    = 2
BRUSH_CUSTOM    = 3

;---------------------------------------------------------------------------------------
; paint_state_init - establish defaults
;---------------------------------------------------------------------------------------
paint_state_init:
        lda #1                  ; foreground = white
        sta cur_fg
        sta draw_color          ; current draw colour (left=fg / right=bg)
        lda #0                  ; background = black
        sta cur_bg
        lda #TOOL_DFREEHAND
        sta cur_tool
        lda #0
        sta grid_on
        sta sym_on
        sta mag_on
        sta brush_index
        sta brush_shape
        sta custom_brush_valid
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

;---------------------------------------------------------------------------------------
; State variables
;---------------------------------------------------------------------------------------
cur_fg:         .byte 1         ; foreground colour (left button)
cur_bg:         .byte 0         ; background colour (right button)
cur_tool:       .byte 0         ; current drawing tool (TOOL_*)
brush_index:    .byte 0         ; built-in brush strip selection, 0..9
brush_shape:    .byte 0         ; BRUSH_* shape class
brush_size:     .byte 0         ; radius/half-size, or sparse pattern id
custom_brush_valid: .byte 0     ; 1 = Attic custom brush descriptor/data are valid
custom_brush_w: .word 0         ; captured brush width in pixels
custom_brush_h: .byte 0         ; captured brush height in pixels
custom_brush_hx: .word 0        ; handle offset X (default centre)
custom_brush_hy: .byte 0        ; handle offset Y (default centre)
custom_brush_trans: .byte 0     ; transparent colour latched at pickup time
draw_color:     .byte 1         ; colour the active draw uses (fg or bg)
sym_on:         .byte 0         ; symmetry mode: mirror drawing across the vertical centre
grid_on:        .byte 0         ; grid mode toggle (fixed 8x8 snap; requester later)
mag_on:         .byte 0         ; magnify (fat-bits) mode active
; per-tool filled(1)/unfilled(0) flag (indexed by TOOL_*; 16 entries)
shape_fill:      .byte 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
