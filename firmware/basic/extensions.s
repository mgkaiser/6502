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


MGK_CATALOG:
        jmp $ffe2

; Parse string expression into uppercase padded 8.3 name.
mgk_filename:
 jsr FRMEVL
 jsr FRESTR
 cmp #1
 bcs :+
 jmp IQERR
:
 cmp #13
 bcc :+
 jmp IQERR
:
 sta $7c8e
 ldx #10
 lda #' '
@pad:
 sta $7c20,x
 dex
 bpl @pad
 ldy #0
 ldx #0
 lda (INDEX),y
 cmp #'.'
 bne @next
 lda $7c8e
 cmp #1
 beq @special
 cmp #2
 bne @bad
 iny
 lda (INDEX),y
 cmp #'.'
 bne @bad
 sta $7c21
@special:
 lda #'.'
 sta $7c20
 rts
@next:
 lda (INDEX),y
 cmp #'.'
 beq @dot
 cmp #'0'
 bcc @bad
 cmp #'9'+1
 bcc @char
 and #$df
 cmp #'A'
 bcc @bad
 cmp #'Z'+1
 bcs @bad
@char:
 cpx #11
 bcs @bad
 pha
 lda $7c8f
 bne @extok
 cpx #8
 bcs @popbad
@extok:
 pla
@store:
 sta $7c20,x
 inx
 iny
 cpy $7c8e
 bne @next
 rts
@dot:
 cpx #0
 beq @bad
 lda $7c8f
 bne @bad
 inc $7c8f
 ldx #8
 iny
 cpy $7c8e
 bne @next
 jmp @bad
@popbad:
 pla
@bad:
 jmp IQERR
mgk_file_args:
 lda #0
 sta $7c8f
 jsr mgk_filename
 lda $7c20
 cmp #'.'
 beq mgk_disk_error
 lda TXTTAB
 sta $7c80
 lda TXTTAB+1
 sta $7c81
 rts
MGK_SAVE:
 jsr mgk_file_args
 sec
 lda VARTAB
 sbc TXTTAB
 sta $7c82
 lda VARTAB+1
 sbc TXTTAB+1
 sta $7c83
 jsr $ffe5
 bcs mgk_disk_error
 rts
MGK_LOAD:
 jsr mgk_file_args
 sec
 lda MEMSIZ
 sbc TXTTAB
 sta $7c82
 lda MEMSIZ+1
 sbc TXTTAB+1
 sta $7c83
 jsr $ffe8
 bcs mgk_disk_error
 lda $7c80
 sta VARTAB
 lda $7c81
 sta VARTAB+1
 jmp CLEAR
mgk_disk_error:
 jmp IQERR

MGK_DELETE:
 lda #0
 beq mgk_dir_command
MGK_MKDIR:
 lda #1
 bne mgk_dir_command
MGK_CHDIR:
 lda #2
 bne mgk_dir_command
MGK_RMDIR:
 lda #3
mgk_dir_command:
 pha
 lda #0
 sta $7c8f
 jsr mgk_filename
 pla
 jsr $fff4
 bcs mgk_disk_error
 rts

; Parameterless extension function, appended token preserves legacy ABI.
MGK_GET:
        lda $7ff9
        and #1
        beq @empty
        lda $7ff8
        pha
        lda #1
        jsr STRSPA
        pla
        ldy #0
        sta (FAC+1),y
        jmp @finish
@empty:
        lda #0
        sta FAC
        sta FAC+1
        sta FAC+2
@finish:
        jsr PUTNEW
        jmp CHRGET

; BPEEK(bank,offset), BPOKE bank,offset,value. Banks numbered 0/1.
mgk_bargs:
 jsr GETBYT
 cpx #2
 bcc :+
 jmp IQERR
:
 txa
 ora #$80
 pha
 jsr CHKCOM
 jsr FRMNUM
 jsr mgk_addr
 lda $020a
 bne @bad
 lda $0209
 cmp #$40
 bcs @bad
 pla
 rts
@bad:
 pla
 jmp IQERR
MGK_BPEEK:
 jsr CHRGET
 jsr CHKOPN
 jsr mgk_bargs
 pha
 jsr CHKCLS
 pla
 ldx $0208
 ldy $0209
 jsr $f000
 tay
 jmp SNGFLT
MGK_BPOKE:
 jsr mgk_bargs
 pha
 lda $0208
 pha
 lda $0209
 pha
 jsr COMBYTE
 stx $0210
 pla
 tay
 pla
 tax
 pla
 jmp $f003
