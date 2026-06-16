;=======================================================================================
; Load/Save/Delete Picture requester overlay.
;
; Boot-loaded to Attic, DMA'd into OVR_WINDOW_ADDR ($A000), then entered at the first
; byte. This is the shared file requester shell for Picture>Load/Save/Delete.
; It intentionally follows the DeluxePaint requester layout, but replaces Amiga
; volume/assign selection with MEGA65 device buttons for drives 8, 9, 10, and 11.
;=======================================================================================

        .cpu "45gs02"
        .include "../../target/main.lbl"

        * = OVR_WINDOW_ADDR

FILE_X          = 20
FILE_Y          = 22
FILE_W          = 280
FILE_H          = 170

FILE_LIST_X     = FILE_X + 10
FILE_LIST_Y     = FILE_Y + 24
FILE_LIST_W     = 188
FILE_LIST_H     = 58

FILE_DRIVE_X    = FILE_X + 218
FILE_DRIVE_Y    = FILE_Y + 28
FILE_DRIVE_W    = 54
FILE_DRIVE_H    = 58
FILE_DBTN_W     = 24
FILE_DBTN_H     = 12

FILE_LABEL_X    = FILE_X + 10
FILE_FIELD_X    = FILE_X + 72
FILE_FIELD_W    = 190
FILE_FIELD_H    = 10
FILE_PATTERN_Y  = FILE_Y + 98
FILE_FILE_Y     = FILE_Y + 114
FILE_STATUS_X   = FILE_X + 10
FILE_STATUS_Y   = FILE_Y + 132
FILE_STATUS_W   = 252
FILE_STATUS_H   = 10

FILE_ACTION_X   = FILE_X + 10
FILE_ACTION_Y   = FILE_Y + 148
FILE_ACTION_W   = 56
FILE_ACTION_H   = 12
FILE_CANCEL_X   = FILE_X + 204
FILE_CANCEL_Y   = FILE_ACTION_Y
FILE_CANCEL_W   = 58
FILE_CANCEL_H   = 12

FILE_TEXTC .macro str, x, y, col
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
        lda #\col
        sta modal_text_col
        jsr modal_draw_text_zp
.endmacro

FILE_TEXT .macro str, x, y
        #FILE_TEXTC \str, \x, \y, 0
.endmacro

FILE_RECT .macro x, y, w, h, col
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

FILE_BOX .macro x, y, w, h, face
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

FILE_HIT .macro x, y, w, h
        lda #<(\x)
        sta file_hit_x
        lda #>(\x)
        sta file_hit_x+1
        lda #\y
        sta file_hit_y
        lda #<(\w)
        sta file_hit_w
        lda #>(\w)
        sta file_hit_w+1
        lda #\h
        sta file_hit_h
        jsr file_hit_box
.endmacro

;---------------------------------------------------------------------------------------
; Entry
;---------------------------------------------------------------------------------------
ovr_file_main:
        lda #0
        sta clip_enable
        sta file_req_result

        sta file_scroll
        sta file_confirm
        jsr file_dir_load
        jsr file_status_default
        jsr file_set_outer
        jsr modal_save_under
        jsr file_draw_dialog

file_loop:
        jsr mouse_poll
        jsr pointer_position
        jsr wait_raster

        lda KEY_ASCII
        beq file_mouse
        sta file_key
        lda #0
        sta KEY_ASCII
        lda file_key
        cmp #$1B                ; ESC
        beq file_close_key
        cmp #$0D                ; RETURN
        beq file_accept_key
        cmp #$14                ; DEL
        beq file_backspace
        cmp #$08                ; backspace on some keyboards
        beq file_backspace
        jsr file_add_key
        jsr file_reset_confirm
        bra file_mouse
file_accept_key:
        bra file_accept
file_close_key:
        bra file_close

file_backspace:
        lda file_name_len
        beq file_mouse
        dec file_name_len
        ldx file_name_len
        lda #0
        sta file_name_buf,x
        jsr file_draw_name_field
        jsr file_reset_confirm
        bra file_mouse

file_mouse:
        lda mouse_left_click
        beq file_loop

        #FILE_HIT FILE_ACTION_X, FILE_ACTION_Y, FILE_ACTION_W, FILE_ACTION_H
        bcs file_accept
        #FILE_HIT FILE_CANCEL_X, FILE_CANCEL_Y, FILE_CANCEL_W, FILE_CANCEL_H
        bcs file_close

        jsr file_hit_scroll
        bcc file_mouse_list
        jsr file_draw_list
        bra file_loop

file_mouse_list:
        jsr file_hit_list
        bcc file_mouse_drives
        jsr file_dir_select
        bcc file_loop
        jsr file_reset_confirm
        jsr file_draw_name_field
        bra file_loop

file_mouse_drives:
        jsr file_hit_drives
        bcc file_loop
        sta file_req_drive
        lda #0
        sta file_scroll
        sta file_confirm
        jsr file_dir_load
        jsr file_status_default
        jsr file_draw_list
        jsr file_draw_drive_panel
        jsr file_draw_status
        jsr file_draw_buttons
        bra file_loop

file_accept:
        lda file_name_len
        bne file_accept_named
        jsr file_status_need_name
        jsr file_draw_status
        bra file_loop

file_accept_named:
        lda file_req_mode
        cmp #FILE_REQ_MODE_SAVE
        bne file_accept_delete_check
        lda file_confirm
        bne file_accept_ok
        jsr file_pic_exists
        bcc file_accept_ok
        lda #1
        sta file_confirm
        jsr file_status_replace
        jsr file_draw_status
        jsr file_draw_buttons
        bra file_loop

file_accept_delete_check:
        cmp #FILE_REQ_MODE_DELETE
        bne file_accept_ok
        lda file_confirm
        bne file_accept_ok
        jsr file_pic_exists
        bcs file_accept_delete_exists
        jsr file_status_not_found
        jsr file_draw_status
        bra file_loop
file_accept_delete_exists:
        lda #1
        sta file_confirm
        jsr file_status_delete
        jsr file_draw_status
        jsr file_draw_buttons
        bra file_loop

file_close:
        jsr file_close_restore
        rts

file_accept_ok:
        jsr file_close_restore
        jmp file_execute_action

file_close_restore:
        jsr file_set_outer
        jsr modal_restore_under
        jmp modal_wait_left_release

file_execute_action:
        lda #FILE_REQ_RESULT_ERROR
        sta file_req_result

        lda file_req_mode
        cmp #FILE_REQ_MODE_SAVE
        bne file_exec_delete_check
        jsr picture_save_visible
        bcs file_exec_done
        lda #FILE_REQ_RESULT_OK
        sta file_req_result
        rts

file_exec_delete_check:
        cmp #FILE_REQ_MODE_DELETE
        bne file_exec_load
        jsr picture_delete_files
        bcs file_exec_done
        lda #FILE_REQ_RESULT_OK
        sta file_req_result
        rts

file_exec_load:
        jsr picture_load_visible
        bcs file_exec_done
        lda #FILE_REQ_RESULT_OK
        sta file_req_result
file_exec_done:
        rts

;---------------------------------------------------------------------------------------
; Drawing
;---------------------------------------------------------------------------------------
file_set_outer:
        lda #<FILE_X
        sta modal_x
        lda #>FILE_X
        sta modal_x+1
        lda #FILE_Y
        sta modal_y
        lda #<FILE_W
        sta modal_w
        lda #>FILE_W
        sta modal_w+1
        lda #FILE_H
        sta modal_h
        rts

file_draw_dialog:
        jsr file_set_outer
        lda #BTN_FACE
        sta modal_face_col
        lda #BTN_LIGHT
        sta modal_light_col
        lda #0
        sta modal_dark_col
        jsr modal_bevel_box

        jsr file_draw_title
        jsr file_draw_list
        jsr file_draw_drive_panel
        jsr file_draw_fields
        jsr file_draw_status
        jsr file_draw_buttons
        rts

file_draw_title:
        lda file_req_mode
        cmp #FILE_REQ_MODE_SAVE
        bne file_title_delete_check
        #FILE_TEXT file_save_title, FILE_X + 9, FILE_Y + 7
        rts
file_title_delete_check:
        cmp #FILE_REQ_MODE_DELETE
        bne file_title_load
        #FILE_TEXT file_delete_title, FILE_X + 9, FILE_Y + 7
        rts
file_title_load:
        #FILE_TEXT file_load_title, FILE_X + 9, FILE_Y + 7
        rts

file_draw_list:
        #FILE_BOX FILE_LIST_X, FILE_LIST_Y, FILE_LIST_W, FILE_LIST_H, 3

        lda file_dir_status
        bne file_draw_list_error
        lda file_dir_count
        bne file_draw_list_rows
        #FILE_TEXT file_dir_empty, FILE_LIST_X + 8, FILE_LIST_Y + 6
        bra file_draw_list_scroll

file_draw_list_error:
        #FILE_TEXT file_dir_error, FILE_LIST_X + 8, FILE_LIST_Y + 6
        bra file_draw_list_scroll

file_draw_list_rows:
        jsr file_scroll_clamp
        lda #0
        sta file_row_idx
file_draw_list_loop:
        lda file_row_idx
        cmp #FILE_DIR_ROWS
        bcs file_draw_list_scroll
        clc
        adc file_scroll
        sta file_row_abs
        cmp file_dir_count
        bcs file_draw_list_scroll
        jsr file_draw_dir_row
        inc file_row_idx
        bra file_draw_list_loop

file_draw_list_scroll:
        #FILE_RECT FILE_LIST_X + FILE_LIST_W - 8, FILE_LIST_Y + 2, 5, FILE_LIST_H - 4, BTN_FACE
        jsr file_draw_scroll_thumb
        rts

file_draw_dir_row:
        lda #<file_dir_buf
        sta $FA
        lda #>file_dir_buf
        sta $FB
        ldx file_row_abs
        beq file_draw_dir_row_ptr
file_draw_dir_row_add:
        clc
        lda $FA
        adc #FILE_DIR_ENTRY_LEN
        sta $FA
        lda $FB
        adc #0
        sta $FB
        dex
        bne file_draw_dir_row_add
file_draw_dir_row_ptr:
        lda #<(FILE_LIST_X + 8)
        sta modal_text_x
        lda #>(FILE_LIST_X + 8)
        sta modal_text_x+1
        ldx file_row_idx
        lda file_dir_row_y,x
        sta modal_text_y
        lda #0
        sta modal_text_col
        jmp modal_draw_text_zp

file_draw_scroll_thumb:
        lda file_dir_count
        cmp #(FILE_DIR_ROWS + 1)
        bcs file_draw_scroll_movable
        lda #(FILE_LIST_Y + 3)
        sta modal_y
        lda #(FILE_LIST_H - 6)
        sta modal_h
        bra file_draw_scroll_common
file_draw_scroll_movable:
        lda file_scroll
        asl
        clc
        adc file_scroll                  ; coarse 3px steps through the track
        clc
        adc #(FILE_LIST_Y + 3)
        sta modal_y
        lda #16
        sta modal_h
file_draw_scroll_common:
        lda #<(FILE_LIST_X + FILE_LIST_W - 7)
        sta modal_x
        lda #>(FILE_LIST_X + FILE_LIST_W - 7)
        sta modal_x+1
        lda #3
        sta modal_w
        lda #0
        sta modal_w+1
        lda #0
        sta modal_col
        jmp modal_rect

file_draw_drive_panel:
        #FILE_BOX FILE_DRIVE_X, FILE_DRIVE_Y, FILE_DRIVE_W, FILE_DRIVE_H, 2
        #FILE_TEXT file_drive_label, FILE_DRIVE_X + 5, FILE_DRIVE_Y + 5
        jsr file_draw_drive8
        jsr file_draw_drive9
        jsr file_draw_drive10
        jsr file_draw_drive11
        rts

file_draw_drive8:
        lda file_req_drive
        cmp #8
        bne file_d8_face
        lda #MENU_HILITE_BG
        bra file_d8_box
file_d8_face:
        lda #BTN_FACE
file_d8_box:
        jsr file_drive_box_face_a
        #FILE_TEXT file_drive8, FILE_DRIVE_X + 8, FILE_DRIVE_Y + 19
        rts

file_draw_drive9:
        lda file_req_drive
        cmp #9
        bne file_d9_face
        lda #MENU_HILITE_BG
        bra file_d9_box
file_d9_face:
        lda #BTN_FACE
file_d9_box:
        jsr file_drive_box_face_b
        #FILE_TEXT file_drive9, FILE_DRIVE_X + 34, FILE_DRIVE_Y + 19
        rts

file_draw_drive10:
        lda file_req_drive
        cmp #10
        bne file_d10_face
        lda #MENU_HILITE_BG
        bra file_d10_box
file_d10_face:
        lda #BTN_FACE
file_d10_box:
        jsr file_drive_box_face_c
        #FILE_TEXT file_drive10, FILE_DRIVE_X + 5, FILE_DRIVE_Y + 35
        rts

file_draw_drive11:
        lda file_req_drive
        cmp #11
        bne file_d11_face
        lda #MENU_HILITE_BG
        bra file_d11_box
file_d11_face:
        lda #BTN_FACE
file_d11_box:
        jsr file_drive_box_face_d
        #FILE_TEXT file_drive11, FILE_DRIVE_X + 31, FILE_DRIVE_Y + 35
        rts

file_drive_box_face_a:
        sta modal_face_col
        lda #<(FILE_DRIVE_X + 4)
        sta modal_x
        lda #>(FILE_DRIVE_X + 4)
        sta modal_x+1
        lda #FILE_DRIVE_Y + 17
        bra file_drive_box_common
file_drive_box_face_b:
        sta modal_face_col
        lda #<(FILE_DRIVE_X + 30)
        sta modal_x
        lda #>(FILE_DRIVE_X + 30)
        sta modal_x+1
        lda #FILE_DRIVE_Y + 17
        bra file_drive_box_common
file_drive_box_face_c:
        sta modal_face_col
        lda #<(FILE_DRIVE_X + 4)
        sta modal_x
        lda #>(FILE_DRIVE_X + 4)
        sta modal_x+1
        lda #FILE_DRIVE_Y + 33
        bra file_drive_box_common
file_drive_box_face_d:
        sta modal_face_col
        lda #<(FILE_DRIVE_X + 30)
        sta modal_x
        lda #>(FILE_DRIVE_X + 30)
        sta modal_x+1
        lda #FILE_DRIVE_Y + 33
file_drive_box_common:
        sta modal_y
        lda #<FILE_DBTN_W
        sta modal_w
        lda #>FILE_DBTN_W
        sta modal_w+1
        lda #FILE_DBTN_H
        sta modal_h
        lda #BTN_LIGHT
        sta modal_light_col
        lda #0
        sta modal_dark_col
        jsr modal_bevel_box
        rts

file_draw_fields:
        #FILE_TEXT file_pattern, FILE_LABEL_X, FILE_PATTERN_Y + 1
        #FILE_TEXT file_file, FILE_LABEL_X, FILE_FILE_Y + 1
        #FILE_BOX FILE_FIELD_X, FILE_PATTERN_Y, FILE_FIELD_W, FILE_FIELD_H, 3
        #FILE_TEXT file_pattern_val, FILE_FIELD_X + 4, FILE_PATTERN_Y + 1
        jsr file_draw_name_field
        rts

file_draw_name_field:
        #FILE_BOX FILE_FIELD_X, FILE_FILE_Y, FILE_FIELD_W, FILE_FIELD_H, 3
        #FILE_TEXT file_name_buf, FILE_FIELD_X + 4, FILE_FILE_Y + 1
        rts

file_draw_status:
        #FILE_RECT FILE_STATUS_X, FILE_STATUS_Y, FILE_STATUS_W, FILE_STATUS_H, BTN_FACE
        lda file_status_lo
        sta $FA
        lda file_status_hi
        sta $FB
        lda #<(FILE_STATUS_X + 2)
        sta modal_text_x
        lda #>(FILE_STATUS_X + 2)
        sta modal_text_x+1
        lda #FILE_STATUS_Y + 1
        sta modal_text_y
        lda #0
        sta modal_text_col
        jmp modal_draw_text_zp

file_add_key:
        jsr file_normalize_key
        sta file_key_norm
        cmp #$20
        bcc file_add_done
        cmp #$7F
        bcs file_add_done
        cmp #'.'
        beq file_add_done
        cmp #','
        beq file_add_done
        cmp #':'
        beq file_add_done
        lda file_name_len
        cmp #FILE_NAME_MAX
        bcs file_add_done
        tax
        lda file_key_norm
        sta file_name_buf,x
        inx
        stx file_name_len
        lda #0
        sta file_name_buf,x
        jsr file_draw_name_field
file_add_done:
        rts

file_normalize_key:
        lda file_key
        cmp #$C1
        bcc file_normalize_ascii
        cmp #$DB
        bcs file_normalize_ascii
        and #$7F
        rts
file_normalize_ascii:
        cmp #$61
        bcc file_normalize_done
        cmp #$7B
        bcs file_normalize_done
        sec
        sbc #$20
file_normalize_done:
        rts

file_draw_buttons:
        #FILE_BOX FILE_ACTION_X, FILE_ACTION_Y, FILE_ACTION_W, FILE_ACTION_H, 2
        jsr file_draw_action_label
        #FILE_BOX FILE_CANCEL_X, FILE_CANCEL_Y, FILE_CANCEL_W, FILE_CANCEL_H, 2
        #FILE_TEXT file_cancel, FILE_CANCEL_X + 5, FILE_CANCEL_Y + 2
        rts

file_draw_action_label:
        lda file_req_mode
        cmp #FILE_REQ_MODE_SAVE
        bne file_action_delete_check
        lda file_confirm
        beq file_action_save
        #FILE_TEXT file_replace, FILE_ACTION_X + 1, FILE_ACTION_Y + 2
        rts
file_action_save:
        #FILE_TEXT file_save, FILE_ACTION_X + 12, FILE_ACTION_Y + 2
        rts
file_action_delete_check:
        cmp #FILE_REQ_MODE_DELETE
        bne file_action_load
        #FILE_TEXT file_delete, FILE_ACTION_X + 6, FILE_ACTION_Y + 2
        rts
file_action_load:
        #FILE_TEXT file_load, FILE_ACTION_X + 12, FILE_ACTION_Y + 2
        rts

;---------------------------------------------------------------------------------------
; Hit tests
;---------------------------------------------------------------------------------------
file_hit_scroll:
        #FILE_HIT FILE_LIST_X + FILE_LIST_W - 10, FILE_LIST_Y + 2, 8, FILE_LIST_H - 4
        bcc file_hit_scroll_no
        lda file_dir_count
        cmp #(FILE_DIR_ROWS + 1)
        bcc file_hit_scroll_yes
        lda mouse_y
        cmp #(FILE_LIST_Y + (FILE_LIST_H / 2))
        bcc file_hit_scroll_up
        lda file_scroll
        clc
        adc #FILE_DIR_ROWS
        cmp file_dir_count
        bcs file_hit_scroll_yes
        inc file_scroll
        bra file_hit_scroll_yes
file_hit_scroll_up:
        lda file_scroll
        beq file_hit_scroll_yes
        dec file_scroll
file_hit_scroll_yes:
        sec
        rts
file_hit_scroll_no:
        clc
        rts

file_hit_list:
        #FILE_HIT FILE_LIST_X + 2, FILE_LIST_Y + 2, FILE_LIST_W - 12, FILE_LIST_H - 4
        bcc file_hit_list_no
        lda mouse_y
        sec
        sbc #(FILE_LIST_Y + 4)
        bcc file_hit_list_no
        ldx #0
file_hit_list_div:
        cmp #10
        bcc file_hit_list_row
        sec
        sbc #10
        inx
        cpx #FILE_DIR_ROWS
        bne file_hit_list_div
        bra file_hit_list_no
file_hit_list_row:
        stx file_row_idx
        txa
        clc
        adc file_scroll
        cmp file_dir_count
        bcs file_hit_list_no
        sec
        rts
file_hit_list_no:
        clc
        rts

file_hit_drives:
        #FILE_HIT FILE_DRIVE_X + 4, FILE_DRIVE_Y + 17, FILE_DBTN_W, FILE_DBTN_H
        bcc file_hit_drive9
        lda #8
        sec
        rts
file_hit_drive9:
        #FILE_HIT FILE_DRIVE_X + 30, FILE_DRIVE_Y + 17, FILE_DBTN_W, FILE_DBTN_H
        bcc file_hit_drive10
        lda #9
        sec
        rts
file_hit_drive10:
        #FILE_HIT FILE_DRIVE_X + 4, FILE_DRIVE_Y + 33, FILE_DBTN_W, FILE_DBTN_H
        bcc file_hit_drive11
        lda #10
        sec
        rts
file_hit_drive11:
        #FILE_HIT FILE_DRIVE_X + 30, FILE_DRIVE_Y + 33, FILE_DBTN_W, FILE_DBTN_H
        bcc file_hit_drive_no
        lda #11
        sec
        rts
file_hit_drive_no:
        clc
        rts

file_hit_box:
        lda mouse_x
        sec
        sbc file_hit_x
        sta file_hit_dx
        lda mouse_x+1
        sbc file_hit_x+1
        bcc file_hit_no
        sta file_hit_dx+1

        lda file_hit_dx+1
        cmp file_hit_w+1
        bcc file_hit_ycheck
        bne file_hit_no
        lda file_hit_dx
        cmp file_hit_w
        bcs file_hit_no

file_hit_ycheck:
        lda mouse_y
        cmp file_hit_y
        bcc file_hit_no
        sec
        sbc file_hit_y
        cmp file_hit_h
        bcs file_hit_no
        sec
        rts
file_hit_no:
        clc
        rts

;---------------------------------------------------------------------------------------
; Local state helpers
;---------------------------------------------------------------------------------------
file_scroll_clamp:
        lda file_scroll
        beq file_scroll_ok
file_scroll_clamp_loop:
        lda file_scroll
        clc
        adc #FILE_DIR_ROWS
        cmp file_dir_count
        bcc file_scroll_ok
        beq file_scroll_ok
        dec file_scroll
        bne file_scroll_clamp_loop
file_scroll_ok:
        rts

file_reset_confirm:
        lda #0
        sta file_confirm
        jsr file_status_default
        jsr file_draw_status
        jmp file_draw_buttons

file_status_default:
        lda file_req_mode
        cmp #FILE_REQ_MODE_SAVE
        bne file_status_delete_check
        lda #<file_status_save
        sta file_status_lo
        lda #>file_status_save
        sta file_status_hi
        rts
file_status_delete_check:
        cmp #FILE_REQ_MODE_DELETE
        bne file_status_select
        lda #<file_status_delete_select
        sta file_status_lo
        lda #>file_status_delete_select
        sta file_status_hi
        rts
file_status_select:
        lda #<file_status_load
        sta file_status_lo
        lda #>file_status_load
        sta file_status_hi
        rts

file_status_need_name:
        lda #<file_status_name
        sta file_status_lo
        lda #>file_status_name
        sta file_status_hi
        rts

file_status_replace:
        lda #<file_status_overwrite
        sta file_status_lo
        lda #>file_status_overwrite
        sta file_status_hi
        rts

file_status_delete:
        lda #<file_status_delete_confirm
        sta file_status_lo
        lda #>file_status_delete_confirm
        sta file_status_hi
        rts

file_status_not_found:
        lda #<file_status_missing
        sta file_status_lo
        lda #>file_status_missing
        sta file_status_hi
        rts

;---------------------------------------------------------------------------------------
; Strings/state
;---------------------------------------------------------------------------------------
file_load_title:  .text "Load Picture", 0
file_save_title:  .text "Save Picture", 0
file_delete_title: .text "Delete Picture", 0
file_load:        .text "Load", 0
file_save:        .text "Save", 0
file_delete:      .text "Delete", 0
file_replace:     .text "Replace", 0
file_cancel:      .text "Cancel", 0
file_drive_label: .text "Drive", 0
file_pattern:     .text "Pattern", 0
file_file:        .text "File", 0
file_pattern_val: .text ".pic + .pal", 0
file_drive8:      .text "8", 0
file_drive9:      .text "9", 0
file_drive10:     .text "10", 0
file_drive11:     .text "11", 0
file_dir_empty:   .text "no .pic files", 0
file_dir_error:   .text "directory error", 0
file_status_load: .text "select or type file", 0
file_status_save: .text "type file name", 0
file_status_name: .text "enter filename", 0
file_status_overwrite: .text "replace existing file?", 0
file_status_delete_select: .text "select file to delete", 0
file_status_delete_confirm: .text "delete picture?", 0
file_status_missing: .text "file not found", 0

file_dir_row_y:
        .byte FILE_LIST_Y + 6
        .byte FILE_LIST_Y + 16
        .byte FILE_LIST_Y + 26
        .byte FILE_LIST_Y + 36
        .byte FILE_LIST_Y + 46

        .include "../paint/files.asm"

file_hit_x:       .word 0
file_hit_y:       .byte 0
file_hit_w:       .word 0
file_hit_h:       .byte 0
file_hit_dx:      .word 0
file_key:         .byte 0
file_key_norm:    .byte 0
file_row_idx:     .byte 0
file_row_abs:     .byte 0
file_scroll:      .byte 0
file_confirm:     .byte 0
file_status_lo:   .byte 0
file_status_hi:   .byte 0

        .cerror * > OVR_WINDOW_ADDR + OVR_FILE_WINDOW_SIZE, "file requester overlay exceeds OVR_FILE_WINDOW_SIZE"
        .fill OVR_WINDOW_ADDR + OVR_FILE_WINDOW_SIZE - *, 0
