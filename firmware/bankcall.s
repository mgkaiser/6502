; Included in fixed console ROM.
; A=bank, X=entry index (0..), currently entry 0 at $8000.
; Calls preserve caller bank; return A/X/Y from callee.
bankcall:
        pha
        lda $7ffd
        sta $020b
        pla
        sta $7ffd
        jsr $8000
        pha
        lda $020b
        sta $7ffd
        pla
        rts
