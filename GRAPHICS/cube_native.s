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
 lda #<frames
 sta ptr
 lda #>frames
 sta ptr+1
 lda #2
 sta page
loop:
 lda ptr
 sta $bfc2
 lda ptr+1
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
 clc
 lda ptr
 adc #64
 sta ptr
 bcc :+
 inc ptr+1
:
 lda ptr+1
 cmp #>frames_end
 jne loop
 lda ptr
 cmp #<frames_end
 jne loop
 lda #<frames
 sta ptr
 lda #>frames
 sta ptr+1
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
ptr: .word 0
page: .byte 0
frames:
.incbin "frames.bin"
frames_end:
