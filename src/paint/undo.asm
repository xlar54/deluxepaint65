;=======================================================================================
; paint/undo.asm - one-level canvas undo buffer.
;
; DPaint's UNDO reverses the latest painting action, including UNDO itself. We keep a
; full-page backup in Attic RAM and swap it with the visible page through the existing
; $50000 scratch/snapshot page when the UNDO button is pressed.
;=======================================================================================

;---------------------------------------------------------------------------------------
; undo_capture - save the current visible framebuffer as the undo target.
; Called immediately before a canvas-changing operation.
;---------------------------------------------------------------------------------------
undo_capture:
        lda mag_on
        bne _uc_done             ; magnify sessions are captured when the session starts

        lda #<CHAR_DATA
        sta cv_copy_src
        lda #>CHAR_DATA
        sta cv_copy_src+1
        lda #`CHAR_DATA
        sta cv_copy_src+2
        lda #0
        sta cv_copy_src_mb

        lda #<ATTIC_UNDO_ADDR
        sta cv_copy_dst
        lda #>ATTIC_UNDO_ADDR
        sta cv_copy_dst+1
        lda #ATTIC_UNDO_BANK
        sta cv_copy_dst+2
        lda #ATTIC_UNDO_MB
        sta cv_copy_dst_mb

        jsr canvas_copy_page
        lda #1
        sta undo_valid
_uc_done:
        rts

;---------------------------------------------------------------------------------------
; undo_perform - swap visible framebuffer with the undo page.
; Uses SNAPSHOT_BASE ($50000) as a temporary, so any active magnify/pick mode is first
; closed/cancelled to release that page.
;---------------------------------------------------------------------------------------
undo_perform:
        lda undo_valid
        beq _up_done

        lda mag_on
        ora mag_pick
        beq _up_swap
        jsr mag_leave

_up_swap:
        jsr tool_clear_edit_state

        ; current visible page -> temp
        lda #<CHAR_DATA
        sta cv_copy_src
        lda #>CHAR_DATA
        sta cv_copy_src+1
        lda #`CHAR_DATA
        sta cv_copy_src+2
        lda #0
        sta cv_copy_src_mb
        lda #<SNAPSHOT_BASE
        sta cv_copy_dst
        lda #>SNAPSHOT_BASE
        sta cv_copy_dst+1
        lda #`SNAPSHOT_BASE
        sta cv_copy_dst+2
        lda #0
        sta cv_copy_dst_mb
        jsr canvas_copy_page

        ; undo page -> current visible page
        lda #<ATTIC_UNDO_ADDR
        sta cv_copy_src
        lda #>ATTIC_UNDO_ADDR
        sta cv_copy_src+1
        lda #ATTIC_UNDO_BANK
        sta cv_copy_src+2
        lda #ATTIC_UNDO_MB
        sta cv_copy_src_mb
        lda #<CHAR_DATA
        sta cv_copy_dst
        lda #>CHAR_DATA
        sta cv_copy_dst+1
        lda #`CHAR_DATA
        sta cv_copy_dst+2
        lda #0
        sta cv_copy_dst_mb
        jsr canvas_copy_page

        ; temp -> undo page, making the next UNDO a redo
        lda #<SNAPSHOT_BASE
        sta cv_copy_src
        lda #>SNAPSHOT_BASE
        sta cv_copy_src+1
        lda #`SNAPSHOT_BASE
        sta cv_copy_src+2
        lda #0
        sta cv_copy_src_mb
        lda #<ATTIC_UNDO_ADDR
        sta cv_copy_dst
        lda #>ATTIC_UNDO_ADDR
        sta cv_copy_dst+1
        lda #ATTIC_UNDO_BANK
        sta cv_copy_dst+2
        lda #ATTIC_UNDO_MB
        sta cv_copy_dst_mb
        jsr canvas_copy_page

        jsr ui_draw              ; restore chrome/state after the full-page swap
_up_done:
        rts

undo_valid: .byte 0
