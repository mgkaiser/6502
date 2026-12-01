.segment "CODE"
MGK_CLS:
        jmp $ffd0
MGK_COLOR:
        jsr GETBYT
        txa
        pha
        jsr COMBYTE
        pla
        jmp $ffd3
MGK_LOCATE:
        jsr GETBYT
        cpx #32
        bcs mgk_bad
        txa
        pha
        jsr COMBYTE
        cpx #30
        bcs mgk_bad
        pla
        jmp $ffd6
mgk_bad:
        jmp IQERR
; Convert numeric FAC to unsigned 18-bit VRAM address.
mgk_addr:
        lda FACSIGN
        bmi mgk_bad
        lda FAC
        cmp #$93
        bcs mgk_bad
        jsr QINT
        lda FAC_LAST
        sta $0208
        lda FAC_LAST-1
        sta $0209
        lda FAC_LAST-2
        sta $020a
        rts
mgk_setaddr:
        lda #1
        sta $7ff4
        lda $0208
        sta $7ff0
        lda $0209
        sta $7ff1
        lda $020a
        sta $7ff2
        rts
MGK_VPOKE:
        jsr FRMNUM
        jsr mgk_addr
        ; Preserve address across evaluation of nested VPEEK.
        lda $0208
        pha
        lda $0209
        pha
        lda $020a
        pha
        jsr COMBYTE
        pla
        sta $020a
        pla
        sta $0209
        pla
        sta $0208
        jsr mgk_setaddr
        stx $7ff3
        rts
MGK_VPEEK:
        jsr mgk_addr
        jsr mgk_setaddr
        lda $7ff3
        tay
        jmp SNGFLT
MGK_DEMO:
        jmp $ffd9

; Literal confirmation only; CHRGET advances past each character.
MGK_FORMAT:
 pha
 lda #'P'
 jsr $ffee
 pla
 cmp #$22
 bne @bad
 jsr CHRGET
 cmp #'Y'
 bne @bad
 jsr CHRGET
 cmp #'E'
 bne @bad
 jsr CHRGET
 cmp #'S'
 bne @bad
 jsr CHRGET
 cmp #$22
 bne @bad
 jsr CHRGET
 bne @bad
 lda #'B'
 jsr $ffee
 ldx #0
 jsr $ffdf
 bcs @bad
 rts
@bad:
 jmp IQERR
MGK_CATALOG:
 lda #'B'
 jsr $ffee
 ldx #1
 jsr $ffdf
 bcs @bad
@next:
 ldx #2
 jsr $ffdf
 bcs @end
 ldx #0
@name:
 lda $7c30,x
 jsr $ffee
 inx
 cpx #8
 bne @name
 lda #'.'
 jsr $ffee
@ext:
 lda $7c30,x
 jsr $ffee
 inx
 cpx #11
 bne @ext
 lda #13
 jsr $ffee
 jmp @next
@end:
 cmp #$e2
 bne @bad
 rts
@bad:
 jmp IQERR

; FRE(1/2) report unallocated bank capacity until managed heaps exist.
; Preserve traditional FRE for strings and all other numeric arguments.
MGK_FRE:
 lda VALTYP
 bne @legacy
 lda FACSIGN
 bmi @legacy
 lda FAC
 cmp #$81
 beq @one
 cmp #$82
 bne @legacy
@one:
 ; QINT converts the FAC; compare exact integers using mantissa first.
 lda FAC+1
 and #$7f
 bne @legacy
 lda FAC+2
 ora FAC+3
 bne @legacy
 lda #$40
 ldy #0
 jmp GIVAYF
@legacy:
 jmp FRE
