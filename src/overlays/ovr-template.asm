;=======================================================================================
; DeluxePaint 65 overlay template.
;
; Assemble as a standalone PRG after the resident build has produced
; target/main.lbl. The resident invoker copies this PRG body into
; OVR_WINDOW_ADDR ($A000) and jumps to the first byte. Keep the entry point at
; the top of the overlay unless the invoker is updated to jump elsewhere.
;=======================================================================================

        .cpu "45gs02"

        ; Import resident symbols from the main paint program, following the
        ; mega-simcity overlay convention.
        .include "../../target/main.lbl"

        * = OVR_WINDOW_ADDR

;---------------------------------------------------------------------------------------
; ovr_template_main
; Entry point. Replace this with a real modal overlay body.
;---------------------------------------------------------------------------------------
ovr_template_main:
        rts

        .cerror * > OVR_WINDOW_ADDR + OVR_WINDOW_SIZE, "paint overlay exceeds OVR_WINDOW_SIZE"
        ; Pad to a full window so the boot loader's fixed-size copy from the
        ; staging buffer never DMAs stale bytes after the overlay body.
        .fill OVR_WINDOW_ADDR + OVR_WINDOW_SIZE - *, 0
