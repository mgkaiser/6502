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

; Fixed-ROM storage dispatch: X=0 format, 1 mount, 2 next entry.
.export diskcall
diskcall:
 lda #'D'
 jsr $ffee
 lda $7ffd
 pha
 lda #2
 sta $7ffd
 lda #'2'
 jsr $ffee
 cpx #0
 beq @format
 cpx #1
 beq @mount
 jsr $801b
 bra @return
@format:
 jsr $8024
 bra @return
@mount:
 jsr $8009
 bcs @return
 jsr $8018
@return:
 php
 tay
 pla
 tax
 pla
 sta $7ffd
 phx
 tya
 plp
 rts
