; Fixed ROM trampoline. A=bank, X=entry index (currently zero).
; Preserve callee A, X, Y and status, restore caller bank from stack.
bankcall:
        sta $020b
        lda $7ffd
        pha
        lda $020b
        sta $7ffd
        jsr $8000
        php
        pha
        phx
        tsx
        lda $0104,x
        sta $7ffd
        plx
        pla
        plp
        ; Remove saved bank without changing returned registers or flags.
        ; Use a fixed scratch byte for A and preserve status.
        sta $020b
        php
        pla
        sta $020c
        pla
        lda $020c
        pha
        lda $020b
        plp
        rts

; USR diagnostic: preserve BASIC FAC and all caller registers/status.
; Return the input numeric argument unchanged; result at $7c70.
banktest:
        php
        pha
        phx
        phy
        lda #2
        ldx #0
        jsr bankcall
        sta $7c70
        bcc @status
        lda #$ff
        sta $7c70
@status:
        lda $7ffd
        sta $7c71
        ply
        plx
        pla
        plp
        rts
