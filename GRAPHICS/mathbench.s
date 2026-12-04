.setcpu "65C02"
.macpack longbranch
.segment "CODE"
start:
 lda #0
 sta $bfe8
 ldy #0
mul_loop:
 sty $bfb0
 lda #$ff
 sta $bfb1
 lda #$34
 sta $bfb2
 lda #$12
 sta $bfb3
 lda #1
 jsr $f02a
 jcs fail
 iny
 bne mul_loop
 lda #1
 sta $bfe8
 lda #'M'
 jsr report
 stz $bfe8
 ldy #0
div_loop:
 sty $bfb0
 lda #$ff
 sta $bfb1
 sta $bfb8
 sta $bfb9
 lda #7
 sta $bfb2
 stz $bfb3
 lda #7
 jsr $f02a
 jcs fail
 iny
 bne div_loop
 lda #1
 sta $bfe8
 lda #'D'
 jsr report
 stz $bfe8
 ldy #0
trig_loop:
 tya
 jsr $f02d
 jcs fail
 iny
 bne trig_loop
 lda #1
 sta $bfe8
 lda #'T'
 jsr report
 rts
fail:
 lda #'!'
 jsr $ffee
 lda #13
 jmp $ffee
; Print stage and eight hexadecimal digits of latched system cycles.
report:
 jsr $ffee
 lda #' '
 jsr $ffee
 ldy #3
@byte:
 lda $bfe8,y
 pha
 lsr a
 lsr a
 lsr a
 lsr a
 jsr digit
 pla
 and #15
 jsr digit
 dey
 bpl @byte
 lda #13
 jmp $ffee
digit:
 tax
 lda digits,x
 jmp $ffee
digits: .byte "0123456789ABCDEF"
