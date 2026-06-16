;=======================================================================================
; Import/Export IFF Picture requester/worker.
;
; Writes and reads a MEGA65 LOADIFF-compatible 320x200x8 IFF-ILBM file:
;   FORM ILBM
;     BMHD 320x200, 8 planes, ByteRun1
;     CMAP 256 RGB entries from VIC-IV palette RAM
;     BODY planar rows, literal ByteRun1 packets
;
; This overlay is 8KB: it owns $A000-$BFFF while active.
;=======================================================================================

        .cpu "45gs02"
        .include "../../target/main.lbl"

        * = OVR_WINDOW_ADDR

IFF_DLG_X          = 46
IFF_DLG_Y          = 58
IFF_W          = 228
IFF_H          = 94

IFF_LABEL_X    = IFF_DLG_X + 14
IFF_FIELD_X    = IFF_DLG_X + 72
IFF_FIELD_W    = 118            ; ~10% shorter so the ".iff" suffix isn't clipped
IFF_FIELD_H    = 10
IFF_FILE_Y     = IFF_DLG_Y + 30
IFF_DRIVE_X    = IFF_DLG_X + 72
IFF_DRIVE_Y    = IFF_DLG_Y + 47
IFF_DBTN_W     = 24
IFF_DBTN_H     = 12
IFF_STATUS_X   = IFF_DLG_X + 14
IFF_STATUS_Y   = IFF_DLG_Y + 64
IFF_STATUS_W   = 198
IFF_STATUS_H   = 10
IFF_ACTION_X   = IFF_DLG_X + 14
IFF_ACTION_Y   = IFF_DLG_Y + 78
IFF_ACTION_W   = 58
IFF_ACTION_H   = 12
IFF_CANCEL_X   = IFF_DLG_X + 154
IFF_CANCEL_Y   = IFF_ACTION_Y
IFF_CANCEL_W   = 58
IFF_CANCEL_H   = 12

; Literal ByteRun1 packet per 40-byte plane row: control 39 then 40 bytes.
IFF_BODY_SIZE0 = $40           ; 41 * 8 * 200 = $00010040
IFF_BODY_SIZE1 = $00
IFF_BODY_SIZE2 = $01
IFF_BODY_SIZE3 = $00
IFF_FORM_SIZE0 = $70           ; 4 + BMHD chunk + CMAP chunk + BODY chunk = $00010370
IFF_FORM_SIZE1 = $03
IFF_FORM_SIZE2 = $01
IFF_FORM_SIZE3 = $00

IFF_TEXT .macro str, x, y
        lda #<\str
        sta $FA
        lda #>\str
        sta $FB
        lda #<(\x)
        sta modal_text_x
        lda #>(\x)
        sta modal_text_x+1
        lda #\y
        sta modal_text_y
        lda #0
        sta modal_text_col
        jsr modal_draw_text_zp
.endmacro

IFF_RECT .macro x, y, w, h, col
        lda #<(\x)
        sta modal_x
        lda #>(\x)
        sta modal_x+1
        lda #\y
        sta modal_y
        lda #<(\w)
        sta modal_w
        lda #>(\w)
        sta modal_w+1
        lda #\h
        sta modal_h
        lda #\col
        sta modal_col
        jsr modal_rect
.endmacro

IFF_BOX .macro x, y, w, h, face
        lda #<(\x)
        sta modal_x
        lda #>(\x)
        sta modal_x+1
        lda #\y
        sta modal_y
        lda #<(\w)
        sta modal_w
        lda #>(\w)
        sta modal_w+1
        lda #\h
        sta modal_h
        lda #\face
        sta modal_face_col
        lda #BTN_LIGHT
        sta modal_light_col
        lda #0
        sta modal_dark_col
        jsr modal_bevel_box
.endmacro

IFF_HIT .macro x, y, w, h
        lda #<(\x)
        sta iff_hit_x
        lda #>(\x)
        sta iff_hit_x+1
        lda #\y
        sta iff_hit_y
        lda #<(\w)
        sta iff_hit_w
        lda #>(\w)
        sta iff_hit_w+1
        lda #\h
        sta iff_hit_h
        jsr iff_hit_box
.endmacro

IFF_PUT .macro value
        lda #\value
        jsr iff_emit_byte
.endmacro

;---------------------------------------------------------------------------------------
; Entry
;---------------------------------------------------------------------------------------
ovr_iff_main:
        lda #0
        sta clip_enable
        sta file_req_result
        sta iff_confirm
        ; Load mode starts with an empty filename (the user types/picks what to
        ; import); Save mode keeps the current name as the export default.
        lda file_req_mode
        cmp #FILE_REQ_MODE_LOAD
        bne _oim_keepname
        lda #0
        sta file_name_len
        sta file_name_buf
_oim_keepname:
        jsr iff_status_default
        jsr iff_set_outer
        jsr modal_save_under
        jsr iff_draw_dialog

iff_loop:
        jsr mouse_poll
        jsr pointer_position
        jsr wait_raster

        lda KEY_ASCII
        beq iff_mouse
        sta iff_key
        lda #0
        sta KEY_ASCII
        lda iff_key
        cmp #$1B                ; ESC
        beq iff_close_key
        cmp #$0D                ; RETURN
        beq iff_accept_key
        cmp #$14                ; DEL
        beq iff_backspace
        cmp #$08                ; backspace on some keyboards
        beq iff_backspace
        jsr iff_add_key
        jsr iff_status_default
        jsr iff_draw_status
        bra iff_mouse
iff_accept_key:
        bra iff_accept
iff_close_key:
        bra iff_close

iff_backspace:
        lda file_name_len
        beq iff_mouse
        dec file_name_len
        ldx file_name_len
        lda #0
        sta file_name_buf,x
        jsr iff_draw_name_field
        jsr iff_status_default
        jsr iff_draw_status
        bra iff_mouse

iff_mouse:
        lda mouse_left_click
        beq iff_loop

        #IFF_HIT IFF_ACTION_X, IFF_ACTION_Y, IFF_ACTION_W, IFF_ACTION_H
        bcs iff_accept
        #IFF_HIT IFF_CANCEL_X, IFF_CANCEL_Y, IFF_CANCEL_W, IFF_CANCEL_H
        bcs iff_close

        jsr iff_hit_drives
        bcc iff_loop
        sta file_req_drive
        jsr iff_draw_drive_panel
        bra iff_loop

iff_accept:
        lda file_name_len
        bne iff_accept_named
        jsr iff_status_need_name
        jsr iff_draw_status
        bra iff_loop

iff_accept_named:
        jsr iff_close_restore
        jmp iff_execute_request

iff_close:
        jsr iff_close_restore
        rts

iff_close_restore:
        jsr iff_set_outer
        jsr modal_restore_under
        jmp modal_wait_left_release

iff_execute_request:
        lda #FILE_REQ_RESULT_ERROR
        sta file_req_result
        lda file_req_mode
        cmp #FILE_REQ_MODE_LOAD
        beq iff_execute_import
        jsr picture_export_iff
        bcs iff_exec_done
        lda #FILE_REQ_RESULT_OK
        sta file_req_result
iff_exec_done:
        rts
iff_execute_import:
        jsr picture_import_iff
        bcs iff_exec_done
        lda #FILE_REQ_RESULT_OK
        sta file_req_result
        rts

;---------------------------------------------------------------------------------------
; Drawing
;---------------------------------------------------------------------------------------
iff_set_outer:
        lda #<IFF_DLG_X
        sta modal_x
        lda #>IFF_DLG_X
        sta modal_x+1
        lda #IFF_DLG_Y
        sta modal_y
        lda #<IFF_W
        sta modal_w
        lda #>IFF_W
        sta modal_w+1
        lda #IFF_H
        sta modal_h
        rts

iff_draw_dialog:
        jsr iff_set_outer
        lda #BTN_FACE
        sta modal_face_col
        lda #BTN_LIGHT
        sta modal_light_col
        lda #0
        sta modal_dark_col
        jsr modal_bevel_box

        jsr iff_draw_title
        #IFF_TEXT iff_file, IFF_LABEL_X, IFF_FILE_Y + 1
        jsr iff_draw_name_field
        jsr iff_draw_drive_panel
        jsr iff_draw_status
        jsr iff_draw_buttons
        rts

iff_draw_name_field:
        #IFF_BOX IFF_FIELD_X, IFF_FILE_Y, IFF_FIELD_W, IFF_FIELD_H, 3
        #IFF_TEXT file_name_buf, IFF_FIELD_X + 4, IFF_FILE_Y + 1
        #IFF_TEXT iff_ext, IFF_FIELD_X + IFF_FIELD_W + 4, IFF_FILE_Y + 1
        rts

iff_draw_title:
        jsr iff_title_ptr
        sta $FA
        stx $FB
        lda #<(IFF_DLG_X + 12)
        sta modal_text_x
        lda #>(IFF_DLG_X + 12)
        sta modal_text_x+1
        lda #IFF_DLG_Y + 8
        sta modal_text_y
        lda #0
        sta modal_text_col
        jmp modal_draw_text_zp

iff_draw_drive_panel:
        #IFF_TEXT iff_drive_label, IFF_LABEL_X, IFF_DRIVE_Y + 2
        jsr iff_drive_box_8
        jsr iff_drive_box_9
        jsr iff_drive_box_10
        jsr iff_drive_box_11
        #IFF_TEXT iff_drive8, IFF_DRIVE_X + 9, IFF_DRIVE_Y + 2
        #IFF_TEXT iff_drive9, IFF_DRIVE_X + 35, IFF_DRIVE_Y + 2
        #IFF_TEXT iff_drive10, IFF_DRIVE_X + 7, IFF_DRIVE_Y + 18
        #IFF_TEXT iff_drive11, IFF_DRIVE_X + 33, IFF_DRIVE_Y + 18
        rts

iff_drive_box_8:
        jsr iff_drive_face_8
        sta modal_face_col
        lda #<IFF_DRIVE_X
        sta modal_x
        lda #>IFF_DRIVE_X
        sta modal_x+1
        lda #IFF_DRIVE_Y
        bra iff_drive_box_common

; 64tass cheap locals get awkward with repeated tiny branches, so these four
; boxes use explicit helpers.
iff_drive_face_8:
        lda file_req_drive
        cmp #8
        bne iff_face_normal
        lda #3
        rts
iff_drive_face_9:
        lda file_req_drive
        cmp #9
        bne iff_face_normal
        lda #3
        rts
iff_drive_face_10:
        lda file_req_drive
        cmp #10
        bne iff_face_normal
        lda #3
        rts
iff_drive_face_11:
        lda file_req_drive
        cmp #11
        bne iff_face_normal
        lda #3
        rts
iff_face_normal:
        lda #2
        rts

iff_drive_box_9:
        jsr iff_drive_face_9
        sta modal_face_col
        lda #<(IFF_DRIVE_X + 26)
        sta modal_x
        lda #>(IFF_DRIVE_X + 26)
        sta modal_x+1
        lda #IFF_DRIVE_Y
        bra iff_drive_box_common
iff_drive_box_10:
        jsr iff_drive_face_10
        sta modal_face_col
        lda #<IFF_DRIVE_X
        sta modal_x
        lda #>IFF_DRIVE_X
        sta modal_x+1
        lda #IFF_DRIVE_Y + 16
        bra iff_drive_box_common
iff_drive_box_11:
        jsr iff_drive_face_11
        sta modal_face_col
        lda #<(IFF_DRIVE_X + 26)
        sta modal_x
        lda #>(IFF_DRIVE_X + 26)
        sta modal_x+1
        lda #IFF_DRIVE_Y + 16
iff_drive_box_common:
        sta modal_y
        lda #<IFF_DBTN_W
        sta modal_w
        lda #>IFF_DBTN_W
        sta modal_w+1
        lda #IFF_DBTN_H
        sta modal_h
        lda #BTN_LIGHT
        sta modal_light_col
        lda #0
        sta modal_dark_col
        jmp modal_bevel_box

iff_draw_status:
        #IFF_RECT IFF_STATUS_X, IFF_STATUS_Y, IFF_STATUS_W, IFF_STATUS_H, BTN_FACE
        lda iff_status_lo
        sta $FA
        lda iff_status_hi
        sta $FB
        lda #<(IFF_STATUS_X + 2)
        sta modal_text_x
        lda #>(IFF_STATUS_X + 2)
        sta modal_text_x+1
        lda #IFF_STATUS_Y + 1
        sta modal_text_y
        lda #0
        sta modal_text_col
        jmp modal_draw_text_zp

iff_draw_buttons:
        #IFF_BOX IFF_ACTION_X, IFF_ACTION_Y, IFF_ACTION_W, IFF_ACTION_H, 2
        jsr iff_draw_action_text
        #IFF_BOX IFF_CANCEL_X, IFF_CANCEL_Y, IFF_CANCEL_W, IFF_CANCEL_H, 2
        #IFF_TEXT iff_cancel, IFF_CANCEL_X + 5, IFF_CANCEL_Y + 2
        rts

iff_draw_action_text:
        jsr iff_action_ptr
        sta $FA
        stx $FB
        lda #<(IFF_ACTION_X + 6)
        sta modal_text_x
        lda #>(IFF_ACTION_X + 6)
        sta modal_text_x+1
        lda #IFF_ACTION_Y + 2
        sta modal_text_y
        lda #0
        sta modal_text_col
        jmp modal_draw_text_zp

iff_add_key:
        jsr iff_normalize_key
        sta iff_key_norm
        cmp #$20
        bcc iff_add_done
        cmp #$7F
        bcs iff_add_done
        cmp #'.'
        beq iff_add_done
        cmp #','
        beq iff_add_done
        cmp #':'
        beq iff_add_done
        lda file_name_len
        cmp #FILE_NAME_MAX
        bcs iff_add_done
        tax
        lda iff_key_norm
        sta file_name_buf,x
        inx
        stx file_name_len
        lda #0
        sta file_name_buf,x
        jsr iff_draw_name_field
iff_add_done:
        rts

iff_normalize_key:
        lda iff_key
        cmp #$C1
        bcc iff_normalize_ascii
        cmp #$DB
        bcs iff_normalize_ascii
        and #$7F
        rts
iff_normalize_ascii:
        cmp #$61
        bcc iff_normalize_done
        cmp #$7B
        bcs iff_normalize_done
        sec
        sbc #$20
iff_normalize_done:
        rts

iff_status_default:
        lda file_req_mode
        cmp #FILE_REQ_MODE_LOAD
        beq iff_status_import_ptr
        lda #<iff_status_export
        sta iff_status_lo
        lda #>iff_status_export
        sta iff_status_hi
        rts
iff_status_import_ptr:
        lda #<iff_status_import_msg
        sta iff_status_lo
        lda #>iff_status_import_msg
        sta iff_status_hi
        rts

iff_title_ptr:
        lda file_req_mode
        cmp #FILE_REQ_MODE_LOAD
        beq iff_title_import_ptr
        lda #<iff_title_export
        ldx #>iff_title_export
        rts
iff_title_import_ptr:
        lda #<iff_title_import
        ldx #>iff_title_import
        rts

iff_action_ptr:
        lda file_req_mode
        cmp #FILE_REQ_MODE_LOAD
        beq iff_action_import_ptr
        lda #<iff_export
        ldx #>iff_export
        rts
iff_action_import_ptr:
        lda #<iff_import
        ldx #>iff_import
        rts

iff_status_need_name:
        lda #<iff_status_name
        sta iff_status_lo
        lda #>iff_status_name
        sta iff_status_hi
        rts

;---------------------------------------------------------------------------------------
; Hit tests
;---------------------------------------------------------------------------------------
iff_hit_drives:
        #IFF_HIT IFF_DRIVE_X, IFF_DRIVE_Y, IFF_DBTN_W, IFF_DBTN_H
        bcc iff_hit_drive9
        lda #8
        sec
        rts
iff_hit_drive9:
        #IFF_HIT IFF_DRIVE_X + 26, IFF_DRIVE_Y, IFF_DBTN_W, IFF_DBTN_H
        bcc iff_hit_drive10
        lda #9
        sec
        rts
iff_hit_drive10:
        #IFF_HIT IFF_DRIVE_X, IFF_DRIVE_Y + 16, IFF_DBTN_W, IFF_DBTN_H
        bcc iff_hit_drive11
        lda #10
        sec
        rts
iff_hit_drive11:
        #IFF_HIT IFF_DRIVE_X + 26, IFF_DRIVE_Y + 16, IFF_DBTN_W, IFF_DBTN_H
        bcc iff_hit_drive_no
        lda #11
        sec
        rts
iff_hit_drive_no:
        clc
        rts

iff_hit_box:
        lda mouse_x
        sec
        sbc iff_hit_x
        sta iff_hit_dx
        lda mouse_x+1
        sbc iff_hit_x+1
        bcc iff_hit_no
        sta iff_hit_dx+1

        lda iff_hit_dx+1
        cmp iff_hit_w+1
        bcc iff_hit_ycheck
        bne iff_hit_no
        lda iff_hit_dx
        cmp iff_hit_w
        bcs iff_hit_no
iff_hit_ycheck:
        lda mouse_y
        cmp iff_hit_y
        bcc iff_hit_no
        sec
        sbc iff_hit_y
        cmp iff_hit_h
        bcs iff_hit_no
        sec
        rts
iff_hit_no:
        clc
        rts

;---------------------------------------------------------------------------------------
; IFF export
;---------------------------------------------------------------------------------------
picture_export_iff:
        lda #1
        sta file_save_status
        lda file_name_len
        beq iff_export_fail

        cli
        jsr iff_build_write_name
        jsr iff_open_write
        bcs iff_export_fail_sei
        jsr iff_write_file
        jsr iff_close_write
        lda file_save_status
        bne iff_export_fail_sei

        sei
        lda #0
        sta file_save_status
        clc
        rts

iff_export_fail_sei:
        sei
iff_export_fail:
        lda #1
        sta file_save_status
        sec
        rts

iff_write_file:
        jsr iff_write_form
        jsr iff_write_bmhd
        jsr iff_write_cmap
        jmp iff_write_body

iff_write_form:
        #IFF_PUT $46             ; ASCII "FORM" (do not use PETSCII char literals)
        #IFF_PUT $4F
        #IFF_PUT $52
        #IFF_PUT $4D
        #IFF_PUT IFF_FORM_SIZE3
        #IFF_PUT IFF_FORM_SIZE2
        #IFF_PUT IFF_FORM_SIZE1
        #IFF_PUT IFF_FORM_SIZE0
        #IFF_PUT $49             ; ASCII "ILBM"
        #IFF_PUT $4C
        #IFF_PUT $42
        #IFF_PUT $4D
        rts

iff_write_bmhd:
        #IFF_PUT $42             ; ASCII "BMHD"
        #IFF_PUT $4D
        #IFF_PUT $48
        #IFF_PUT $44
        #IFF_PUT 0
        #IFF_PUT 0
        #IFF_PUT 0
        #IFF_PUT 20
        #IFF_PUT >SCREEN_W       ; w = 320
        #IFF_PUT <SCREEN_W
        #IFF_PUT 0               ; h = 200
        #IFF_PUT SCREEN_H
        #IFF_PUT 0               ; x = 0
        #IFF_PUT 0
        #IFF_PUT 0               ; y = 0
        #IFF_PUT 0
        #IFF_PUT 8               ; nPlanes
        #IFF_PUT 0               ; masking
        #IFF_PUT 1               ; compression = ByteRun1
        #IFF_PUT 0               ; pad1
        #IFF_PUT 0               ; transparentColor
        #IFF_PUT 0
        #IFF_PUT 10              ; xAspect/yAspect: square-ish pixels
        #IFF_PUT 10
        #IFF_PUT >SCREEN_W       ; pageWidth
        #IFF_PUT <SCREEN_W
        #IFF_PUT 0               ; pageHeight
        #IFF_PUT SCREEN_H
        rts

iff_write_cmap:
        #IFF_PUT $43             ; ASCII "CMAP"
        #IFF_PUT $4D
        #IFF_PUT $41
        #IFF_PUT $50
        #IFF_PUT 0
        #IFF_PUT 0
        #IFF_PUT 3
        #IFF_PUT 0
        lda #0
        sta iff_pal_idx
iff_cmap_loop:
        ldx iff_pal_idx
        lda $D100,x
        jsr iff_emit_byte
        ldx iff_pal_idx
        lda $D200,x
        jsr iff_emit_byte
        ldx iff_pal_idx
        lda $D300,x
        jsr iff_emit_byte
        inc iff_pal_idx
        bne iff_cmap_loop
        rts

iff_write_body:
        #IFF_PUT $42             ; ASCII "BODY"
        #IFF_PUT $4F
        #IFF_PUT $44
        #IFF_PUT $59
        #IFF_PUT IFF_BODY_SIZE3
        #IFF_PUT IFF_BODY_SIZE2
        #IFF_PUT IFF_BODY_SIZE1
        #IFF_PUT IFF_BODY_SIZE0

        jsr iff_begin_pixel_io
        lda #0
        sta ifp_y
iff_body_row:
        lda #0
        sta iff_plane
iff_body_plane:
        ldx iff_plane
        lda iff_plane_masks,x
        sta iff_plane_mask
        lda #39                 ; ByteRun1 literal packet: copy 40 following bytes
        jsr iff_emit_byte
        lda #0
        sta iff_xbyte
iff_body_xbyte:
        jsr iff_build_plane_byte
        jsr iff_emit_byte
        inc iff_xbyte
        lda iff_xbyte
        cmp #40
        bne iff_body_xbyte
        inc iff_plane
        lda iff_plane
        cmp #8
        bne iff_body_plane
        inc ifp_y
        lda ifp_y
        cmp #SCREEN_H
        bne iff_body_row
        jmp iff_end_pixel_io

iff_build_plane_byte:
        lda #0
        sta iff_pack
        sta ifp_x+1
        lda iff_xbyte
        sta ifp_x
        asl ifp_x
        rol ifp_x+1
        asl ifp_x
        rol ifp_x+1
        asl ifp_x
        rol ifp_x+1
        lda #$80
        sta iff_bit
        lda #8
        sta iff_pix_left
iff_bpb_loop:
        php
        sei
        jsr iff_page_read
        sta iff_pixel
        plp
        lda iff_pixel
        and iff_plane_mask
        beq iff_bpb_skip
        lda iff_pack
        ora iff_bit
        sta iff_pack
iff_bpb_skip:
        inc ifp_x
        bne +
        inc ifp_x+1
+      lsr iff_bit
        dec iff_pix_left
        bne iff_bpb_loop
        lda iff_pack
        rts

;---------------------------------------------------------------------------------------
; IFF import
;---------------------------------------------------------------------------------------
picture_import_iff:
        lda #1
        sta file_load_status
        lda file_name_len
        beq iff_import_fail

        cli
        jsr iff_build_read_name
        jsr iff_open_read
        bcs iff_import_fail_sei
        jsr iff_read_file
        php
        jsr iff_close_read
        plp
        bcs iff_import_fail_sei

        sei
        lda #0
        sta file_load_status
        clc
        rts

iff_import_fail_sei:
        sei
iff_import_fail:
        lda #1
        sta file_load_status
        sec
        rts

iff_read_file:
        lda #0
        sta file_load_status
        sta iff_have_bmhd
        sta iff_import_compression
        sta iff_br_mode
        sta iff_br_count
        ldx #0                  ; identity remap until the CMAP refines it
_irf_initremap:
        txa
        sta iff_remap256,x
        inx
        bne _irf_initremap

        jsr iff_read_id
        bcs iff_rf_fail
        jsr iff_id_is_form
        bcc iff_rf_fail
        jsr iff_read_size            ; FORM length, not otherwise needed
        bcs iff_rf_fail
        jsr iff_read_id              ; FORM type
        bcs iff_rf_fail
        jsr iff_id_is_ilbm
        bcc iff_rf_fail

iff_rf_chunk:
        jsr iff_read_chunk_header
        bcs iff_rf_fail
        jsr iff_id_is_bmhd
        bcs iff_rf_bmhd
        jsr iff_id_is_cmap
        bcs iff_rf_cmap
        jsr iff_id_is_body
        bcs iff_rf_body
        jsr iff_skip_chunk
        bcs iff_rf_fail
        bra iff_rf_chunk
iff_rf_bmhd:
        jsr iff_read_bmhd
        bcs iff_rf_fail
        bra iff_rf_chunk
iff_rf_cmap:
        jsr iff_read_cmap
        bcs iff_rf_fail
        bra iff_rf_chunk
iff_rf_body:
        jsr iff_read_body
        bcs iff_rf_fail
        clc
        rts
iff_rf_fail:
        lda #1
        sta file_load_status
        sec
        rts

iff_read_chunk_header:
        jsr iff_read_id
        bcs +
        jmp iff_read_size
+      sec
        rts

iff_read_id:
        jsr iff_read_byte
        bcs _iri_fail
        sta iff_id0
        jsr iff_read_byte
        bcs _iri_fail
        sta iff_id1
        jsr iff_read_byte
        bcs _iri_fail
        sta iff_id2
        jsr iff_read_byte
        bcs _iri_fail
        sta iff_id3
        clc
        rts
_iri_fail:
        sec
        rts

iff_read_size:
        jsr iff_read_byte
        bcs _irs_fail
        sta iff_chunk_left+3
        jsr iff_read_byte
        bcs _irs_fail
        sta iff_chunk_left+2
        jsr iff_read_byte
        bcs _irs_fail
        sta iff_chunk_left+1
        jsr iff_read_byte
        bcs _irs_fail
        sta iff_chunk_left
        and #1
        sta iff_chunk_odd
        clc
        rts
_irs_fail:
        sec
        rts

iff_read_bmhd:
        jsr iff_chunk_is_20
        bcc _irb_fail
        jsr iff_read_byte
        bcs _irb_fail
        cmp #>SCREEN_W
        bne _irb_fail
        jsr iff_read_byte
        bcs _irb_fail
        cmp #<SCREEN_W
        bne _irb_fail
        jsr iff_read_byte
        bcs _irb_fail
        cmp #0
        bne _irb_fail
        jsr iff_read_byte
        bcs _irb_fail
        cmp #SCREEN_H
        bne _irb_fail

        lda #4                    ; x/y origin, ignored
        sta iff_pix_left
_irb_skip_origin:
        jsr iff_read_byte
        bcs _irb_fail
        dec iff_pix_left
        bne _irb_skip_origin

        jsr iff_read_byte          ; nPlanes
        bcs _irb_fail
        cmp #8
        bne _irb_fail
        jsr iff_read_byte          ; masking
        bcs _irb_fail
        cmp #0
        bne _irb_fail
        jsr iff_read_byte          ; compression
        bcs _irb_fail
        sta iff_import_compression
        cmp #0
        beq _irb_compress_ok
        cmp #1
        bne _irb_fail
_irb_compress_ok:
        lda #9                    ; pad, transparent, aspect, page size
        sta iff_pix_left
_irb_skip_tail:
        jsr iff_read_byte
        bcs _irb_fail
        dec iff_pix_left
        bne _irb_skip_tail
        lda #1
        sta iff_have_bmhd
        clc
        rts
_irb_fail:
        sec
        rts

iff_read_cmap:
        jsr iff_chunk_is_768
        bcc _irc_fail
        lda #0
        sta iff_pal_idx
_irc_loop:
        jsr iff_read_byte
        bcs _irc_fail
        jsr iff_cmap_to_vic
        ldx iff_pal_idx
        sta $D100,x
        jsr iff_read_byte
        bcs _irc_fail
        jsr iff_cmap_to_vic
        ldx iff_pal_idx
        sta $D200,x
        jsr iff_read_byte
        bcs _irc_fail
        jsr iff_cmap_to_vic
        ldx iff_pal_idx
        sta $D300,x
        inc iff_pal_idx
        bne _irc_loop
        jsr iff_build_ui_remap  ; nearest surviving colour for each reserved slot
        jsr restore_ui_palette  ; (must run while $F0-$F7 still hold image colours)
        clc
        rts
_irc_fail:
        sec
        rts

;---------------------------------------------------------------------------------------
; iff_build_ui_remap - three palette indices can't carry image pixels: $00 (FCM
; transparent), $FF (FCM color-RAM foreground), and $F0-$F7 (UI chrome). Build a
; 256-entry remap: identity for usable colours, and for each forbidden index the
; nearest usable colour by Manhattan distance over the 4-bit RGB channels. The
; body decoder runs every pixel through it, so e.g. an image's black background
; stored at $FF lands on a near-identical black that actually displays. Must run
; while the CMAP is still in the palette (before restore_ui_palette overwrites
; $F0-$F7).
;---------------------------------------------------------------------------------------
iff_build_ui_remap:
        ldx #0                  ; identity for every index, then fix forbidden ones
_ibur_id:
        txa
        sta iff_remap256,x
        inx
        bne _ibur_id
        ldx #0                  ; X = index under test
_ibur_scan:
        txa
        jsr iff_is_forbidden
        bcc _ibur_skip
        jsr iff_nearest_safe    ; X = forbidden index -> A = nearest safe colour
        sta iff_remap256,x
_ibur_skip:
        inx
        bne _ibur_scan
        rts

; iff_is_forbidden - C set if A is a colour index the FCM hardware / UI cannot
; use for image pixels: $00 (always transparent), $F0-$F7 (UI chrome), $FF
; (always color-RAM foreground). See graphics/fcm.asm.
iff_is_forbidden:
        cmp #$00
        beq _if_yes
        cmp #$FF
        beq _if_yes
        cmp #UI_RESERVED_FIRST
        bcc _if_no
        cmp #UI_RESERVED_REMAP
        bcc _if_yes
_if_no:
        clc
        rts
_if_yes:
        sec
        rts

; iff_nearest_safe - X = forbidden palette index (its image RGB still loaded).
; Returns A = the non-forbidden index nearest in 4-bit RGB (Manhattan). Preserves X.
iff_nearest_safe:
        lda $D100,x
        and #$0F
        sta rmp_tr
        lda $D200,x
        and #$0F
        sta rmp_tg
        lda $D300,x
        and #$0F
        sta rmp_tb
        lda #$7F
        sta rmp_best
        txa
        sta rmp_pick            ; default to self if nothing is closer
        phx
        ldy #0
_ins_c:
        tya
        jsr iff_is_forbidden
        bcs _ins_next
        lda $D100,y
        and #$0F
        sec
        sbc rmp_tr
        bcs +
        eor #$FF
        adc #1
+       sta rmp_d
        lda $D200,y
        and #$0F
        sec
        sbc rmp_tg
        bcs +
        eor #$FF
        adc #1
+       clc
        adc rmp_d
        sta rmp_d
        lda $D300,y
        and #$0F
        sec
        sbc rmp_tb
        bcs +
        eor #$FF
        adc #1
+       clc
        adc rmp_d
        cmp rmp_best
        bcs _ins_next
        sta rmp_best
        sty rmp_pick
_ins_next:
        iny
        bne _ins_c
        plx
        lda rmp_pick
        rts

; IFF CMAP stores 8-bit RGB components. VIC-IV palette bytes in this program use
; a repeated 4-bit nibble ($0->$00, $F->$FF), matching set_palette_color.
iff_cmap_to_vic:
        sta iff_tmp
        and #$F0
        sta iff_tmp2
        lda iff_tmp
        lsr
        lsr
        lsr
        lsr
        ora iff_tmp2
        rts

iff_read_body:
        lda iff_have_bmhd
        beq _irbody_fail
        lda #0
        sta iff_br_mode
        sta iff_br_count
        jsr iff_begin_pixel_io
        lda #0
        sta ifp_y
_irbody_row:
        jsr iff_clear_row
        lda #0
        sta iff_plane
_irbody_plane:
        ldx iff_plane
        lda iff_plane_masks,x
        sta iff_plane_mask
        lda #0
        sta iff_xbyte
_irbody_xbyte:
        jsr iff_next_plane_byte
        bcs _irbody_fail_endio
        jsr iff_or_plane_byte
        inc iff_xbyte
        lda iff_xbyte
        cmp #40
        bne _irbody_xbyte
        inc iff_plane
        lda iff_plane
        cmp #8
        bne _irbody_plane
        jsr iff_write_row
        inc ifp_y
        lda ifp_y
        cmp #SCREEN_H
        bne _irbody_row
        jsr iff_end_pixel_io
        clc
        rts
_irbody_fail_endio:
        jsr iff_end_pixel_io
_irbody_fail:
        sec
        rts

iff_next_plane_byte:
        lda iff_import_compression
        beq iff_read_byte
        ; fall through to ByteRun1 decoder
iff_next_brun_byte:
        lda iff_br_count
        beq _inbb_new
        lda iff_br_mode
        cmp #2
        beq _inbb_repeat
        dec iff_br_count
        jmp iff_read_byte
_inbb_repeat:
        dec iff_br_count
        lda iff_br_value
        clc
        rts
_inbb_new:
        jsr iff_read_byte
        bcs _inbb_fail
        cmp #$80
        beq iff_next_brun_byte          ; ByteRun1 NOP
        bcc _inbb_literal
        eor #$FF
        clc
        adc #2                          ; repeat count = 257 - control
        sta iff_br_count
        jsr iff_read_byte
        bcs _inbb_fail
        sta iff_br_value
        lda #2
        sta iff_br_mode
        bra iff_next_brun_byte
_inbb_literal:
        clc
        adc #1
        sta iff_br_count
        lda #1
        sta iff_br_mode
        bra iff_next_brun_byte
_inbb_fail:
        sec
        rts

iff_clear_row:
        lda #0
        ldx #0
_icr_lo:
        sta iff_row_buf,x
        inx
        bne _icr_lo
        ldx #0
_icr_hi:
        sta iff_row_buf+256,x
        inx
        cpx #64
        bne _icr_hi
        rts

iff_or_plane_byte:
        sta iff_pack
        lda #0
        sta ifp_x+1
        lda iff_xbyte
        sta ifp_x
        asl ifp_x
        rol ifp_x+1
        asl ifp_x
        rol ifp_x+1
        asl ifp_x
        rol ifp_x+1
        clc
        lda ifp_x
        adc #<iff_row_buf
        sta PTR
        lda ifp_x+1
        adc #>iff_row_buf
        sta PTR+1
        lda #0
        sta PTR+2
        sta PTR+3
        lda #$80
        sta iff_bit
        lda #8
        sta iff_pix_left
        ldz #0
_iopb_loop:
        lda iff_pack
        and iff_bit
        beq _iopb_skip
        lda [PTR],z
        ora iff_plane_mask
        sta [PTR],z
_iopb_skip:
        inz
        lsr iff_bit
        dec iff_pix_left
        bne _iopb_loop
        rts

iff_write_row:
        lda #0
        sta ifp_x
        sta ifp_x+1
        ldx #0
_iwr_lo:
        lda iff_row_buf,x
        jsr iff_remap_ui_pixel
        sta iff_pixel
        phx
        php
        sei
        lda iff_pixel
        jsr iff_page_write
        plp
        plx
        inc ifp_x
        bne +
        inc ifp_x+1
+      inx
        bne _iwr_lo
        ldx #0
_iwr_hi:
        lda iff_row_buf+256,x
        jsr iff_remap_ui_pixel
        sta iff_pixel
        phx
        php
        sei
        lda iff_pixel
        jsr iff_page_write
        plp
        plx
        inc ifp_x
        inx
        cpx #64
        bne _iwr_hi
        rts

iff_remap_ui_pixel:
        phx                     ; callers keep their loop counter in X
        tax
        lda iff_remap256,x      ; identity for safe colours, nearest for forbidden
        plx
        rts

iff_chunk_is_20:
        lda iff_chunk_left
        cmp #20
        bne iff_chunk_is_no
        lda iff_chunk_left+1
        ora iff_chunk_left+2
        ora iff_chunk_left+3
        bne iff_chunk_is_no
        sec
        rts
iff_chunk_is_768:
        lda iff_chunk_left
        bne iff_chunk_is_no
        lda iff_chunk_left+1
        cmp #3
        bne iff_chunk_is_no
        lda iff_chunk_left+2
        ora iff_chunk_left+3
        bne iff_chunk_is_no
        sec
        rts
iff_chunk_is_no:
        clc
        rts

iff_skip_chunk:
        lda iff_chunk_left
        ora iff_chunk_left+1
        ora iff_chunk_left+2
        ora iff_chunk_left+3
        beq _isk_pad
        jsr iff_read_byte
        bcs _isk_fail
        jsr iff_dec_chunk_left
        bra iff_skip_chunk
_isk_pad:
        lda iff_chunk_odd
        beq _isk_ok
        jsr iff_read_byte
        bcs _isk_fail
_isk_ok:
        clc
        rts
_isk_fail:
        sec
        rts

iff_dec_chunk_left:
        dec iff_chunk_left
        lda iff_chunk_left
        cmp #$FF
        bne _idcl_done
        dec iff_chunk_left+1
        lda iff_chunk_left+1
        cmp #$FF
        bne _idcl_done
        dec iff_chunk_left+2
        lda iff_chunk_left+2
        cmp #$FF
        bne _idcl_done
        dec iff_chunk_left+3
_idcl_done:
        rts

iff_id_is_form:
        lda iff_id0
        cmp #$46
        bne iff_id_no
        lda iff_id1
        cmp #$4F
        bne iff_id_no
        lda iff_id2
        cmp #$52
        bne iff_id_no
        lda iff_id3
        cmp #$4D
        bne iff_id_no
        sec
        rts
iff_id_is_ilbm:
        lda iff_id0
        cmp #$49
        bne iff_id_no
        lda iff_id1
        cmp #$4C
        bne iff_id_no
        lda iff_id2
        cmp #$42
        bne iff_id_no
        lda iff_id3
        cmp #$4D
        bne iff_id_no
        sec
        rts
iff_id_is_bmhd:
        lda iff_id0
        cmp #$42
        bne iff_id_no
        lda iff_id1
        cmp #$4D
        bne iff_id_no
        lda iff_id2
        cmp #$48
        bne iff_id_no
        lda iff_id3
        cmp #$44
        bne iff_id_no
        sec
        rts
iff_id_is_cmap:
        lda iff_id0
        cmp #$43
        bne iff_id_no
        lda iff_id1
        cmp #$4D
        bne iff_id_no
        lda iff_id2
        cmp #$41
        bne iff_id_no
        lda iff_id3
        cmp #$50
        bne iff_id_no
        sec
        rts
iff_id_is_body:
        lda iff_id0
        cmp #$42
        bne iff_id_no
        lda iff_id1
        cmp #$4F
        bne iff_id_no
        lda iff_id2
        cmp #$44
        bne iff_id_no
        lda iff_id3
        cmp #$59
        bne iff_id_no
        sec
        rts
iff_id_no:
        clc
        rts

;---------------------------------------------------------------------------------------
; Full-page pixel access. Mirrors paint/files.asm so visible chrome is not exported:
; if a visible title/toolbox panel covers a page strip, read the saved page pixels
; from Attic instead of the live chrome.
;---------------------------------------------------------------------------------------
iff_page_read:
        jsr iff_strip_ptr
        bcc iff_read_screen
        ldz #0
        lda [PTR],z
        rts
iff_read_screen:
        lda ifp_x
        sta plot_x
        lda ifp_x+1
        sta plot_x+1
        lda ifp_y
        sta plot_y
        jmp canvas_get_pixel

iff_page_write:
        sta iff_pixel
        jsr iff_strip_ptr
        bcc iff_write_screen
        ldz #0
        lda iff_pixel
        sta [PTR],z
        rts
iff_write_screen:
        lda ifp_x
        sta plot_x
        lda ifp_x+1
        sta plot_x+1
        lda ifp_y
        sta plot_y
        lda iff_pixel
        sta plot_col
        jmp canvas_plot

iff_strip_ptr:
        lda bar_hidden
        bne iff_psp_tools
        lda ifp_y
        cmp #TITLEBAR_H
        bcs iff_psp_tools
        lda ifp_x
        and #$F8
        sta PTR
        lda ifp_x+1
        sta PTR+1
        ldx #3
iff_psp_b8:
        asl PTR
        rol PTR+1
        dex
        bne iff_psp_b8
        lda ifp_y
        asl
        asl
        asl
        sta iff_tmp
        lda ifp_x
        and #7
        clc
        adc iff_tmp
        clc
        adc PTR
        sta PTR
        lda PTR+1
        adc #0
        sta PTR+1
        bra iff_psp_attic

iff_psp_tools:
        lda tools_hidden
        bne iff_psp_no
        lda ifp_x+1
        beq iff_psp_no
        lda ifp_x
        cmp #<(CANVAS_X1+1)
        bcc iff_psp_no
        lda ifp_y
        cmp #TITLEBAR_H
        bcc iff_psp_no

        lda ifp_y
        lsr
        lsr
        lsr
        sec
        sbc #1
        sta iff_off
        lda #0
        sta iff_off+1
        ldx #6
iff_psp_t64:
        asl iff_off
        rol iff_off+1
        dex
        bne iff_psp_t64
        lda iff_off
        sta iff_tmp
        lda iff_off+1
        sta iff_tmp2
        asl iff_off
        rol iff_off+1
        clc
        lda iff_off
        adc iff_tmp
        sta iff_off
        lda iff_off+1
        adc iff_tmp2
        sta iff_off+1
        lda ifp_x
        lsr
        lsr
        lsr
        clc
        adc #32
        sec
        sbc #37
        asl
        asl
        asl
        asl
        asl
        asl
        sta iff_tmp
        lda ifp_y
        and #7
        asl
        asl
        asl
        clc
        adc iff_tmp
        sta iff_tmp
        lda ifp_x
        and #7
        clc
        adc iff_tmp
        clc
        adc iff_off
        sta PTR
        lda iff_off+1
        adc #0
        sta PTR+1
        clc
        lda PTR
        adc #<ATTIC_PANEL_TOOLS_ADDR
        sta PTR
        lda PTR+1
        adc #>ATTIC_PANEL_TOOLS_ADDR
        sta PTR+1

iff_psp_attic:
        lda #ATTIC_PANEL_BANK
        sta PTR+2
        lda #(ATTIC_PANEL_MB >> 4)
        sta PTR+3
        sec
        rts
iff_psp_no:
        clc
        rts

iff_begin_pixel_io:
        lda mag_suppress
        sta iff_saved_mag_suppress
        lda clip_enable
        sta iff_saved_clip_enable
        lda #1
        sta mag_suppress
        lda #0
        sta clip_enable
        rts

iff_end_pixel_io:
        lda iff_saved_mag_suppress
        sta mag_suppress
        lda iff_saved_clip_enable
        sta clip_enable
        rts

;---------------------------------------------------------------------------------------
; Disk helpers
;---------------------------------------------------------------------------------------
iff_open_write:
        lda #0
        sta file_save_status
        sta $90
        lda #$00
        ldx #$00
        jsr KERNAL_SETBNK
        lda #1
        ldx file_req_drive
        ldy #1
        jsr KERNAL_SETLFS
        lda iff_full_name_len
        ldx #<iff_full_name_buf
        ldy #>iff_full_name_buf
        jsr KERNAL_SETNAM
        jsr KERNAL_OPEN
        bcs iff_ow_err
        ldx #1
        jsr KERNAL_CHKOUT
        bcs iff_ow_close_err
        clc
        rts
iff_ow_close_err:
        jsr KERNAL_CLRCHN
        lda #1
        jsr KERNAL_CLOSE
iff_ow_err:
        lda #1
        sta file_save_status
        sec
        rts

iff_close_write:
        jsr KERNAL_CLRCHN
        lda #1
        jsr KERNAL_CLOSE
        lda $90
        beq iff_cw_ok
        lda #1
        sta file_save_status
        sec
        rts
iff_cw_ok:
        clc
        rts

iff_emit_byte:
        jsr KERNAL_CHROUT
        lda $90
        beq iff_eb_ok
        lda #1
        sta file_save_status
iff_eb_ok:
        rts

iff_open_read:
        lda #0
        sta file_load_status
        sta $90
        lda #$00
        ldx #$00
        jsr KERNAL_SETBNK
        lda #1
        ldx file_req_drive
        ldy #2
        jsr KERNAL_SETLFS
        lda iff_full_name_len
        ldx #<iff_full_name_buf
        ldy #>iff_full_name_buf
        jsr KERNAL_SETNAM
        jsr KERNAL_OPEN
        bcs iff_or_err
        ldx #1
        jsr KERNAL_CHKIN
        bcs iff_or_close_err
        clc
        rts
iff_or_close_err:
        jsr KERNAL_CLRCHN
        lda #1
        jsr KERNAL_CLOSE
iff_or_err:
        lda #1
        sta file_load_status
        sec
        rts

iff_close_read:
        jsr KERNAL_CLRCHN
        lda #1
        jsr KERNAL_CLOSE
        clc
        rts

iff_read_byte:
        jsr KERNAL_CHRIN
        sta iff_io_byte
        lda $90
        and #$BF
        beq iff_rb_ok
        lda #1
        sta file_load_status
        sec
        rts
iff_rb_ok:
        lda iff_io_byte
        clc
        rts

iff_build_write_name:
        ldx #0
        ldy #0
iff_bwn_prefix:
        lda iff_prefix,y
        beq iff_bwn_base
        sta iff_full_name_buf,x
        inx
        iny
        bra iff_bwn_prefix
iff_bwn_base:
        ldy #0
iff_bwn_base_loop:
        cpy file_name_len
        bcs iff_bwn_ext
        lda file_name_buf,y
        sta iff_full_name_buf,x
        inx
        iny
        bra iff_bwn_base_loop
iff_bwn_ext:
        ldy #0
iff_bwn_ext_loop:
        lda iff_ext_write,y
        beq iff_bwn_done
        sta iff_full_name_buf,x
        inx
        iny
        bra iff_bwn_ext_loop
iff_bwn_done:
        stx iff_full_name_len
        lda #0
        sta iff_full_name_buf,x
        rts

iff_build_read_name:
        ldx #0
        ldy #0
iff_brn_base_loop:
        cpy file_name_len
        bcs iff_brn_ext
        lda file_name_buf,y
        sta iff_full_name_buf,x
        inx
        iny
        bra iff_brn_base_loop
iff_brn_ext:
        ldy #0
iff_brn_ext_loop:
        lda iff_ext_read,y
        beq iff_brn_done
        sta iff_full_name_buf,x
        inx
        iny
        bra iff_brn_ext_loop
iff_brn_done:
        stx iff_full_name_len
        lda #0
        sta iff_full_name_buf,x
        rts

;---------------------------------------------------------------------------------------
; Strings/state
;---------------------------------------------------------------------------------------
iff_title_export: .text "Export IFF Picture", 0
iff_title_import: .text "Import IFF Picture", 0
iff_file:        .text "File", 0
iff_ext:         .text ".iff", 0
iff_export:      .text "Export", 0
iff_import:      .text "Import", 0
iff_cancel:      .text "Cancel", 0
iff_drive_label: .text "Drive", 0
iff_drive8:      .text "8", 0
iff_drive9:      .text "9", 0
iff_drive10:     .text "10", 0
iff_drive11:     .text "11", 0
iff_status_export: .text "export full page as IFF", 0
iff_status_import_msg: .text "load full page from IFF", 0
iff_status_name: .text "enter filename", 0

iff_prefix:      .text "@0:", 0
iff_ext_write:   .text ".iff,p,w", 0
iff_ext_read:    .text ".iff,p,r", 0
iff_plane_masks: .byte 1,2,4,8,16,32,64,128

iff_hit_x:       .word 0
iff_hit_y:       .byte 0
iff_hit_w:       .word 0
iff_hit_h:       .byte 0
iff_hit_dx:      .word 0
iff_key:         .byte 0
iff_key_norm:    .byte 0
iff_confirm:     .byte 0
iff_status_lo:   .byte 0
iff_status_hi:   .byte 0
iff_full_name_len: .byte 0
iff_full_name_buf: .fill 24, 0
iff_pal_idx:     .byte 0
ifp_x:           .word 0
ifp_y:           .byte 0
iff_xbyte:       .byte 0
iff_plane:       .byte 0
iff_plane_mask:  .byte 0
iff_pack:        .byte 0
iff_bit:         .byte 0
iff_pix_left:    .byte 0
iff_pixel:       .byte 0
iff_tmp:         .byte 0
iff_tmp2:        .byte 0
iff_off:         .word 0
iff_saved_mag_suppress: .byte 0
iff_saved_clip_enable:  .byte 0
iff_io_byte:     .byte 0
iff_have_bmhd:   .byte 0
iff_import_compression: .byte 0
iff_id0:         .byte 0
iff_id1:         .byte 0
iff_id2:         .byte 0
iff_id3:         .byte 0
iff_chunk_left:  .byte 0,0,0,0
iff_chunk_odd:   .byte 0
iff_br_mode:     .byte 0
iff_br_count:    .byte 0
iff_br_value:    .byte 0
iff_remap256:    .fill 256, 0    ; per-colour import remap (avoids $00/$F0-$F7/$FF)
rmp_tr:          .byte 0
rmp_tg:          .byte 0
rmp_tb:          .byte 0
rmp_best:        .byte 0
rmp_pick:        .byte 0
rmp_d:           .byte 0
iff_row_buf:     .fill 320, 0

        .cerror * > OVR_WINDOW_ADDR + OVR_IFF_WINDOW_SIZE, "IFF overlay exceeds OVR_IFF_WINDOW_SIZE"
        .fill OVR_WINDOW_ADDR + OVR_IFF_WINDOW_SIZE - *, 0
