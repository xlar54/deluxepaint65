;=======================================================================================
; paint/files.asm - Picture save/load plumbing.
;
; Current M1 file format is intentionally simple and fixed-size:
;   <name>.pic  raw 8bpp visible-canvas scanlines, x=0..295, y=10..199
;               (296 * 190 = 56240 bytes, no header)
;   <name>.pal  raw VIC-IV palette bytes: red[256], green[256], blue[256]
;               (768 bytes, no header)
;=======================================================================================

; Pictures are the FULL 320x200 page (the DPaint model). Pixels beneath a
; visible panel are sourced from / loaded into the Attic panel saves, so panel
; chrome is never baked into a file and a load never disturbs the chrome.
PIC_VISIBLE_X0      = 0
PIC_VISIBLE_Y0      = 0
PIC_VISIBLE_W       = SCREEN_W
PIC_VISIBLE_H       = SCREEN_H
PIC_VISIBLE_X_END   = PIC_VISIBLE_X0 + PIC_VISIBLE_W

;---------------------------------------------------------------------------------------
; picture_save_visible - save current visible picture area and palette.
; Uses file_name_buf/file_name_len and file_req_drive from the file requester.
; Returns carry clear on success, carry set on error. file_save_status mirrors this.
;---------------------------------------------------------------------------------------
picture_save_visible:
        lda #1
        sta file_save_status
        lda file_name_len
        beq _psv_fail

        cli
        jsr file_build_pic_name
        jsr file_open_write
        bcs _psv_fail_sei
        jsr file_write_picture
        jsr file_close_write
        lda file_save_status
        bne _psv_fail_sei

        jsr file_build_pal_name
        jsr file_open_write
        bcs _psv_fail_sei
        jsr file_write_palette
        jsr file_close_write
        lda file_save_status
        bne _psv_fail_sei

        sei
        lda #0
        sta file_save_status
        clc
        rts

_psv_fail_sei:
        sei
_psv_fail:
        lda #1
        sta file_save_status
        sec
        rts

;---------------------------------------------------------------------------------------
; picture_load_visible - load current visible picture area and optional palette.
; Loads <name>.pic first. If <name>.pal opens, it is loaded too; otherwise the
; default system palette is restored.
; Returns carry clear on picture success, carry set on missing/bad .pic.
;---------------------------------------------------------------------------------------
picture_load_visible:
        lda #1
        sta file_load_status
        lda file_name_len
        beq _plv_fail

        cli
        jsr file_build_pic_read_name
        jsr file_open_read
        bcs _plv_fail_sei
        jsr file_read_picture
        jsr file_close_read

        ; Palette is optional: failed open/read -> default palette.
        jsr file_build_pal_read_name
        jsr file_open_read
        bcc _plv_read_pal
        jsr restore_default_palette
        bra _plv_ok

_plv_read_pal:
        jsr file_read_palette
        jsr file_close_read

_plv_ok:
        sei
        lda #0
        sta file_load_status
        clc
        rts

_plv_fail_sei:
        sei
_plv_fail:
        lda #1
        sta file_load_status
        sec
        rts

;---------------------------------------------------------------------------------------
; picture_delete_files - delete <name>.pic and optional <name>.pal from file_req_drive.
; Returns carry clear on success, carry set when the .pic is missing or DOS won't accept
; the command. The .pal scratch is best-effort because older files may not have one.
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

        jsr file_build_pal_scratch_name
        jsr file_scratch_file            ; optional companion file; ignore missing .pal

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
; file_dir_load - read the selected drive directory and keep the first visible .pic files.
; The CBM directory stream is a BASIC listing. Each line contains a quoted filename; we
; parse those names and retain entries ending in ".pic" for the requester list.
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
        cmp #$43                        ; ASCII 'C'
        bne _fdip_no
        dex
        lda fs_dir_tmp,x
        jsr file_dir_upper
        cmp #$49                        ; ASCII 'I'
        bne _fdip_no
        dex
        lda fs_dir_tmp,x
        jsr file_dir_upper
        cmp #$50                        ; ASCII 'P'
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
; file_dir_select - A = visible directory row. Copies that .pic base name to file_name_buf.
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
        cmp #'.'                        ; strip the .pic extension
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
; file_pic_exists - current file_name_buf + ".pic" exists on file_req_drive?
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
; file_open_write / file_close_write
; fs_full_name_buf contains a CBM DOS write name such as "@0:ART.PIC,S,W".
;---------------------------------------------------------------------------------------
file_open_write:
        lda #0
        sta file_save_status
        sta $90                         ; KERNAL I/O status
        lda #$00
        ldx #$00
        jsr KERNAL_SETBNK               ; data bank 0, filename bank 0
        lda #1
        ldx file_req_drive
        ldy #1
        jsr KERNAL_SETLFS
        lda fs_full_name_len
        ldx #<fs_full_name_buf
        ldy #>fs_full_name_buf
        jsr KERNAL_SETNAM
        jsr KERNAL_OPEN
        bcs _fow_err
        ldx #1
        jsr KERNAL_CHKOUT
        bcs _fow_close_err
        clc
        rts
_fow_close_err:
        jsr KERNAL_CLRCHN
        lda #1
        jsr KERNAL_CLOSE
_fow_err:
        lda #1
        sta file_save_status
        sec
        rts

file_close_write:
        jsr KERNAL_CLRCHN
        lda #1
        jsr KERNAL_CLOSE
        lda $90
        beq _fcw_ok
        lda #1
        sta file_save_status
        sec
        rts
_fcw_ok:
        clc
        rts

;---------------------------------------------------------------------------------------
; file_open_read / file_close_read
; fs_full_name_buf contains a CBM DOS read name such as "ART.PIC,S,R".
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
; fs_full_name_buf contains a DOS command such as "S0:ART.PIC".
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
; Name building: @0:<base>.pic,s,w / @0:<base>.pal,s,w
; The directory filename remains <= 16 chars because base is capped at 12.
;---------------------------------------------------------------------------------------
file_build_pic_name:
        lda #'.'
        sta fs_ext_buf
        lda #'p'
        sta fs_ext_buf+1
        lda #'i'
        sta fs_ext_buf+2
        lda #'c'
        sta fs_ext_buf+3
        lda #0
        sta fs_ext_buf+4
        bra file_build_full_name

file_build_pal_name:
        lda #'.'
        sta fs_ext_buf
        lda #'p'
        sta fs_ext_buf+1
        lda #'a'
        sta fs_ext_buf+2
        lda #'l'
        sta fs_ext_buf+3
        lda #0
        sta fs_ext_buf+4

file_build_full_name:
        ldx #0
        ldy #0
_fbn_prefix:
        lda fs_prefix,y
        beq _fbn_base
        sta fs_full_name_buf,x
        inx
        iny
        bra _fbn_prefix

_fbn_base:
        ldy #0
_fbn_base_loop:
        cpy file_name_len
        bcs _fbn_ext
        lda file_name_buf,y
        sta fs_full_name_buf,x
        inx
        iny
        bra _fbn_base_loop

_fbn_ext:
        ldy #0
_fbn_ext_loop:
        lda fs_ext_buf,y
        beq _fbn_suffix
        sta fs_full_name_buf,x
        inx
        iny
        bra _fbn_ext_loop

_fbn_suffix:
        ldy #0
_fbn_suffix_loop:
        lda fs_suffix,y
        beq _fbn_done
        sta fs_full_name_buf,x
        inx
        iny
        bra _fbn_suffix_loop
_fbn_done:
        stx fs_full_name_len
        lda #0
        sta fs_full_name_buf,x
        rts

file_build_pic_read_name:
        lda #'.'
        sta fs_ext_buf
        lda #'p'
        sta fs_ext_buf+1
        lda #'i'
        sta fs_ext_buf+2
        lda #'c'
        sta fs_ext_buf+3
        lda #0
        sta fs_ext_buf+4
        bra file_build_read_full_name

file_build_pal_read_name:
        lda #'.'
        sta fs_ext_buf
        lda #'p'
        sta fs_ext_buf+1
        lda #'a'
        sta fs_ext_buf+2
        lda #'l'
        sta fs_ext_buf+3
        lda #0
        sta fs_ext_buf+4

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
        lda #'p'
        sta fs_ext_buf+1
        lda #'i'
        sta fs_ext_buf+2
        lda #'c'
        sta fs_ext_buf+3
        lda #0
        sta fs_ext_buf+4
        bra file_build_scratch_full_name

file_build_pal_scratch_name:
        lda #'.'
        sta fs_ext_buf
        lda #'p'
        sta fs_ext_buf+1
        lda #'a'
        sta fs_ext_buf+2
        lda #'l'
        sta fs_ext_buf+3
        lda #0
        sta fs_ext_buf+4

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

;---------------------------------------------------------------------------------------
; Picture writer: serialize visible pixels as linear scanlines.
;---------------------------------------------------------------------------------------
file_write_picture:
        lda #0
        sta file_save_status
        jsr file_begin_pixel_io
        lda #PIC_VISIBLE_Y0
        sta fs_y
        lda #PIC_VISIBLE_H
        sta fs_rows_left

_fwp_row_loop:
        lda #<PIC_VISIBLE_X0
        sta fs_x
        lda #>PIC_VISIBLE_X0
        sta fs_x+1

_fwp_pix_loop:
        php
        sei
        jsr pic_page_read
        sta fs_byte
        plp

        lda fs_byte
        jsr file_emit_byte
        lda file_save_status
        bne _fwp_done

        jsr file_advance_x
        bcc _fwp_pix_loop

        inc fs_y
        dec fs_rows_left
        bne _fwp_row_loop

_fwp_done:
        jsr file_end_pixel_io
        lda file_save_status
        beq _fwp_ok
        sec
        rts
_fwp_ok:
        clc
        rts

;---------------------------------------------------------------------------------------
; Picture reader: deserialize raw visible scanlines into the current framebuffer.
;---------------------------------------------------------------------------------------
file_read_picture:
        lda #0
        sta file_load_status
        jsr file_begin_pixel_io
        lda #PIC_VISIBLE_Y0
        sta fs_y
        lda #PIC_VISIBLE_H
        sta fs_rows_left

_frp_row_loop:
        lda #<PIC_VISIBLE_X0
        sta fs_x
        lda #>PIC_VISIBLE_X0
        sta fs_x+1

_frp_pix_loop:
        jsr KERNAL_CHRIN
        sta fs_byte

        php
        sei
        lda fs_byte
        jsr pic_page_write
        plp

        jsr file_advance_x
        bcc _frp_pix_loop

        inc fs_y
        dec fs_rows_left
        bne _frp_row_loop
        jsr file_end_pixel_io
        clc
        rts

;---------------------------------------------------------------------------------------
; Full-page pixel access for save/load. While a panel is visible, the page strip
; beneath it lives in its Attic panel save (paint/panels.asm), so those pixels
; are read/written THERE; everything else goes through the screen page.
;---------------------------------------------------------------------------------------
pic_page_read:
        jsr pic_strip_ptr
        bcc _ppr_screen
        ldz #0
        lda [PTR],z
        rts
_ppr_screen:
        lda fs_x
        sta plot_x
        lda fs_x+1
        sta plot_x+1
        lda fs_y
        sta plot_y
        jmp canvas_get_pixel

pic_page_write:
        sta pic_col
        jsr pic_strip_ptr
        bcc _ppw_screen
        ldz #0
        lda pic_col
        sta [PTR],z
        rts
_ppw_screen:
        lda fs_x
        sta plot_x
        lda fs_x+1
        sta plot_x+1
        lda fs_y
        sta plot_y
        lda pic_col
        sta plot_col
        jmp canvas_plot

;---------------------------------------------------------------------------------------
; pic_strip_ptr - if (fs_x, fs_y) lies beneath a VISIBLE panel, aim PTR at that
; pixel's byte inside the Attic panel save and return carry set; carry clear
; means the pixel is live on the screen page. Strip layouts must match the DMA
; copies in paint/panels.asm:
;   bar     = page cell row 0 packed linearly: (x/8)*64 + y*8 + (x&7)
;   toolbox = cell rows 1-24, cell cols 37-39, 192 bytes per cell row:
;             (row-1)*192 + (col-37)*64 + (y&7)*8 + (x&7)
;---------------------------------------------------------------------------------------
pic_strip_ptr:
        lda bar_hidden
        bne _psp_tools
        lda fs_y
        cmp #TITLEBAR_H
        bcs _psp_tools
        ; --- beneath the visible title bar ---
        lda fs_x                ; (x & ~7) * 8 = byte offset of the pixel's cell
        and #$F8
        sta PTR
        lda fs_x+1
        sta PTR+1
        ldx #3
_psp_b8:
        asl PTR
        rol PTR+1
        dex
        bne _psp_b8
        lda fs_y                ; + y*8 + (x&7)  (max 63, no carry between adds)
        asl
        asl
        asl
        sta pic_tmp
        lda fs_x
        and #7
        clc
        adc pic_tmp
        clc
        adc PTR
        sta PTR
        lda PTR+1
        adc #0
        sta PTR+1               ; ATTIC_PANEL_BAR_ADDR is 0 - nothing to add
        bra _psp_attic

_psp_tools:
        lda tools_hidden
        bne _psp_no
        lda fs_x+1
        beq _psp_no             ; x < 256: on-screen canvas
        lda fs_x
        cmp #<(CANVAS_X1+1)
        bcc _psp_no             ; x < 296
        lda fs_y
        cmp #TITLEBAR_H
        bcc _psp_no             ; toolbox chrome starts below the bar row
        ; --- beneath the visible toolbox ---
        lda fs_y
        lsr
        lsr
        lsr                     ; cell row 1..24
        sec
        sbc #1
        sta pic_off             ; (row-1) * 192 = (row-1)*64*3
        lda #0
        sta pic_off+1
        ldx #6
_psp_t64:
        asl pic_off
        rol pic_off+1
        dex
        bne _psp_t64
        lda pic_off
        sta pic_tmp
        lda pic_off+1
        sta pic_tmp2
        asl pic_off
        rol pic_off+1
        clc
        lda pic_off
        adc pic_tmp
        sta pic_off
        lda pic_off+1
        adc pic_tmp2
        sta pic_off+1
        lda fs_x                ; (cellcol-37)*64: x = 296..319 -> cell 37..39
        lsr
        lsr
        lsr
        clc
        adc #32                 ; x>>3 for x >= 256
        sec
        sbc #37                 ; 0..2
        asl
        asl
        asl
        asl
        asl
        asl                     ; *64, max 128
        sta pic_tmp
        lda fs_y                ; + (y&7)*8
        and #7
        asl
        asl
        asl
        clc
        adc pic_tmp
        sta pic_tmp
        lda fs_x                ; + (x&7) -> in-row offset, max 191
        and #7
        clc
        adc pic_tmp
        clc
        adc pic_off
        sta PTR
        lda pic_off+1
        adc #0
        sta PTR+1
        clc
        lda PTR
        adc #<ATTIC_PANEL_TOOLS_ADDR
        sta PTR
        lda PTR+1
        adc #>ATTIC_PANEL_TOOLS_ADDR
        sta PTR+1

_psp_attic:
        lda #ATTIC_PANEL_BANK
        sta PTR+2
        lda #(ATTIC_PANEL_MB >> 4)
        sta PTR+3
        sec
        rts
_psp_no:
        clc
        rts

pic_col:        .byte 0
pic_tmp:        .byte 0
pic_tmp2:       .byte 0
pic_off:        .word 0

file_advance_x:
        inc fs_x
        bne _fax_cmp
        inc fs_x+1
_fax_cmp:
        lda fs_x+1
        cmp #>PIC_VISIBLE_X_END
        bcc _fax_more
        bne _fax_done
        lda fs_x
        cmp #<PIC_VISIBLE_X_END
        bcc _fax_more
_fax_done:
        sec
        rts
_fax_more:
        clc
        rts

file_begin_pixel_io:
        lda mag_suppress
        sta fs_saved_mag_suppress
        lda clip_enable
        sta fs_saved_clip_enable
        lda #1
        sta mag_suppress
        lda #0
        sta clip_enable
        rts

file_end_pixel_io:
        lda fs_saved_mag_suppress
        sta mag_suppress
        lda fs_saved_clip_enable
        sta clip_enable
        rts

;---------------------------------------------------------------------------------------
; Palette writer: red[256], green[256], blue[256].
;---------------------------------------------------------------------------------------
file_write_palette:
        lda #0
        sta file_save_status
        sta fs_pal_idx
_fwpal_r:
        ldx fs_pal_idx
        lda $D100,x
        jsr file_emit_byte
        lda file_save_status
        bne _fwpal_done
        inc fs_pal_idx
        bne _fwpal_r

        lda #0
        sta fs_pal_idx
_fwpal_g:
        ldx fs_pal_idx
        lda $D200,x
        jsr file_emit_byte
        lda file_save_status
        bne _fwpal_done
        inc fs_pal_idx
        bne _fwpal_g

        lda #0
        sta fs_pal_idx
_fwpal_b:
        ldx fs_pal_idx
        lda $D300,x
        jsr file_emit_byte
        lda file_save_status
        bne _fwpal_done
        inc fs_pal_idx
        bne _fwpal_b

_fwpal_done:
        lda file_save_status
        beq _fwpal_ok
        sec
        rts
_fwpal_ok:
        clc
        rts

;---------------------------------------------------------------------------------------
; Palette reader: red[256], green[256], blue[256].
;---------------------------------------------------------------------------------------
file_read_palette:
        lda #0
        sta file_load_status
        sta fs_pal_idx
_frpal_r:
        jsr KERNAL_CHRIN
        ldx fs_pal_idx
        sta $D100,x
        inc fs_pal_idx
        bne _frpal_r

        lda #0
        sta fs_pal_idx
_frpal_g:
        jsr KERNAL_CHRIN
        ldx fs_pal_idx
        sta $D200,x
        inc fs_pal_idx
        bne _frpal_g

        lda #0
        sta fs_pal_idx
_frpal_b:
        jsr KERNAL_CHRIN
        ldx fs_pal_idx
        sta $D300,x
        inc fs_pal_idx
        bne _frpal_b
        jsr restore_ui_palette
        clc
        rts

file_emit_byte:
        jsr KERNAL_CHROUT
        lda $90
        beq _feb_ok
        lda #1
        sta file_save_status
_feb_ok:
        rts

fs_prefix:      .text "@0:", 0
fs_scratch_prefix: .byte $53, $30, $3A, 0 ; DOS command "S0:"
fs_suffix:      .text ",s,w", 0
fs_read_suffix: .text ",s,r", 0
fs_dir_name:    .text "$", 0

fs_ext_buf:        .fill 5, 0
fs_full_name_len:  .byte 0
fs_full_name_buf:  .fill 24, 0
fs_x:              .word 0
fs_y:              .byte 0
fs_rows_left:      .byte 0
fs_byte:           .byte 0
fs_saved_mag_suppress: .byte 0
fs_saved_clip_enable:  .byte 0
fs_pal_idx:        .byte 0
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
