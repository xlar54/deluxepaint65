;=======================================================================================
; Load/Save Picture requester overlay.
;
; Boot-loaded to Attic, DMA'd into OVR_WINDOW_ADDR ($A000), then entered at the first
; byte. This is the shared file requester shell for Picture>Load and Picture>Save.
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
        lda #1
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

        jsr file_dir_load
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
        bra file_mouse

file_mouse:
        lda mouse_left_click
        beq file_loop

        #FILE_HIT FILE_ACTION_X, FILE_ACTION_Y, FILE_ACTION_W, FILE_ACTION_H
        bcs file_accept
        #FILE_HIT FILE_CANCEL_X, FILE_CANCEL_Y, FILE_CANCEL_W, FILE_CANCEL_H
        bcs file_close

        jsr file_hit_list
        bcc file_mouse_drives
        jsr file_dir_select
        bcc file_loop
        jsr file_draw_name_field
        bra file_loop

file_mouse_drives:
        jsr file_hit_drives
        bcc file_loop
        sta file_req_drive
        jsr file_dir_load
        jsr file_draw_list
        jsr file_draw_drive_panel
        bra file_loop

file_accept:
        lda file_name_len
        beq file_loop
        lda #1
        sta file_req_result

file_close:
        jsr file_set_outer
        jsr modal_restore_under
        jsr modal_wait_left_release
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
        lda #12
        sta modal_face_col
        lda #1
        sta modal_light_col
        lda #0
        sta modal_dark_col
        jsr modal_bevel_box

        jsr file_draw_title
        jsr file_draw_list
        jsr file_draw_drive_panel
        jsr file_draw_fields
        jsr file_draw_buttons
        rts

file_draw_title:
        lda file_req_mode
        cmp #FILE_REQ_MODE_SAVE
        bne file_title_load
        #FILE_TEXT file_save_title, FILE_X + 9, FILE_Y + 7
        rts
file_title_load:
        #FILE_TEXT file_load_title, FILE_X + 9, FILE_Y + 7
        rts

file_draw_list:
        #FILE_BOX FILE_LIST_X, FILE_LIST_Y, FILE_LIST_W, FILE_LIST_H, 15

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
        lda #0
        sta file_row_idx
file_draw_list_loop:
        lda file_row_idx
        cmp file_dir_count
        bcs file_draw_list_scroll
        jsr file_draw_dir_row
        inc file_row_idx
        lda file_row_idx
        cmp #FILE_DIR_ROWS
        bne file_draw_list_loop

file_draw_list_scroll:
        #FILE_RECT FILE_LIST_X + FILE_LIST_W - 8, FILE_LIST_Y + 2, 5, FILE_LIST_H - 4, 12
        #FILE_RECT FILE_LIST_X + FILE_LIST_W - 7, FILE_LIST_Y + 9, 3, 16, 0
        rts

file_draw_dir_row:
        ldx file_row_idx
        lda file_dir_row_lo,x
        sta $FA
        lda file_dir_row_hi,x
        sta $FB
        lda #<(FILE_LIST_X + 8)
        sta modal_text_x
        lda #>(FILE_LIST_X + 8)
        sta modal_text_x+1
        lda file_dir_row_y,x
        sta modal_text_y
        lda #0
        sta modal_text_col
        jmp modal_draw_text_zp

file_draw_drive_panel:
        #FILE_BOX FILE_DRIVE_X, FILE_DRIVE_Y, FILE_DRIVE_W, FILE_DRIVE_H, 12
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
        lda #14
        bra file_d8_box
file_d8_face:
        lda #12
file_d8_box:
        jsr file_drive_box_face_a
        #FILE_TEXT file_drive8, FILE_DRIVE_X + 8, FILE_DRIVE_Y + 19
        rts

file_draw_drive9:
        lda file_req_drive
        cmp #9
        bne file_d9_face
        lda #14
        bra file_d9_box
file_d9_face:
        lda #12
file_d9_box:
        jsr file_drive_box_face_b
        #FILE_TEXT file_drive9, FILE_DRIVE_X + 34, FILE_DRIVE_Y + 19
        rts

file_draw_drive10:
        lda file_req_drive
        cmp #10
        bne file_d10_face
        lda #14
        bra file_d10_box
file_d10_face:
        lda #12
file_d10_box:
        jsr file_drive_box_face_c
        #FILE_TEXT file_drive10, FILE_DRIVE_X + 5, FILE_DRIVE_Y + 35
        rts

file_draw_drive11:
        lda file_req_drive
        cmp #11
        bne file_d11_face
        lda #14
        bra file_d11_box
file_d11_face:
        lda #12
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
        lda #1
        sta modal_light_col
        lda #0
        sta modal_dark_col
        jsr modal_bevel_box
        rts

file_draw_fields:
        #FILE_TEXT file_pattern, FILE_LABEL_X, FILE_PATTERN_Y + 1
        #FILE_TEXT file_file, FILE_LABEL_X, FILE_FILE_Y + 1
        #FILE_BOX FILE_FIELD_X, FILE_PATTERN_Y, FILE_FIELD_W, FILE_FIELD_H, 15
        #FILE_TEXT file_pattern_val, FILE_FIELD_X + 4, FILE_PATTERN_Y + 1
        jsr file_draw_name_field
        rts

file_draw_name_field:
        #FILE_BOX FILE_FIELD_X, FILE_FILE_Y, FILE_FIELD_W, FILE_FIELD_H, 15
        #FILE_TEXT file_name_buf, FILE_FIELD_X + 4, FILE_FILE_Y + 1
        rts

file_add_key:
        lda file_key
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
        lda file_key
        sta file_name_buf,x
        inx
        stx file_name_len
        lda #0
        sta file_name_buf,x
        jsr file_draw_name_field
file_add_done:
        rts

file_draw_buttons:
        #FILE_BOX FILE_ACTION_X, FILE_ACTION_Y, FILE_ACTION_W, FILE_ACTION_H, 12
        jsr file_draw_action_label
        #FILE_BOX FILE_CANCEL_X, FILE_CANCEL_Y, FILE_CANCEL_W, FILE_CANCEL_H, 12
        #FILE_TEXT file_cancel, FILE_CANCEL_X + 5, FILE_CANCEL_Y + 2
        rts

file_draw_action_label:
        lda file_req_mode
        cmp #FILE_REQ_MODE_SAVE
        bne file_action_load
        #FILE_TEXT file_save, FILE_ACTION_X + 12, FILE_ACTION_Y + 2
        rts
file_action_load:
        #FILE_TEXT file_load, FILE_ACTION_X + 12, FILE_ACTION_Y + 2
        rts

;---------------------------------------------------------------------------------------
; Hit tests
;---------------------------------------------------------------------------------------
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
        txa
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
; Strings/state
;---------------------------------------------------------------------------------------
file_load_title:  .text "Load Picture", 0
file_save_title:  .text "Save Picture", 0
file_load:        .text "Load", 0
file_save:        .text "Save", 0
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

file_dir_row_lo:
        .byte <(file_dir_buf + 0 * FILE_DIR_ENTRY_LEN)
        .byte <(file_dir_buf + 1 * FILE_DIR_ENTRY_LEN)
        .byte <(file_dir_buf + 2 * FILE_DIR_ENTRY_LEN)
        .byte <(file_dir_buf + 3 * FILE_DIR_ENTRY_LEN)
        .byte <(file_dir_buf + 4 * FILE_DIR_ENTRY_LEN)
file_dir_row_hi:
        .byte >(file_dir_buf + 0 * FILE_DIR_ENTRY_LEN)
        .byte >(file_dir_buf + 1 * FILE_DIR_ENTRY_LEN)
        .byte >(file_dir_buf + 2 * FILE_DIR_ENTRY_LEN)
        .byte >(file_dir_buf + 3 * FILE_DIR_ENTRY_LEN)
        .byte >(file_dir_buf + 4 * FILE_DIR_ENTRY_LEN)
file_dir_row_y:
        .byte FILE_LIST_Y + 6
        .byte FILE_LIST_Y + 16
        .byte FILE_LIST_Y + 26
        .byte FILE_LIST_Y + 36
        .byte FILE_LIST_Y + 46

file_hit_x:       .word 0
file_hit_y:       .byte 0
file_hit_w:       .word 0
file_hit_h:       .byte 0
file_hit_dx:      .word 0
file_key:         .byte 0
file_row_idx:     .byte 0

        .cerror * > OVR_WINDOW_ADDR + OVR_WINDOW_SIZE, "file requester overlay exceeds OVR_WINDOW_SIZE"
        .fill OVR_WINDOW_ADDR + OVR_WINDOW_SIZE - *, 0
