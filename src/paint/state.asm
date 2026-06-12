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

; Painting modes (Mode menu / F-keys; manual Reference p.227-229)
BPM_MATTE       = 0     ; F1: custom brush paints with its own colours
BPM_COLOR       = 1     ; F2: brush shape filled with the current foreground
BPM_REPLC       = 2     ; F3: brush in original form, NO transparency
BPM_SMEAR       = 3     ; F4: drags the colours under the brush along the stroke
BPM_SHADE       = 4     ; F5: range colours under the brush step up/down (saturating)
BPM_CYCLE       = 5     ; F7: paints stepping through the selected range per dab
BPM_BLEND       = 6     ; F6: runs colours together via palette averaging
BPM_SMOOTH      = 7     ; F8: softens edges (neighbour average under the brush)
BPM_MIX         = 8     ; F9: brush colour mixes 50/50 with the page

RANGE_COUNT     = 6     ; DPaint IV cycle ranges (contiguous palette index spans)

SYM_MODE_MIRROR = 0     ; mirror-image duplication of each point (manual p.204)
SYM_MODE_CYCLIC = 1     ; rotated duplication around the symmetry centre

FILL_TYPE_SOLID      = 0        ; implemented fill type: flat fg/bg colour
FILL_TYPE_BRUSH      = 1        ; UI state first; drawing support comes later
FILL_TYPE_PERSPECT   = 2
FILL_TYPE_PATTERN    = 3
FILL_TYPE_FROMBRUSH  = 4

FILL_GRAD_H          = 0
FILL_GRAD_V          = 1
FILL_GRAD_LINE       = 2
FILL_GRAD_SHAPE      = 3
FILL_GRAD_CIR        = 4
FILL_GRAD_CON        = 5

SPACING_MODE_CONT    = 0        ; continuous path, every pixel
SPACING_MODE_EVERY   = 1        ; Every Nth dot
SPACING_MODE_NTOTAL  = 2        ; N Total stamps distributed along the path
SPACING_MODE_AIR     = 3        ; Airbrush sprays along the path

FILE_REQ_MODE_LOAD   = 0
FILE_REQ_MODE_SAVE   = 1
FILE_REQ_MODE_DELETE = 2
FILE_REQ_RESULT_CANCEL = 0
FILE_REQ_RESULT_OK     = 1
FILE_REQ_RESULT_ERROR  = 2
QUIT_REQ_RESULT_CANCEL = 0
QUIT_REQ_RESULT_SAVE   = 1
QUIT_REQ_RESULT_QUIT   = 2
FLIP_REQ_RESULT_CANCEL = 0
FLIP_REQ_RESULT_OK     = 1
FLIP_AXIS_HORIZ        = 0        ; about the horizontal/X axis (top/bottom swap)
FLIP_AXIS_VERT         = 1        ; about the vertical/Y axis (left/right swap)
FILE_NAME_MAX        = 12
FILE_DIR_ROWS        = 5
FILE_DIR_MAX         = 16
FILE_DIR_NAME_MAX    = 16
FILE_DIR_ENTRY_LEN   = FILE_DIR_NAME_MAX + 1

;---------------------------------------------------------------------------------------
; paint_state_init - establish defaults
;---------------------------------------------------------------------------------------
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

;---------------------------------------------------------------------------------------
; State variables
;---------------------------------------------------------------------------------------
cur_fg:         .byte 4         ; foreground colour (left button)
cur_bg:         .byte 0         ; background colour (right button)
cur_tool:       .byte 0         ; current drawing tool (TOOL_*)
brush_index:    .byte 0         ; built-in brush strip selection, 0..9
brush_shape:    .byte 0         ; BRUSH_* shape class
brush_size:     .byte 0         ; radius/half-size, or sparse pattern id
brush_paint_mode: .byte 1       ; painting mode (BPM_*); pickup auto-sets Matte
range_lo:       .byte 0, 5, 9, 12, 0, 0 ; cycle range spans (lo >= hi = empty);
range_hi:       .byte 4, 8, 11, 14, 0, 0 ; defaults = the palette's four ramps:
                                ; greys 0-4, fire 5-8, greens 9-11, blues 12-14
cur_range:      .byte 0         ; selected range index ($FF = none)
cyc_color:      .byte 0         ; Mode>Cycle current colour (snaps into range)
custom_brush_valid: .byte 0     ; 1 = Attic custom brush descriptor/data are valid
custom_brush_w: .word 0         ; captured brush width in pixels
custom_brush_h: .byte 0         ; captured brush height in pixels
custom_brush_hx: .word 0        ; handle offset X (default centre)
custom_brush_hy: .byte 0        ; handle offset Y (default centre)
custom_brush_trans: .byte 0     ; transparent colour latched at pickup time
cfreehand_fill: .byte 0         ; 0=continuous freehand, 1=filled freehand shape
brushsel_poly_mode: .byte 0     ; 1=polygonal brush selector until another tool is chosen
draw_color:     .byte 4         ; colour the active draw uses (fg or bg)
bar_hidden:     .byte 0         ; F9: 1 = title/menu bar hidden (page revealed)
tools_hidden:   .byte 0         ; F10: 1 = toolbox hidden
canvas_top:     .byte 8         ; dynamic paint bounds: TITLEBAR_H or 0
canvas_right:   .word 295       ; CANVAS_X1 or SCREEN_W-1
sym_on:         .byte 0         ; symmetry on/off (SY tool)
sym_mode:       .byte 0         ; SYM_MODE_MIRROR / SYM_MODE_CYCLIC
sym_order:      .byte 1         ; symmetry order: 1, 2 or 4 points
sym_cx:         .word 160       ; symmetry centre in page coords (default = page centre,
sym_cy:         .byte 100       ; moved via the Symmetry requester's Place pick)
sym_place:      .byte 0         ; 1 = the next canvas click re-centres the symmetry
grid_on:        .byte 0         ; grid mode toggle
grid_spacing_idx: .byte 1       ; cycle index: 0=4, 1=8, 2=16, 3=32
grid_x_spacing: .byte 8         ; current grid X spacing in pixels
grid_y_spacing: .byte 8         ; current grid Y spacing in pixels
grid_x_half:   .byte 4          ; spacing/2 for nearest-grid rounding
grid_y_half:   .byte 4
grid_x_mask:   .byte $F8        ; low-byte mask for power-of-two snap
grid_y_mask:   .byte $F8
air_nozzle_idx: .byte 1         ; 0=tight, 1=normal, 2=wide, 3=broad
air_radius:    .byte 8          ; random offset radius/half-span
air_mask:      .byte $0F        ; mask for power-of-two spray span
air_dabs:      .byte 6          ; brush dabs per frame
spacing_idx:   .byte 0          ; line/shape spacing preset index
spacing_every: .byte 1          ; stamp every Nth Bresenham point
spacing_mode:  .byte 0          ; SPACING_MODE_* from the Spacing requester
spacing_total_idx: .byte 4      ; requester table index, default 40 total
spacing_total: .byte 40         ; N Total target stamp count
spacing_air_idx: .byte 0        ; requester table index, default 1 spray
spacing_air_count: .byte 1      ; airbrush sprays per path point
mag_on:         .byte 0         ; magnify (fat-bits) mode active
fill_type_mode: .byte FILL_TYPE_SOLID ; current Fill Type requester mode
fill_type_wrap: .byte 0         ; Fill Type Wrap toggle
fill_type_random: .byte 0       ; random dither toggle
fill_type_dither: .byte 0       ; simple dither on/off for now
fill_type_grad: .byte FILL_GRAD_H ; selected range/gradient direction
fill_type_apply: .byte 0        ; nonzero while paint tools apply Fill Type
file_req_mode:   .byte FILE_REQ_MODE_LOAD ; 0=Load Picture, 1=Save Picture
file_req_drive:  .byte 8        ; selected device number, 8..11
file_req_result: .byte 0        ; 0=cancel/no-op, 1=accepted
quit_req_result: .byte 0        ; 0=cancel/no-op, 1=save then quit, 2=quit now
quit_requested:  .byte 0        ; top-level main loop exits to BASIC when set
flip_req_result: .byte 0        ; 0=cancel/no-op, 1=picture flipped
flip_axis:       .byte 0        ; FLIP_AXIS_* chosen by Picture>Flip
color_pick_active: .byte 0      ; 1 = eyedropper armed from the colour indicator
file_name_len:   .byte 8        ; base filename only; .pic/.pal are appended on save
file_name_buf:   .text "untitled", 0
                 .fill FILE_NAME_MAX + 1 - 9, 0
file_save_status: .byte 0       ; 0=last save ok/no-op, nonzero=error
file_load_status: .byte 0       ; 0=last load ok/no-op, nonzero=error
; per-tool filled(1)/unfilled(0) flag (indexed by TOOL_*; 16 entries)
shape_fill:      .byte 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
