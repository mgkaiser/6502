.segment "MGKEXT"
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
        sta $bff4
        lda $0208
        sta $bff0
        lda $0209
        sta $bff1
        lda $020a
        sta $bff2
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
        stx $bff3
        rts
MGK_VPEEK:
        jsr mgk_addr
        jsr mgk_setaddr
        lda $bff3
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
 sta $bc8e
 ldx #10
 lda #' '
@pad:
 sta $bc20,x
 dex
 bpl @pad
 ldy #0
 ldx #0
 lda (INDEX),y
 cmp #'.'
 bne @next
 lda $bc8e
 cmp #1
 beq @special
 cmp #2
 bne @bad
 iny
 lda (INDEX),y
 cmp #'.'
 bne @bad
 sta $bc21
@special:
 lda #'.'
 sta $bc20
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
 lda $bc8f
 bne @extok
 cpx #8
 bcs @popbad
@extok:
 pla
@store:
 sta $bc20,x
 inx
 iny
 cpy $bc8e
 bne @next
 rts
@dot:
 cpx #0
 beq @bad
 lda $bc8f
 bne @bad
 inc $bc8f
 ldx #8
 iny
 cpy $bc8e
 bne @next
 jmp @bad
@popbad:
 pla
@bad:
 jmp IQERR
mgk_file_args:
 lda #0
 sta $bc8f
 jsr mgk_filename
 lda $bc20
 cmp #'.'
 beq mgk_disk_error
 lda TXTTAB
 sta $bc80
 lda TXTTAB+1
 sta $bc81
 rts
MGK_SAVE:
 jsr mgk_file_args
 sec
 lda VARTAB
 sbc TXTTAB
 sta $bc82
 lda VARTAB+1
 sbc TXTTAB+1
 sta $bc83
 jsr $ffe5
 bcs mgk_disk_error
 rts
MGK_LOAD:
 jsr mgk_file_args
 sec
 lda MEMSIZ
 sbc TXTTAB
 sta $bc82
 lda MEMSIZ+1
 sbc TXTTAB+1
 sta $bc83
 jsr $ffe8
 bcs mgk_disk_error
 lda $bc80
 sta VARTAB
 lda $bc81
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
 sta $bc8f
 jsr mgk_filename
 pla
 jsr $fff4
 bcs mgk_disk_error
 rts

; Parameterless extension function, appended token preserves legacy ABI.
MGK_GET:
        lda $bff9
        and #1
        beq @empty
        lda $bff8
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
MGK_BPEEK:
MGK_BPOKE:
 jmp IQERR

; BASIC graphics workspace (below program start $0301).
gx=$0211
gy=$0212
ex=$0213
ey=$0214
gc=$0215
dx=$0216
dy=$0217
sx=$0218
sy=$0219
major=$021a
count=$021b
ax=$021c
ay=$021d
gw=$021e
gh=$021f
; Bitmap lives at $10000, separate from console maps and font.
MGK_MODE:
 jsr GETBYT
 cpx #3
 bcc :+
 jmp IQERR
:
 lda #0
 sta $bfff
 sta $bffe
 lda #1
 sta $bfff
 lda #0
 sta $bffe
 lda #2
 sta $bfff
 lda #1
 sta $bffe
 lda #$15
 sta $bfff
 lda #0
 sta $bffe
 lda #$16
 sta $bfff
 lda #0
 sta $bffe
 lda #$17
 sta $bfff
 lda #0
 sta $bffe
 lda #$18
 sta $bfff
 lda #0
 sta $bffe
 stx $bff5
 rts
gfx_y:
 cpx #240
 bcc :+
 jmp IQERR
:
 rts
gfx_xy:
 jsr GETBYT
 stx gx
 jsr COMBYTE
 jsr gfx_y
 stx gy
 rts
gfx_end:
 jsr COMBYTE
 stx ex
 jsr COMBYTE
 jsr gfx_y
 stx ey
 rts
gfx_pixel:
 lda gx
 sta $bff0
 lda gy
 sta $bff1
 lda #1
 sta $bff2
 lda gc
 sta $bff3
 rts
MGK_PLOT:
 jsr gfx_xy
 jsr COMBYTE
 stx gc
 jmp gfx_pixel
MGK_LINE:
 jsr gfx_xy
 jsr gfx_end
 jsr COMBYTE
 stx gc
 lda #1
 sta sx
 sta sy
 lda ex
 sec
 sbc gx
 bcs :+
 eor #$ff
 clc
 adc #1
 ldx #$ff
 stx sx
:
 sta dx
 lda ey
 sec
 sbc gy
 bcs :+
 eor #$ff
 clc
 adc #1
 ldx #$ff
 stx sy
:
 sta dy
 cmp dx
 bcs :+
 lda dx
:
 sta major
 sta count
 lsr
 sta ax
 sta ay
@loop:
 jsr gfx_pixel
 lda count
 beq @done
 dec count
 lda ax
 clc
 adc dx
 bcs @stepx
 cmp major
 bcc @savex
@stepx:
 sec
 sbc major
 pha
 lda gx
 clc
 adc sx
 sta gx
 pla
@savex:
 sta ax
 lda ay
 clc
 adc dy
 bcs @stepy
 cmp major
 bcc @savey
@stepy:
 sec
 sbc major
 pha
 lda gy
 clc
 adc sy
 sta gy
 pla
@savey:
 sta ay
 jmp @loop
@done:
 rts
; Absolute pixel scroll, 0..255 X, 0..239 Y.
MGK_SCROLL:
 jsr gfx_xy
 lda #$15
 sta $bfff
 lda gx
 sta $bffe
 lda #$16
 sta $bfff
 lda #0
 sta $bffe
 lda #$17
 sta $bfff
 lda gy
 sta $bffe
 lda #$18
 sta $bfff
 lda #0
 sta $bffe
 rts
; Forward rectangular bitmap copy; reject out-of-bounds rectangles.
MGK_BLIT:
 jsr gfx_xy
 jsr gfx_end
 jsr COMBYTE
 stx gw
 jsr COMBYTE
 stx gh
 lda gw
 beq @bad
 lda gh
 beq @bad
 lda gw
 sec
 sbc #1
 clc
 adc gx
 bcs @bad
 lda gw
 sec
 sbc #1
 clc
 adc ex
 bcs @bad
 lda gh
 sec
 sbc #1
 clc
 adc gy
 bcs @bad
 cmp #240
 bcs @bad
 lda gh
 sec
 sbc #1
 clc
 adc ey
 bcs @bad
 cmp #240
 bcs @bad
 jmp @setup
@bad:
 jmp IQERR
@setup:
 lda #$26
 sta $bfff
@wait:
 lda $bffe
 and #1
 bne @wait
 ldx #0
@regs:
 lda gfx_regs,x
 sta $bfff
 lda gfx_vals,x
 tay
 lda $0211,y
 sta $bffe
 inx
 cpx #6
 bne @regs
 ldx #0
@fixed:
 lda gfx_fixed,x
 sta $bfff
 inx
 lda gfx_fixed,x
 sta $bffe
 inx
 cpx #16
 bne @fixed
 lda #$26
 sta $bfff
 lda #1
 sta $bffe
@finish:
 lda $bffe
 and #1
 bne @finish
 rts
gfx_regs: .byte $27,$28,$2a,$2b,$2d,$2f
gfx_vals: .byte 0,1,2,3,13,14
gfx_fixed: .byte $29,1,$2c,1,$2e,0,$30,0,$31,0,$32,1,$33,0,$34,1

; Out-of-line dispatch keeps upstream relative branches in range.
MGK_DISPATCH:
 cmp #TOKEN_MGK_SPRMOVE
 bne :+
 jsr CHRGET
 jmp MGK_SPRMOVE
:
 cmp #TOKEN_MGK_SPRANIM
 bne :+
 jsr CHRGET
 jmp MGK_SPRANIM
:
 cmp #TOKEN_MGK_SPRSTOP
 bne :+
 jsr CHRGET
 jmp MGK_SPRSTOP
:
 cmp #TOKEN_MGK_SPRITE
 bne :+
 jsr CHRGET
 jmp MGK_SPRITE
:
 cmp #TOKEN_MGK_MODE
 bne :+
 jsr CHRGET
 jmp MGK_MODE
:
 cmp #TOKEN_MGK_PLOT
 bne :+
 jsr CHRGET
 jmp MGK_PLOT
:
 cmp #TOKEN_MGK_LINE
 bne :+
 jsr CHRGET
 jmp MGK_LINE
:
 cmp #TOKEN_MGK_SCROLL
 bne :+
 jsr CHRGET
 jmp MGK_SCROLL
:
 cmp #TOKEN_MGK_BLIT
 bne :+
 jsr CHRGET
 jmp MGK_BLIT
:
 cmp #TOKEN_MGK_BPOKE
 bne :+
 jsr CHRGET
 jmp MGK_BPOKE
:
 jmp MGK_LEGACY_STATEMENT

; Eight software-managed sprites; 16-byte records at $bb00.
sp=$bb00
sp_slot=$bb80
sp_x=$bb81
sp_y=$bb82
sp_t=$bb83
sp_index:
 cpx #8
 bcc :+
 jmp IQERR
:
 txa
 asl
 asl
 asl
 asl
 tax
 rts
sp_parse:
 jsr GETBYT
 jsr sp_index
 stx sp_slot
 rts
sp_xy:
 jsr sp_parse
 jsr COMBYTE
 stx sp_x
 jsr COMBYTE
 stx sp_y
 rts
MGK_SPRITE:
 jsr sp_xy
 sei
 ldx sp_slot
 lda #0
 sta sp+2,x
 lda sp_x
 sta sp,x
 lda sp_y
 sta sp+1,x
 lda #1
 sta sp+15,x
 jmp $f006
MGK_SPRMOVE:
 jsr sp_xy
 jsr COMBYTE
 cpx #0
 bne :+
 jmp IQERR
:
 stx sp_t
 sei
 ldx sp_slot
 lda #0
 sta sp+2,x
 lda sp_x
 sta sp+3,x
 sec
 sbc sp,x
 bcs :+
 eor #$ff
 clc
 adc #1
:
 sta sp+5,x
 lda sp_y
 sta sp+4,x
 sec
 sbc sp+1,x
 bcs :+
 eor #$ff
 clc
 adc #1
:
 sta sp+6,x
 lda #0
 sta sp+8,x
 sta sp+9,x
 lda sp_t
 sta sp+7,x
 sta sp+2,x
 lda #1
 sta sp+15,x
 jmp $f006
MGK_SPRSTOP:
 jsr sp_parse
 php
 sei
 lda #0
 sta sp+2,x
 sta sp+10,x
 plp
 rts
MGK_SPRANIM:
 jsr sp_xy
 lda sp_x
 cmp sp_y
 bcc :+
 beq :+
 jmp IQERR
:
 jsr COMBYTE
 cpx #0
 bne :+
 jmp IQERR
:
 stx sp_t
 sei
 ldx sp_slot
 lda #0
 sta sp+10,x
 lda sp_x
 sta sp+11,x
 sta sp+13,x
 lda sp_y
 sta sp+12,x
 lda sp_t
 sta sp+14,x
 sta sp+10,x
 lda #1
 sta sp+15,x
 jmp $f006
MGK_SPRBUSY:
 jsr CHRGET
 jsr CHKOPN
 jsr GETBYT
 jsr sp_index
 lda sp+2,x
 pha
 jsr CHKCLS
 pla
 tay
 jmp SNGFLT
