;=======================================================================================
; paint/files.asm - Picture requester disk plumbing.
;
; The normal picture format is IFF ILBM:
;   <name>.iff  320x200x8 FORM ILBM with BMHD, CMAP, and ByteRun1 BODY.
; Load/Save execution lives in ovr-iff.asm; this file keeps the requester-side
; directory, existence, and delete helpers.
;=======================================================================================

;---------------------------------------------------------------------------------------
; picture_delete_files - delete <name>.iff from file_req_drive.
; Returns carry clear on success, carry set when the .iff is missing or DOS won't accept
; the command.
;---------------------------------------------------------------------------------------
picture_delete_files:
        lda #1
        sta file_save_status
        lda file_name_len
        beq _pdf_fail

        jsr file_pic_exists
        bcc _pdf_fail

        cli
        jsr file_build_pic_scratch_name
        jsr file_scratch_file
        bcs _pdf_fail_sei

        sei
        lda #0
        sta file_save_status
        clc
        rts

_pdf_fail_sei:
        sei
_pdf_fail:
        lda #1
        sta file_save_status
        sec
        rts

;---------------------------------------------------------------------------------------
; file_dir_load - read the selected drive directory and keep the first visible .iff files.
; The CBM directory stream is a BASIC listing. Each line contains a quoted filename; we
; parse those names and retain entries ending in ".iff" for the requester list.
;---------------------------------------------------------------------------------------
file_dir_load:
        jsr file_dir_clear
        lda #0
        sta fs_dir_eof

        cli
        sta $90                         ; KERNAL I/O status
        lda #$00
        ldx #$00
        jsr KERNAL_SETBNK               ; data bank 0, filename bank 0
        lda #1
        ldx #<fs_dir_name
        ldy #>fs_dir_name
        jsr KERNAL_SETNAM
        lda #1
        ldx file_req_drive
        ldy #0                          ; secondary 0 is the directory channel
        jsr KERNAL_SETLFS
        jsr KERNAL_OPEN
        bcs _fdl_err
        lda #0
        sta $90                         ; CHRIN status belongs to the stream itself
        ldx #1
        jsr KERNAL_CHKIN
        bcs _fdl_close_err
        jsr file_dir_read_listing
        jsr KERNAL_CLRCHN
        lda #1
        jsr KERNAL_CLOSE
        sei
        clc
        rts

_fdl_close_err:
        jsr KERNAL_CLRCHN
        lda #1
        jsr KERNAL_CLOSE
_fdl_err:
        sei
        lda #1
        sta file_dir_status
        sec
        rts

file_dir_clear:
        lda #0
        sta file_dir_count
        sta file_dir_status
        ldx #0
_fdc_loop:
        sta file_dir_buf,x
        inx
        bne _fdc_loop
        ldx #(FILE_DIR_MAX * FILE_DIR_ENTRY_LEN) - $100 - 1
_fdc_tail:
        sta file_dir_buf+$100,x
        dex
        bpl _fdc_tail
        rts

file_dir_read_listing:
        ; Directory file starts with a two-byte load address, then BASIC-style lines.
        jsr file_dir_chr
        jsr file_dir_chr

        lda #1
        sta fs_dir_first_line

_fdrl_line:
        jsr file_dir_chr                ; next-line pointer low
        sta fs_dir_link
        jsr file_dir_chr                ; next-line pointer high
        ora fs_dir_link
        beq _fdrl_done                  ; link 0000 = end of directory

        jsr file_dir_chr                ; block count / BASIC line number low
        jsr file_dir_chr                ; block count / BASIC line number high
        lda #0
        sta fs_dir_in_quote
        sta fs_dir_tmp_len
        sta fs_dir_got_name

_fdrl_text:
        jsr file_dir_chr
        lda fs_dir_eof
        bne _fdrl_done
        lda fs_dir_byte
        beq _fdrl_line_done
        cmp #'"'
        beq _fdrl_quote
        lda fs_dir_in_quote
        beq _fdrl_text
        lda fs_dir_tmp_len
        cmp #FILE_DIR_NAME_MAX
        bcs _fdrl_text
        tax
        lda fs_dir_byte
        sta fs_dir_tmp,x
        inc fs_dir_tmp_len
        bra _fdrl_text

_fdrl_quote:
        lda fs_dir_in_quote
        beq _fdrl_open_quote
        lda #0
        sta fs_dir_in_quote
        lda fs_dir_got_name
        bne _fdrl_text
        lda #1
        sta fs_dir_got_name
        lda fs_dir_first_line
        bne _fdrl_text                  ; skip disk title line
        jsr file_dir_finish_quote
        lda file_dir_count
        cmp #FILE_DIR_MAX
        bcs _fdrl_done
        bra _fdrl_text

_fdrl_open_quote:
        lda #1
        sta fs_dir_in_quote
        lda #0
        sta fs_dir_tmp_len
        bra _fdrl_text

_fdrl_line_done:
        lda #0
        sta fs_dir_first_line
        lda file_dir_count
        cmp #FILE_DIR_MAX
        bcc _fdrl_line

_fdrl_done:
        rts

file_dir_finish_quote:
        jsr file_dir_trim_tmp
        ldx fs_dir_tmp_len
        lda #0
        sta fs_dir_tmp,x
        lda fs_dir_tmp_len
        beq _fdfq_done
        jsr file_dir_is_pic
        bcc _fdfq_done
        jsr file_dir_add_tmp
_fdfq_done:
        rts

file_dir_trim_tmp:
        lda fs_dir_tmp_len
        beq _fdtt_done
_fdtt_loop:
        lda fs_dir_tmp_len
        beq _fdtt_done
        sec
        sbc #1
        tax
        lda fs_dir_tmp,x
        cmp #$20
        beq _fdtt_trim
        cmp #$A0
        bne _fdtt_done
_fdtt_trim:
        dec fs_dir_tmp_len
        bra _fdtt_loop
_fdtt_done:
        rts

file_dir_chr:
        jsr KERNAL_CHRIN
        sta fs_dir_byte
        lda fs_dir_byte
        rts

file_dir_is_pic:
        lda fs_dir_tmp_len
        cmp #4
        bcc _fdip_no
        sec
        sbc #1
        tax
        lda fs_dir_tmp,x
        jsr file_dir_upper
        cmp #$46                        ; ASCII 'F'
        bne _fdip_no
        dex
        lda fs_dir_tmp,x
        jsr file_dir_upper
        cmp #$46                        ; ASCII 'F'
        bne _fdip_no
        dex
        lda fs_dir_tmp,x
        jsr file_dir_upper
        cmp #$49                        ; ASCII 'I'
        bne _fdip_no
        dex
        lda fs_dir_tmp,x
        cmp #'.'
        bne _fdip_no
        sec
        rts
_fdip_no:
        clc
        rts

file_dir_upper:
        cmp #$C1
        bcc _fdu_ascii
        cmp #$DB
        bcs _fdu_ascii
        and #$7F
        rts
_fdu_ascii:
        cmp #$61                        ; ASCII 'a'
        bcc _fdu_done
        cmp #$7B                        ; ASCII after 'z'
        bcs _fdu_done
        sec
        sbc #$20
_fdu_done:
        rts

file_dir_add_tmp:
        lda file_dir_count
        sta fs_dir_idx
        asl
        asl
        asl
        asl
        clc
        adc fs_dir_idx                  ; row * 17
        tax
        ldy #0
_fdat_loop:
        lda fs_dir_tmp,y
        sta file_dir_buf,x
        inx
        iny
        cpy #FILE_DIR_ENTRY_LEN
        bne _fdat_loop
        inc file_dir_count
        rts

;---------------------------------------------------------------------------------------
; file_dir_select - A = visible directory row. Copies that .iff base name to file_name_buf.
;---------------------------------------------------------------------------------------
file_dir_select:
        cmp file_dir_count
        bcc _fds_ok
        clc
        rts
_fds_ok:
        sta fs_dir_idx
        asl
        asl
        asl
        asl
        clc
        adc fs_dir_idx                  ; row * 17
        clc
        adc #<file_dir_buf
        sta $FA
        lda #>file_dir_buf
        adc #0
        sta $FB
        ldy #0
_fds_copy:
        cpy #FILE_NAME_MAX
        bcs _fds_done
        lda ($FA),y
        beq _fds_done
        cmp #'.'                        ; strip the .iff extension
        beq _fds_done
        sta file_name_buf,y
        iny
        bra _fds_copy
_fds_done:
        sty file_name_len
        lda #0
        sta file_name_buf,y
        sec
        rts

;---------------------------------------------------------------------------------------
; file_pic_exists - current file_name_buf + ".iff" exists on file_req_drive?
; Returns carry set if the picture file opens and yields at least one byte.
;---------------------------------------------------------------------------------------
file_pic_exists:
        lda file_name_len
        beq _fpe_no

        cli
        jsr file_build_pic_read_name
        jsr file_open_read
        bcs _fpe_no_sei
        jsr KERNAL_CHRIN                 ; surface DOS "file not found" / EOF status
        lda $90
        sta fs_byte
        jsr file_close_read
        sei
        lda fs_byte
        bne _fpe_no
        sec
        rts
_fpe_no_sei:
        sei
_fpe_no:
        clc
        rts

;---------------------------------------------------------------------------------------
; file_open_read / file_close_read
; fs_full_name_buf contains a CBM DOS read name such as "ART.IFF,P,R".
;---------------------------------------------------------------------------------------
file_open_read:
        lda #0
        sta file_load_status
        sta $90                         ; KERNAL I/O status
        lda #$00
        ldx #$00
        jsr KERNAL_SETBNK               ; data bank 0, filename bank 0
        lda #1
        ldx file_req_drive
        ldy #2
        jsr KERNAL_SETLFS
        lda fs_full_name_len
        ldx #<fs_full_name_buf
        ldy #>fs_full_name_buf
        jsr KERNAL_SETNAM
        jsr KERNAL_OPEN
        bcs _for_err
        ldx #1
        jsr KERNAL_CHKIN
        bcs _for_close_err
        clc
        rts
_for_close_err:
        jsr KERNAL_CLRCHN
        lda #1
        jsr KERNAL_CLOSE
_for_err:
        lda #1
        sta file_load_status
        sec
        rts

file_close_read:
        jsr KERNAL_CLRCHN
        lda #1
        jsr KERNAL_CLOSE
        clc
        rts

;---------------------------------------------------------------------------------------
; file_scratch_file
; fs_full_name_buf contains a DOS command such as "S0:ART.IFF".
;---------------------------------------------------------------------------------------
file_scratch_file:
        lda #0
        sta file_save_status
        sta $90
        lda #$00
        ldx #$00
        jsr KERNAL_SETBNK
        lda #15
        ldx file_req_drive
        ldy #15
        jsr KERNAL_SETLFS
        lda fs_full_name_len
        ldx #<fs_full_name_buf
        ldy #>fs_full_name_buf
        jsr KERNAL_SETNAM
        jsr KERNAL_OPEN
        php
        lda #15
        jsr KERNAL_CLOSE
        plp
        bcs _fsf_err
        clc
        rts
_fsf_err:
        lda #1
        sta file_save_status
        sec
        rts

;---------------------------------------------------------------------------------------
; Name building: <base>.iff,p,r / S0:<base>.iff. The IFF worker has its own writer
; name builder because it uses PRG I/O for LOADIFF-compatible files.
;---------------------------------------------------------------------------------------
file_build_pic_read_name:
        lda #'.'
        sta fs_ext_buf
        lda #'i'
        sta fs_ext_buf+1
        lda #'f'
        sta fs_ext_buf+2
        lda #'f'
        sta fs_ext_buf+3
        lda #0
        sta fs_ext_buf+4
        bra file_build_read_full_name

file_build_read_full_name:
        ldx #0
        ldy #0
_fbr_base_loop:
        cpy file_name_len
        bcs _fbr_ext
        lda file_name_buf,y
        sta fs_full_name_buf,x
        inx
        iny
        bra _fbr_base_loop

_fbr_ext:
        ldy #0
_fbr_ext_loop:
        lda fs_ext_buf,y
        beq _fbr_suffix
        sta fs_full_name_buf,x
        inx
        iny
        bra _fbr_ext_loop

_fbr_suffix:
        ldy #0
_fbr_suffix_loop:
        lda fs_read_suffix,y
        beq _fbr_done
        sta fs_full_name_buf,x
        inx
        iny
        bra _fbr_suffix_loop
_fbr_done:
        stx fs_full_name_len
        lda #0
        sta fs_full_name_buf,x
        rts

file_build_pic_scratch_name:
        lda #'.'
        sta fs_ext_buf
        lda #'i'
        sta fs_ext_buf+1
        lda #'f'
        sta fs_ext_buf+2
        lda #'f'
        sta fs_ext_buf+3
        lda #0
        sta fs_ext_buf+4
        bra file_build_scratch_full_name

file_build_scratch_full_name:
        ldx #0
        ldy #0
_fbs_prefix:
        lda fs_scratch_prefix,y
        beq _fbs_base
        sta fs_full_name_buf,x
        inx
        iny
        bra _fbs_prefix

_fbs_base:
        ldy #0
_fbs_base_loop:
        cpy file_name_len
        bcs _fbs_ext
        lda file_name_buf,y
        sta fs_full_name_buf,x
        inx
        iny
        bra _fbs_base_loop

_fbs_ext:
        ldy #0
_fbs_ext_loop:
        lda fs_ext_buf,y
        beq _fbs_done
        sta fs_full_name_buf,x
        inx
        iny
        bra _fbs_ext_loop
_fbs_done:
        stx fs_full_name_len
        lda #0
        sta fs_full_name_buf,x
        rts

fs_scratch_prefix: .byte $53, $30, $3A, 0 ; DOS command "S0:"
fs_read_suffix: .text ",p,r", 0
fs_dir_name:    .text "$", 0

fs_ext_buf:        .fill 5, 0
fs_full_name_len:  .byte 0
fs_full_name_buf:  .fill 24, 0
fs_byte:           .byte 0
file_dir_count:    .byte 0
file_dir_status:   .byte 0
file_dir_buf:      .fill FILE_DIR_MAX * FILE_DIR_ENTRY_LEN, 0
fs_dir_tmp:        .fill FILE_DIR_ENTRY_LEN, 0
fs_dir_tmp_len:    .byte 0
fs_dir_idx:        .byte 0
fs_dir_link:       .byte 0
fs_dir_byte:       .byte 0
fs_dir_eof:        .byte 0
fs_dir_in_quote:   .byte 0
fs_dir_got_name:   .byte 0
fs_dir_first_line: .byte 0
