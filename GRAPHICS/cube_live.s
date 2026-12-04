.setcpu "65C02"
.macpack longbranch
.segment "CODE"
start:
 lda #$40
 sta $bfff
 stz $bf00
 stz $bf01
 lda #1
 sta $bf02
 stz $bf15
 stz $bf16
 stz $bf17
 stz $bf18
 stz $bff5
 lda #1
 sta $bf3e
 jsr clear
 lda #2
 sta $bf3e
 jsr clear
 lda #2
 sta page
loop:
 jsr geometry
 lda #<record
 sta $bfc2
 lda #>record
 sta $bfc3
 stz $bfc9
 stz $bfc4
 stz $bfc5
 stz $bfc6
 lda #64
 sta $bfc7
 stz $bfc8
 lda #$80
 sta $bfc1
 jsr $f018
 jcs exit
 stz $bf37
 stz $bf38
 stz $bf39
 lda #64
 sta $bf3a
 stz $bf3b
 stz $bf3f
 lda #25
 sta $bf36
 jsr $f021
 jcs exit
 lda page
 ora #$80
 sta $bfff
waitflip:
 lda $bfff
 bmi waitflip
 lda $bff9
 and #1
 jne key
 lda page
 eor #3
 sta page
 inc angle
 jmp loop
key:
 lda $bff8
exit:
 lda #$40
 sta $bfff
 lda #1
 sta $bff5
 rts
clear:
 stz $bf3b
 stz $bf3c
 stz $bf3d
 stz $bf3f
 lda #49
 sta $bf36
 jmp $f021
page: .byte 0
angle: .byte 0
ca: .byte 0
sa: .byte 0
cb: .byte 0
sb: .byte 0
j: .byte 0
k: .byte 0
l: .byte 0
tmp: .byte 0
arg: .byte 0
sgn: .byte 0
lo: .byte 0
hi: .byte 0
factor: .byte 0
den: .byte 0
quot: .byte 0
vx: .res 8,0
vy: .res 8,0
vz: .res 8,0
record: .res 64,0
; Q5 signed multiplication, A * arg / 32, truncates toward zero.
mul:
 sta tmp
 eor arg
 sta sgn
 lda tmp
 bpl :+
 eor #255
 inc a
:
 sta factor
 lda arg
 bpl :+
 eor #255
 inc a
:
 tax
 stz lo
 stz hi
 cpx #0
 beq @shift
@add:
 clc
 lda lo
 adc factor
 sta lo
 bcc :+
 inc hi
:
 dex
 bne @add
@shift:
 ldx #5
@bit:
 lsr hi
 ror lo
 dex
 bne @bit
 lda lo
 bit sgn
 bpl :+
 eor #255
 inc a
:
 rts
; Project signed Q5 coordinate A, denominator in Q5, scale 100.
project:
 sta sgn
 bpl :+
 eor #255
 inc a
:
 tax
 stz lo
 stz hi
 stz quot
 cpx #0
 beq @done
@scale:
 clc
 lda lo
 adc #100
 sta lo
 bcc :+
 inc hi
:
 dex
 bne @scale
@divide:
 lda hi
 bne @sub
 lda lo
 cmp den
 bcc @done
@sub:
 sec
 lda lo
 sbc den
 sta lo
 lda hi
 sbc #0
 sta hi
 inc quot
 bra @divide
@done:
 lda quot
 bit sgn
 bpl :+
 eor #255
 inc a
:
 rts
geometry:
 ldx angle
 lda sine,x
 sta sa
 txa
 clc
 adc #64
 tax
 lda sine,x
 sta ca
 lda angle
 asl a
 tax
 lda sine,x
 sta sb
 txa
 clc
 adc #64
 tax
 lda sine,x
 sta cb
 lda ca
 eor #255
 inc a
 sta j
 lda sa
 eor #255
 inc a
 clc
 adc j
 sta j
 lda ca
 eor #255
 inc a
 sta k
 lda sa
 clc
 adc k
 sta k
 lda sb
 sta arg
 lda k
 jsr mul
 sta l
 lda cb
 eor #255
 inc a
 sec
 sbc l
 sta l
 lda cb
 sta arg
 lda k
 jsr mul
 sta k
 lda sb
 eor #255
 inc a
 clc
 adc k
 sta vz+0
 clc
 adc #160
 sta den
 lda j
 jsr project
 clc
 adc #128
 sta vx+0
 lda l
 jsr project
 clc
 adc #120
 sta vy+0
 lda ca
 sta j
 lda sa
 eor #255
 inc a
 clc
 adc j
 sta j
 lda ca
 eor #255
 inc a
 sta k
 lda sa
 eor #255
 inc a
 clc
 adc k
 sta k
 lda sb
 sta arg
 lda k
 jsr mul
 sta l
 lda cb
 eor #255
 inc a
 sec
 sbc l
 sta l
 lda cb
 sta arg
 lda k
 jsr mul
 sta k
 lda sb
 eor #255
 inc a
 clc
 adc k
 sta vz+1
 clc
 adc #160
 sta den
 lda j
 jsr project
 clc
 adc #128
 sta vx+1
 lda l
 jsr project
 clc
 adc #120
 sta vy+1
 lda ca
 eor #255
 inc a
 sta j
 lda sa
 eor #255
 inc a
 clc
 adc j
 sta j
 lda ca
 eor #255
 inc a
 sta k
 lda sa
 clc
 adc k
 sta k
 lda sb
 sta arg
 lda k
 jsr mul
 sta l
 lda cb
 sec
 sbc l
 sta l
 lda cb
 sta arg
 lda k
 jsr mul
 sta k
 lda sb
 clc
 adc k
 sta vz+2
 clc
 adc #160
 sta den
 lda j
 jsr project
 clc
 adc #128
 sta vx+2
 lda l
 jsr project
 clc
 adc #120
 sta vy+2
 lda ca
 sta j
 lda sa
 eor #255
 inc a
 clc
 adc j
 sta j
 lda ca
 eor #255
 inc a
 sta k
 lda sa
 eor #255
 inc a
 clc
 adc k
 sta k
 lda sb
 sta arg
 lda k
 jsr mul
 sta l
 lda cb
 sec
 sbc l
 sta l
 lda cb
 sta arg
 lda k
 jsr mul
 sta k
 lda sb
 clc
 adc k
 sta vz+3
 clc
 adc #160
 sta den
 lda j
 jsr project
 clc
 adc #128
 sta vx+3
 lda l
 jsr project
 clc
 adc #120
 sta vy+3
 lda ca
 eor #255
 inc a
 sta j
 lda sa
 clc
 adc j
 sta j
 lda ca
 sta k
 lda sa
 clc
 adc k
 sta k
 lda sb
 sta arg
 lda k
 jsr mul
 sta l
 lda cb
 eor #255
 inc a
 sec
 sbc l
 sta l
 lda cb
 sta arg
 lda k
 jsr mul
 sta k
 lda sb
 eor #255
 inc a
 clc
 adc k
 sta vz+4
 clc
 adc #160
 sta den
 lda j
 jsr project
 clc
 adc #128
 sta vx+4
 lda l
 jsr project
 clc
 adc #120
 sta vy+4
 lda ca
 sta j
 lda sa
 clc
 adc j
 sta j
 lda ca
 sta k
 lda sa
 eor #255
 inc a
 clc
 adc k
 sta k
 lda sb
 sta arg
 lda k
 jsr mul
 sta l
 lda cb
 eor #255
 inc a
 sec
 sbc l
 sta l
 lda cb
 sta arg
 lda k
 jsr mul
 sta k
 lda sb
 eor #255
 inc a
 clc
 adc k
 sta vz+5
 clc
 adc #160
 sta den
 lda j
 jsr project
 clc
 adc #128
 sta vx+5
 lda l
 jsr project
 clc
 adc #120
 sta vy+5
 lda ca
 eor #255
 inc a
 sta j
 lda sa
 clc
 adc j
 sta j
 lda ca
 sta k
 lda sa
 clc
 adc k
 sta k
 lda sb
 sta arg
 lda k
 jsr mul
 sta l
 lda cb
 sec
 sbc l
 sta l
 lda cb
 sta arg
 lda k
 jsr mul
 sta k
 lda sb
 clc
 adc k
 sta vz+6
 clc
 adc #160
 sta den
 lda j
 jsr project
 clc
 adc #128
 sta vx+6
 lda l
 jsr project
 clc
 adc #120
 sta vy+6
 lda ca
 sta j
 lda sa
 clc
 adc j
 sta j
 lda ca
 sta k
 lda sa
 eor #255
 inc a
 clc
 adc k
 sta k
 lda sb
 sta arg
 lda k
 jsr mul
 sta l
 lda cb
 sec
 sbc l
 sta l
 lda cb
 sta arg
 lda k
 jsr mul
 sta k
 lda sb
 clc
 adc k
 sta vz+7
 clc
 adc #160
 sta den
 lda j
 jsr project
 clc
 adc #128
 sta vx+7
 lda l
 jsr project
 clc
 adc #120
 sta vy+7
 ldx #8
@copy:
 lda clear_record,x
 sta record,x
 dex
 bpl @copy
 lda page
 sta record+8
 ldy #9
 ; Face 0: outward normal depth from opposite vertex difference.
 lda vz+0
 sec
 sbc vz+4
 cmp #$80
 bcc skip0
 cmp #244
 bcs skip0
 lda #5
 sta record,y
 iny
 lda #4
 sta record,y
 iny
 lda #0
 sta record,y
 iny
 lda #0
 sta record,y
 iny
 lda #0
 sta record,y
 iny
 lda #40
 sta record,y
 iny
 lda #0
 sta record,y
 iny
 lda #0
 sta record,y
 iny
 lda page
 sta record,y
 iny
 lda vx+0
 sta record,y
 iny
 lda vy+0
 sta record,y
 iny
 lda vx+2
 sta record,y
 iny
 lda vy+2
 sta record,y
 iny
 lda vx+3
 sta record,y
 iny
 lda vy+3
 sta record,y
 iny
 lda vx+1
 sta record,y
 iny
 lda vy+1
 sta record,y
 iny
skip0:
 ; Face 1: outward normal depth from opposite vertex difference.
 lda vz+4
 sec
 sbc vz+0
 cmp #$80
 bcc skip1
 cmp #244
 bcs skip1
 lda #5
 sta record,y
 iny
 lda #4
 sta record,y
 iny
 lda #0
 sta record,y
 iny
 lda #0
 sta record,y
 iny
 lda #0
 sta record,y
 iny
 lda #70
 sta record,y
 iny
 lda #0
 sta record,y
 iny
 lda #0
 sta record,y
 iny
 lda page
 sta record,y
 iny
 lda vx+4
 sta record,y
 iny
 lda vy+4
 sta record,y
 iny
 lda vx+5
 sta record,y
 iny
 lda vy+5
 sta record,y
 iny
 lda vx+7
 sta record,y
 iny
 lda vy+7
 sta record,y
 iny
 lda vx+6
 sta record,y
 iny
 lda vy+6
 sta record,y
 iny
skip1:
 ; Face 2: outward normal depth from opposite vertex difference.
 lda vz+0
 sec
 sbc vz+2
 cmp #$80
 bcc skip2
 cmp #244
 bcs skip2
 lda #5
 sta record,y
 iny
 lda #4
 sta record,y
 iny
 lda #0
 sta record,y
 iny
 lda #0
 sta record,y
 iny
 lda #0
 sta record,y
 iny
 lda #100
 sta record,y
 iny
 lda #0
 sta record,y
 iny
 lda #0
 sta record,y
 iny
 lda page
 sta record,y
 iny
 lda vx+0
 sta record,y
 iny
 lda vy+0
 sta record,y
 iny
 lda vx+1
 sta record,y
 iny
 lda vy+1
 sta record,y
 iny
 lda vx+5
 sta record,y
 iny
 lda vy+5
 sta record,y
 iny
 lda vx+4
 sta record,y
 iny
 lda vy+4
 sta record,y
 iny
skip2:
 ; Face 3: outward normal depth from opposite vertex difference.
 lda vz+2
 sec
 sbc vz+0
 cmp #$80
 bcc skip3
 cmp #244
 bcs skip3
 lda #5
 sta record,y
 iny
 lda #4
 sta record,y
 iny
 lda #0
 sta record,y
 iny
 lda #0
 sta record,y
 iny
 lda #0
 sta record,y
 iny
 lda #130
 sta record,y
 iny
 lda #0
 sta record,y
 iny
 lda #0
 sta record,y
 iny
 lda page
 sta record,y
 iny
 lda vx+2
 sta record,y
 iny
 lda vy+2
 sta record,y
 iny
 lda vx+6
 sta record,y
 iny
 lda vy+6
 sta record,y
 iny
 lda vx+7
 sta record,y
 iny
 lda vy+7
 sta record,y
 iny
 lda vx+3
 sta record,y
 iny
 lda vy+3
 sta record,y
 iny
skip3:
 ; Face 4: outward normal depth from opposite vertex difference.
 lda vz+0
 sec
 sbc vz+1
 cmp #$80
 bcc skip4
 cmp #244
 bcs skip4
 lda #5
 sta record,y
 iny
 lda #4
 sta record,y
 iny
 lda #0
 sta record,y
 iny
 lda #0
 sta record,y
 iny
 lda #0
 sta record,y
 iny
 lda #160
 sta record,y
 iny
 lda #0
 sta record,y
 iny
 lda #0
 sta record,y
 iny
 lda page
 sta record,y
 iny
 lda vx+0
 sta record,y
 iny
 lda vy+0
 sta record,y
 iny
 lda vx+4
 sta record,y
 iny
 lda vy+4
 sta record,y
 iny
 lda vx+6
 sta record,y
 iny
 lda vy+6
 sta record,y
 iny
 lda vx+2
 sta record,y
 iny
 lda vy+2
 sta record,y
 iny
skip4:
 ; Face 5: outward normal depth from opposite vertex difference.
 lda vz+1
 sec
 sbc vz+0
 cmp #$80
 bcc skip5
 cmp #244
 bcs skip5
 lda #5
 sta record,y
 iny
 lda #4
 sta record,y
 iny
 lda #0
 sta record,y
 iny
 lda #0
 sta record,y
 iny
 lda #0
 sta record,y
 iny
 lda #190
 sta record,y
 iny
 lda #0
 sta record,y
 iny
 lda #0
 sta record,y
 iny
 lda page
 sta record,y
 iny
 lda vx+1
 sta record,y
 iny
 lda vy+1
 sta record,y
 iny
 lda vx+3
 sta record,y
 iny
 lda vy+3
 sta record,y
 iny
 lda vx+7
 sta record,y
 iny
 lda vy+7
 sta record,y
 iny
 lda vx+5
 sta record,y
 iny
 lda vy+5
 sta record,y
 iny
skip5:
 lda #255
 sta record,y
 rts
clear_record: .byte 2,70,62,186,178,0,0,0,0
sine:
 .byte 0,1,2,2,3,4,5,5,6,7,8,9,9,10,11,12
 .byte 12,13,14,14,15,16,16,17,18,18,19,20,20,21,21,22
 .byte 23,23,24,24,25,25,26,26,27,27,27,28,28,29,29,29
 .byte 30,30,30,30,31,31,31,31,31,32,32,32,32,32,32,32
 .byte 32,32,32,32,32,32,32,32,31,31,31,31,31,30,30,30
 .byte 30,29,29,29,28,28,27,27,27,26,26,25,25,24,24,23
 .byte 23,22,21,21,20,20,19,18,18,17,16,16,15,14,14,13
 .byte 12,12,11,10,9,9,8,7,6,5,5,4,3,2,2,1
 .byte 0,255,254,254,253,252,251,251,250,249,248,247,247,246,245,244
 .byte 244,243,242,242,241,240,240,239,238,238,237,236,236,235,235,234
 .byte 233,233,232,232,231,231,230,230,229,229,229,228,228,227,227,227
 .byte 226,226,226,226,225,225,225,225,225,224,224,224,224,224,224,224
 .byte 224,224,224,224,224,224,224,224,225,225,225,225,225,226,226,226
 .byte 226,227,227,227,228,228,229,229,229,230,230,231,231,232,232,233
 .byte 233,234,235,235,236,236,237,238,238,239,240,240,241,242,242,243
 .byte 244,244,245,246,247,247,248,249,250,251,251,252,253,254,254,255
