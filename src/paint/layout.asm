;=======================================================================================
; paint/layout.asm - DeluxePaint IV style screen geometry (320x200 FCM bitmap).
;
;  +------------------------------------------------+  y=0
;  | Title / Menu bar                "DeluxePaint"   |  TITLEBAR_H
;  +-----------------------------------------+--+--+  y=TITLEBAR_H
;  |                                         |brush|  24x16 brush bank
;  |                                         +-----+
;  |                                         |  |  |  tool buttons
;  |              CANVAS (page)              |  |  |  (2 cols x 8 rows,
;  |                                         |  |  |   12x10 beveled)
;  |                                         +-----+
;  |                                         |UN/CL|
;  |                                         |FG/BG|
;  |                                         |pal. |
;  +-----------------------------------------+-----+  y=199
;                                          x=TOOLBOX_X
;
; The toolbar is a narrow 24px strip on the right (two 12px button columns), matching
; DeluxePaint IV. Buttons are 12x10 with a raised bevel (white top/left, black
; bottom/right). The canvas is everything to its left (x 0..CANVAS_X1).
;=======================================================================================

SCREEN_W            = CVM_LORES_W       ; 320
SCREEN_H            = CVM_LORES_H       ; 200

; --- Title / menu bar ---
TITLEBAR_H          = 8                 ; one cell row - panels save/restore cell-aligned

; --- Reserved UI palette entries ---
; IFF/picture palettes may replace colours 0..239. The chrome lives in 240..247 so
; menu bars, requesters, icons, and hardware cursors stay readable after imports.
UI_RESERVED_FIRST   = $F0
UI_RESERVED_LAST    = $F7
UI_RESERVED_REMAP   = $F8              ; imported pixels in the UI range map here
UI_BLACK            = $F0
UI_DARK_GREY        = $F1
UI_GREY             = $F2
UI_LIGHT_GREY       = $F3
UI_WHITE            = $F4
UI_RED              = $F5
UI_HILITE           = $F6
UI_SPARE            = $F7

TITLEBAR_COL        = UI_GREY

; --- Toolbar (right side, 24px wide) ---
TOOLBOX_W           = 24
TOOLBOX_X           = SCREEN_W - TOOLBOX_W      ; 296
TOOLBOX_BG          = UI_DARK_GREY      ; dark grey panel behind the buttons
BTN_FACE            = UI_GREY           ; button face (grey)
BTN_LIGHT           = UI_WHITE          ; bevel highlight (white) - top/left
BTN_DARK            = UI_BLACK          ; bevel shadow (black)   - bottom/right
ICON_COL            = UI_BLACK          ; icon colour (black)

; --- Brush bank at the top of the toolbar (visual only for now) ---
BRUSH_BANK_X       = TOOLBOX_X
BRUSH_BANK_Y       = TITLEBAR_H
BRUSH_BANK_W       = TOOLBOX_W
BRUSH_BANK_H       = 16

; --- Tool button grid (2 columns x 8 rows, 12x10 buttons) ---
TOOL_CELL_W         = 12
TOOL_CELL_H         = 10
TOOL_COL0_X         = TOOLBOX_X                 ; 296
TOOL_COL1_X         = TOOLBOX_X + TOOL_CELL_W   ; 308
TOOL_ROW0_Y         = TITLEBAR_H + BRUSH_BANK_H ; 26
TOOL_ROW_PITCH      = TOOL_CELL_H              ; 10
TOOL_ROWS           = 8
TOOL_COUNT          = 16
TOOLS_BOTTOM        = TOOL_ROW0_Y + TOOL_ROWS * TOOL_ROW_PITCH   ; 106

; icon = button interior (12x10 minus the 1px bevel on each edge -> 10x8 at +1,+1)
ICON_W              = 10
ICON_H              = 8

; --- Canvas (page) : everything left of the toolbar ---
CANVAS_X0           = 0
CANVAS_Y0           = TITLEBAR_H
CANVAS_X1           = TOOLBOX_X - 1             ; 295
CANVAS_Y1           = SCREEN_H - 1              ; 199
CANVAS_BG           = 0                 ; black page

; --- Action row below tools: UNDO / CLR ---
ACTION_ROW_Y        = TOOLS_BOTTOM
ACTION_BUTTON_W     = TOOL_CELL_W
ACTION_BUTTON_H     = TOOL_CELL_H
ACTION_UNDO_X       = TOOL_COL0_X
ACTION_CLR_X        = TOOL_COL1_X
ACTION_BOTTOM       = ACTION_ROW_Y + ACTION_BUTTON_H

; --- FG/BG colour indicator: 24x10 block, BG outside with centred FG swatch ---
COLIND_BG_X         = TOOLBOX_X
COLIND_BG_Y         = ACTION_BOTTOM
COLIND_BG_W         = TOOLBOX_W
COLIND_BG_H         = 10
COLIND_FG_W         = 12
COLIND_FG_H         = 6
COLIND_FG_X         = TOOLBOX_X + 6
COLIND_FG_Y         = COLIND_BG_Y + 2

; --- Palette swatches (64 colours, 4 cols x 16 rows) ---
PAL_X               = TOOLBOX_X
PAL_Y               = COLIND_BG_Y + COLIND_BG_H
PAL_COLS            = 4
PAL_ROWS            = 16
PAL_SW_W            = 6
PAL_SW_H            = 4
PAL_COUNT           = 64
PAL_NAV_Y           = PAL_Y + PAL_ROWS * PAL_SW_H
PAL_NAV_H           = 10
PAL_PREV_X          = TOOLBOX_X
PAL_NEXT_X          = TOOLBOX_X + 12
PAL_NAV_W           = 12
