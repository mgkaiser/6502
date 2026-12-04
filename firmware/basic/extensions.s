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
 sta $bf00
 lda #0
 sta $bf01
 lda #1
 sta $bf02
 lda #0
 sta $bf15
 lda #0
 sta $bf16
 lda #0
 sta $bf17
 lda #0
 sta $bf18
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
 jsr $f021
 bcs @bad
 lda gx
 sta $bf37
 lda gy
 sta $bf38
 lda ex
 sta $bf39
 lda ey
 sta $bf3a
 lda gc
 sta $bf3b
 lda #0
 sta $bf3c
 sta $bf3d
 sta $bf3f
 lda #1
 sta $bf3e
 sta $bf36
 jsr $f021
 bcs @bad
 rts
@bad:
 jmp IQERR
; Absolute pixel scroll, 0..255 X, 0..239 Y.
MGK_SCROLL:
 jsr gfx_xy
 lda gx
 sta $bf15
 lda #0
 sta $bf16
 lda gy
 sta $bf17
 lda #0
 sta $bf18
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
@wait:
 lda $bf26
 and #1
 bne @wait
 ldx #0
@regs:
 ldy gfx_vals,x
 lda $0211,y
 ldy gfx_regs,x
 sta $bf00,y
 inx
 cpx #6
 bne @regs
 ldx #0
@fixed:
 ldy gfx_fixed,x
 inx
 lda gfx_fixed,x
 sta $bf00,y
 inx
 cpx #16
 bne @fixed
 lda #1
 sta $bf26
@finish:
 lda $bf26
 and #1
 bne @finish
 rts
gfx_regs: .byte $27,$28,$2a,$2b,$2d,$2f
gfx_vals: .byte 0,1,2,3,13,14
gfx_fixed: .byte $29,1,$2c,1,$2e,0,$30,0,$31,0,$32,1,$33,0,$34,1

; Out-of-line dispatch keeps upstream relative branches in range.
MGK_DISPATCH:
 cmp #TOKEN_MGK_BLOAD
 bne :+
 jsr CHRGET
 jmp MGK_BLOAD
:
 cmp #TOKEN_MGK_BSAVE
 bne :+
 jsr CHRGET
 jmp MGK_BSAVE
:
 cmp #TOKEN_MGK_BRUN
 bne :+
 jsr CHRGET
 jmp MGK_BRUN
:
 cmp #TOKEN_MGK_REUSAVE
 bcc @old
 cmp #TOKEN_MGK_REUWAIT+1
 bcs @old
 sec
 sbc #TOKEN_MGK_REUSAVE
 pha
 jsr CHRGET
 pla
 jmp reu_statement
@old:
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

; REU BASIC arguments: unsigned 24-bit integers (fraction truncated as POKE).
; Scratch $0220-$0229, no nested REU statements in numeric expressions.
ra=$0220
rb=$0223
rl=$0226
rop=$0229
reu_bad:
 jmp IQERR
reu_num:
 jsr FRMNUM
 lda FACSIGN
 bpl :+
 jmp reu_bad
:
 lda FAC
 cmp #$99
 bcc :+
 jmp reu_bad
:
 jsr QINT
 rts
reu_comnum:
 jsr CHKCOM
 jmp reu_num
reu_statement:
 sta rop
 cmp #5
 bne :+
 jmp reu_wait_basic
:
 lda $bfc0
 and #1
 beq :+
 jmp reu_bad
:
 jsr reu_num
 lda FAC_LAST
 sta ra
 lda FAC_LAST-1
 sta ra+1
 lda FAC_LAST-2
 sta ra+2
 jsr reu_comnum
 lda FAC_LAST
 sta rb
 lda FAC_LAST-1
 sta rb+1
 lda FAC_LAST-2
 sta rb+2
 lda rop
 cmp #4
 bne :+
 jmp reu_fill_basic
:
 jsr reu_comnum
 jsr reu_length
 ; Odd commands load: first argument REU, second host.
 lda rop
 and #1
 beq @save
 ldx #2
@swap:
 lda ra,x
 pha
 lda rb,x
 sta ra,x
 pla
 sta rb,x
 dex
 bpl @swap
@save:
 lda rop
 cmp #2
 bcs @video
 lda ra+2
 beq :+
 jmp reu_bad
:
 jmp @host
@video:
 lda ra+2
 cmp #4
 bcc :+
 jmp reu_bad
:
@host:
 lda ra
 sta $bfc2
 lda ra+1
 sta $bfc3
 lda ra+2
 sta $bfc9
 lda rb
 sta $bfc4
 lda rb+1
 sta $bfc5
 lda rb+2
 sta $bfc6
 lda rop
 cmp #2
 bcc @start
 adc #0 ; carry set: map 2/3 to 3/4
@start:
 ora #$80
 sta $bfc1
 jmp reu_check
reu_wait_basic:
 lda $bfc0
 and #1
 bne reu_wait_basic
 jmp reu_check
reu_fill_basic:
 ; First argument REU address, second length, third byte.
 lda rb
 sta FAC_LAST
 lda rb+1
 sta FAC_LAST-1
 lda rb+2
 sta FAC_LAST-2
 jsr reu_length
 jsr COMBYTE
 stx $bfcb
 lda ra
 sta $bfc4
 lda ra+1
 sta $bfc5
 lda ra+2
 sta $bfc6
 lda #$82
 sta $bfc1
reu_check:
 lda $bfc0
 and #4
 beq :+
 jmp IQERR
:
 rts
reu_length:
 lda FAC_LAST-2
 beq @short
 cmp #1
 bne @bad
 lda FAC_LAST
 ora FAC_LAST-1
 bne @bad
 jmp @write
@short:
 lda FAC_LAST
 ora FAC_LAST-1
 beq @bad
@write:
 lda FAC_LAST
 sta $bfc7
 lda FAC_LAST-1
 sta $bfc8
 rts
@bad:
 jmp IQERR
MGK_REUBUSY:
 jsr reu_parens
 lda $bfc0
 and #1
 tay
 jmp SNGFLT
MGK_REUSTATUS:
 jsr reu_parens
 lda $bfc0
 tay
 jmp SNGFLT
MGK_REUSIZE:
 jsr reu_parens
 ; 2^capacity exponent, using normalized floating point representation.
 ldy #1
 jsr SNGFLT
 lda $bfcc
 clc
 adc #$81
 sta FAC
 rts
reu_parens:
 jsr CHRGET
 jsr CHKOPN
 jmp CHKCLS

; Native application arena $8000-$BAFF, excluded from BASIC heap.
bin_start=$022a
bin_length=$022c
bin_args:
 jsr mgk_file_args
 jsr reu_comnum
 lda FAC_LAST-2
 bne bin_bad
 lda FAC_LAST-1
 cmp #$80
 bcc bin_bad
 cmp #$bb
 bcs bin_bad
 sta bin_start+1
 lda FAC_LAST
 sta bin_start
 rts
bin_bad:
 jmp IQERR
bin_capacity:
 sec
 lda #0
 sbc bin_start
 sta bin_length
 lda #$bb
 sbc bin_start+1
 sta bin_length+1
 rts
bin_setup:
 lda bin_start
 sta $bc80
 lda bin_start+1
 sta $bc81
 lda bin_length
 sta $bc82
 lda bin_length+1
 sta $bc83
 rts
MGK_BLOAD:
 jsr bin_args
 jsr bin_capacity
 jsr bin_setup
 jsr $ffe8
 bcs bin_bad
 rts
MGK_BSAVE:
 jsr bin_args
 jsr bin_capacity
 jsr reu_comnum
 lda FAC_LAST-2
 bne bin_bad
 lda FAC_LAST
 ora FAC_LAST-1
 beq bin_bad
 lda FAC_LAST-1
 cmp bin_length+1
 bcc @ok
 bne bin_bad
 lda FAC_LAST
 cmp bin_length
 bcc @ok
 bne bin_bad
@ok:
 lda FAC_LAST
 sta bin_length
 lda FAC_LAST-1
 sta bin_length+1
 jsr bin_setup
 jsr $ffe5
 bcs bin_bad
 rts
MGK_BRUN:
 jsr MGK_BLOAD
 jmp (bin_start)
