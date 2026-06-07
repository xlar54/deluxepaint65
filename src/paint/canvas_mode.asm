;=======================================================================================
; paint/canvas_mode.asm - Canvas mode descriptor + pluggable pixel-backend seam.
;
; WHY: DeluxePaint IV supports several screen formats (Lo-Res 320x200, Med-Res
; 640x200, Hi-Res 640x400 - manual p.217-219). On the MEGA65 those map to
; different storage models (8bpp FCM vs 4bpp/NCM packed). To add them later
; without editing every consumer, the paint layer talks to the canvas through a
; small "mode descriptor" (the cv_* vars below) and a set of canvas_* seam
; routines, instead of hard-coding 320/200/CHAR_DATA and calling the FCM
; primitives by name.
;
; M1 = 320x200 8bpp FCM only. The descriptor's backend vectors point at the
; fcm8_* resident shims, which (mostly) forward to the existing FCM routines.
;
; DISPATCH MODEL (limited paint-layer dispatch, NOT zero-cost): only the
; paint-layer entry points (canvas_plot/get_pixel/hline/clear_page/copy_page)
; jmp through the vectors -- one indirect jump per paint-layer call, never per
; pixel. The shared hot primitives (draw_line/draw_rect/draw_circle/floodfill)
; keep calling FCM plot_pixel/fill_hline DIRECTLY in M1. When a non-FCM backend
; lands (M3), those primitives get parameterised onto cv_vec_* then.
;
; RESIDENT-ONLY RULE: every cv_vec_* target is a resident bank-0 routine. A
; future overlay/Attic backend is reached via a resident fcm8_*-style shim that
; the vector points at -- the vector never points into $A000 or the Attic.
;=======================================================================================

;---------------------------------------------------------------------------------------
; Lo-Res FCM8 mode template (M1 default) - single source of truth for the
; compile-time geometry that layout.asm / mouse.asm derive from.
;---------------------------------------------------------------------------------------
CVM_LORES_W          = 320
CVM_LORES_H          = 200
CVM_LORES_BPP        = 8
CVM_LORES_COLUMNS    = 40              ; FCM char columns (backend-specific)
CVM_LORES_BASE       = CHAR_DATA       ; $40000 framebuffer base (the one literal)
CVM_LORES_PAGEBYTES  = 64000           ; 320*200*1

; M1 clear/copy are single-DMA (count is 16-bit). Guard against a template page
; that would silently overflow one DMA job; >64KB modes need split DMA (M2/M3).
        .cerror CVM_LORES_PAGEBYTES > 65535, "fcm8 clear/copy is single-DMA (<64KB); a >64KB page needs split DMA"

;---------------------------------------------------------------------------------------
; Active-mode descriptor (the "canvas mode descriptor"). Statically initialised
; to Lo-Res so it is valid even before canvas_mode_init runs; canvas_mode_init
; reloads it (the canonical setter, and the hook future modes parallel).
; cv_base / cv_page_bytes / cv_copy_* are 24-bit (lo, mid, bank).
;---------------------------------------------------------------------------------------
cv_width:       .word CVM_LORES_W
cv_height:      .word CVM_LORES_H
cv_bpp:         .byte CVM_LORES_BPP
cv_columns:     .byte CVM_LORES_COLUMNS
cv_base:        .byte <CVM_LORES_BASE, >CVM_LORES_BASE, `CVM_LORES_BASE
cv_page_bytes:  .byte <CVM_LORES_PAGEBYTES, >CVM_LORES_PAGEBYTES, `CVM_LORES_PAGEBYTES
cv_copy_src:    .byte 0, 0, 0          ; 24-bit source base for canvas_copy_page
cv_copy_dst:    .byte 0, 0, 0          ; 24-bit dest base for canvas_copy_page
cv_copy_src_mb: .byte 0                ; DMA source megabyte option (0=chip/normal RAM)
cv_copy_dst_mb: .byte 0                ; DMA dest megabyte option

cv_vec_plot:    .word fcm8_plot
cv_vec_get:     .word fcm8_get_pixel
cv_vec_hline:   .word fcm8_hline
cv_vec_clearpg: .word fcm8_clear_page
cv_vec_copypg:  .word fcm8_copy_page

;---------------------------------------------------------------------------------------
; canvas_mode_init - load the active descriptor from the Lo-Res FCM8 template.
; Called once at boot; future mode switches call a sibling (canvas_mode_init_*).
;---------------------------------------------------------------------------------------
canvas_mode_init:
        lda #<CVM_LORES_W
        sta cv_width
        lda #>CVM_LORES_W
        sta cv_width+1
        lda #<CVM_LORES_H
        sta cv_height
        lda #>CVM_LORES_H
        sta cv_height+1
        lda #CVM_LORES_BPP
        sta cv_bpp
        lda #CVM_LORES_COLUMNS
        sta cv_columns

        lda #<CVM_LORES_BASE
        sta cv_base
        lda #>CVM_LORES_BASE
        sta cv_base+1
        lda #`CVM_LORES_BASE
        sta cv_base+2

        lda #<CVM_LORES_PAGEBYTES
        sta cv_page_bytes
        lda #>CVM_LORES_PAGEBYTES
        sta cv_page_bytes+1
        lda #`CVM_LORES_PAGEBYTES
        sta cv_page_bytes+2

        lda #<fcm8_plot
        sta cv_vec_plot
        lda #>fcm8_plot
        sta cv_vec_plot+1
        lda #<fcm8_get_pixel
        sta cv_vec_get
        lda #>fcm8_get_pixel
        sta cv_vec_get+1
        lda #<fcm8_hline
        sta cv_vec_hline
        lda #>fcm8_hline
        sta cv_vec_hline+1
        lda #<fcm8_clear_page
        sta cv_vec_clearpg
        lda #>fcm8_clear_page
        sta cv_vec_clearpg+1
        lda #<fcm8_copy_page
        sta cv_vec_copypg
        lda #>fcm8_copy_page
        sta cv_vec_copypg+1
        rts

;=======================================================================================
; Paint-layer seam (limited dispatch). Inputs match the underlying shims.
;=======================================================================================

; in: plot_x (16), plot_y (8), plot_col (8)
canvas_plot:
        jmp (cv_vec_plot)

; in: plot_x (16), plot_y (8) -> A = colour
canvas_get_pixel:
        jmp (cv_vec_get)

; in: line_x0/line_x1 (16), line_y0 (8), line_col (8)  [horizontal span]
canvas_hline:
        jmp (cv_vec_hline)

; in: A = colour. Clears the ENTIRE framebuffer page (does NOT preserve chrome).
canvas_clear_page:
        jmp (cv_vec_clearpg)

; in: cv_copy_src / cv_copy_dst (24-bit each)
canvas_copy_page:
        jmp (cv_vec_copypg)

;=======================================================================================
; fcm8_* backend shims (the cv_vec_* targets; resident). Named to match the
; contract so the M2/M3 split is a clean swap even though most just forward.
;=======================================================================================

fcm8_plot:
        jmp plot_pixel

fcm8_get_pixel:
        jmp get_pixel

; fill_hline (= gradfill.asm _gf_dispatch) tail-calls draw_line when gf_mode=0,
; and draw_line reads BOTH line_y0 and line_y1 -- so force a horizontal span.
fcm8_hline:
        lda line_y0
        sta line_y1
        jmp fill_hline

;---------------------------------------------------------------------------------------
; fcm8_clear_page - descriptor-aware DMA fill of cv_page_bytes at cv_base to A.
; Self-modifies the inline DMA list from the descriptor (count + dest addr/bank)
; so it stays correct when a future mode changes cv_base/cv_page_bytes.
; M1: single DMA job, <64KB (guarded by the .cerror above on the template).
; Byte order mirrors clear_bitmap's list: count, src(2)=fillval, srcbank,
; dest(2), destbank, cmdhi, modulo (MB=0 via the $80/$81 option bytes).
;---------------------------------------------------------------------------------------
fcm8_clear_page:
        sta _fcp_fillval                ; A = fill colour -> source-addr low byte
        lda cv_page_bytes
        sta _fcp_count
        lda cv_page_bytes+1
        sta _fcp_count+1
        lda cv_base
        sta _fcp_dstaddr
        lda cv_base+1
        sta _fcp_dstaddr+1
        lda cv_base+2
        sta _fcp_dstbank

        lda #$00
        sta $D707                       ; trigger inline DMA
        .byte $80, $00                  ; source megabyte = 0
        .byte $81, $00                  ; dest   megabyte = 0
        .byte $00                       ; end of option list
        .byte $03                       ; command = FILL
_fcp_count:
        .word 0                         ; count (self-modified)
_fcp_fillval:
        .byte $00, $00                  ; fill value (lo used), src addr hi
        .byte $00                       ; source bank
_fcp_dstaddr:
        .word $0000                     ; dest address (self-modified)
_fcp_dstbank:
        .byte $00                       ; dest bank (self-modified)
        .byte $00                       ; command high byte
        .word $0000                     ; modulo
        rts

;---------------------------------------------------------------------------------------
; fcm8_copy_page - descriptor-aware DMA copy of cv_page_bytes from cv_copy_src
; to cv_copy_dst (24-bit bases). Self-modifies the inline DMA list.
; M1: single DMA job, <64KB (guarded by the .cerror above). M2/M3 (128KB pages)
; replace this with split DMA like clear_bitmap's 80-col path.
;---------------------------------------------------------------------------------------
fcm8_copy_page:
        lda cv_page_bytes
        sta _fcc_count
        lda cv_page_bytes+1
        sta _fcc_count+1
        lda cv_copy_src
        sta _fcc_srcaddr
        lda cv_copy_src+1
        sta _fcc_srcaddr+1
        lda cv_copy_src+2
        sta _fcc_srcbank
        lda cv_copy_dst
        sta _fcc_dstaddr
        lda cv_copy_dst+1
        sta _fcc_dstaddr+1
        lda cv_copy_dst+2
        sta _fcc_dstbank
        lda cv_copy_src_mb
        sta _fcc_srcmb
        lda cv_copy_dst_mb
        sta _fcc_dstmb

        lda #$00
        sta $D707                       ; trigger inline DMA
        .byte $80
_fcc_srcmb:
        .byte $00                       ; source megabyte (self-modified)
        .byte $81
_fcc_dstmb:
        .byte $00                       ; dest megabyte (self-modified)
        .byte $00                       ; end of option list
        .byte $00                       ; command = COPY
_fcc_count:
        .word 0                         ; count (self-modified)
_fcc_srcaddr:
        .word $0000                     ; source address (self-modified)
_fcc_srcbank:
        .byte $00                       ; source bank (self-modified)
_fcc_dstaddr:
        .word $0000                     ; dest address (self-modified)
_fcc_dstbank:
        .byte $00                       ; dest bank (self-modified)
        .byte $00                       ; command high byte
        .word $0000                     ; modulo
        lda #0
        sta cv_copy_src_mb              ; normal framebuffer/snapshot copies are the default
        sta cv_copy_dst_mb
        rts
