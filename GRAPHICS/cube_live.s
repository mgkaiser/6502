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
 tsx
 stx frame_sp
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
math_fail:
 ldx frame_sp
 txs
 jmp exit
frame_sp: .byte 0
page: .byte 0
angle: .byte 0
ca: .byte 0
sa: .byte 0
cb: .byte 0
sb: .byte 0
j: .byte 0
k: .byte 0
l: .byte 0
arg: .byte 0
lo: .byte 0
hi: .byte 0
den: .byte 0
vx: .res 8,0
vy: .res 8,0
vz: .res 8,0
record: .res 64,0
; Sign extend A into MPU operand A.
operand_a:
 sta $bfb0
 ldx #0
 cmp #$80
 bcc :+
 dex
:
 stx $bfb1
 rts
; Signed Q5 multiplication, truncate toward zero.
mul:
 jsr operand_a
 lda arg
 sta $bfb2
 ldx #0
 cmp #$80
 bcc :+
 dex
:
 stx $bfb3
 lda #1
 jsr $f02a
 jcs math_fail
 lda $bfb4
 sta lo
 lda $bfb5
 sta hi
 ; Negative product: add 31 before arithmetic shift.
 bpl @shift
 clc
 lda lo
 adc #31
 sta lo
 bcc @shift
 inc hi
@shift:
 ldx #5
@bit:
 lda hi
 asl a
 ror hi
 ror lo
 dex
 bne @bit
 lda lo
 rts
; Perspective: signed coordinate * 100 / positive depth.
project:
 jsr operand_a
 lda #100
 sta $bfb2
 stz $bfb3
 lda #1
 jsr $f02a
 jcs math_fail
 lda $bfb4
 sta $bfb0
 lda $bfb5
 sta $bfb1
 lda $bfb6
 sta $bfb8
 lda $bfb7
 sta $bfb9
 lda den
 sta $bfb2
 stz $bfb3
 lda #7
 jsr $f02a
 jcs math_fail
 lda $bfb4
 rts
; Convert signed Q8.8 trig to Q5, rounding to nearest (ties up).
trig_q5:
 sta lo
 stx hi
 clc
 adc #4
 sta lo
 bcc :+
 inc hi
:
 ldx #3
@shift:
 lda hi
 asl a
 ror hi
 ror lo
 dex
 bne @shift
 lda lo
 rts
geometry:
 lda angle
 jsr $f02d
 jcs math_fail
 jsr trig_q5
 sta sa
 lda $bfbc
 ldx $bfbd
 jsr trig_q5
 sta ca
 lda angle
 asl a
 jsr $f02d
 jcs math_fail
 jsr trig_q5
 sta sb
 lda $bfbc
 ldx $bfbd
 jsr trig_q5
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
