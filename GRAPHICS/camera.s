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
 lda #2
 sta $bf40
 lda #1
 sta page
 lda #<scene
 sta $bfc2
 lda #>scene
 sta $bfc3
 stz $bfc9
 stz $bfc4
 lda #4
 sta $bfc5
 stz $bfc6
 lda #<588
 sta $bfc7
 lda #>588
 sta $bfc8
 lda #$80
 sta $bfc1
 jsr $f018
 jcs fail
frame:
 lda angle
 sta matrix_desc+6
 lda elevation
 sta matrix_desc+7
 ldx #<matrix_desc
 ldy #>matrix_desc
 jsr $f036
 jcs fail
 ldx #17
copy_matrix:
 lda matrix_desc+24,x
 sta descriptor+8,x
 dex
 jpl copy_matrix
 lda distance
 sta descriptor+31
 lda page
 ora #$30
 sta descriptor+43
 lda #<descriptor
 sta $bfc2
 lda #>descriptor
 sta $bfc3
 stz $bfc9
 stz $bfc4
 stz $bfc5
 stz $bfc6
 lda #44
 sta $bfc7
 stz $bfc8
 lda #$80
 sta $bfc1
 jsr $f018
 jcs fail
 stz $bfcd
 stz $bfce
 lda #$fc
 sta $bfcf
poll:
 jsr keys
 lda $bfc0
 and #1
 jne poll
 lda $bfc0
 and #4
 jne fail
 lda quit
 jne exit
 lda page
 eor #3
 sta page
 lda paused
 jne frame
 clc
 lda angle
 adc speed
 sta angle
 jmp frame
keys:
 lda $bff9
 and #1
 jeq key_end
 lda $bff8
 cmp #27
 jeq key_quit
 cmp #'0'
 jeq key_pause
 cmp #'+'
 jeq key_faster
 cmp #'='
 jeq key_faster
 cmp #'-'
 jeq key_slower
 and #$df
 cmp #'Q'
 jeq key_quit
 cmp #'W'
 jeq key_up
 cmp #'S'
 jeq key_down
 cmp #'Z'
 jeq key_near
 cmp #'X'
 jeq key_far
 cmp #'R'
 jne key_end
 stz angle
 stz paused
 lda #16
 sta elevation
 lda #5
 sta distance
 lda #2
 sta speed
 rts
key_quit:
 inc quit
 rts
key_pause:
 lda paused
 eor #1
 sta paused
 rts
key_faster:
 lda speed
 cmp #16
 jcs key_end
 inc speed
 rts
key_slower:
 lda speed
 cmp #1
 jeq key_end
 dec speed
 rts
key_up:
 inc elevation
 rts
key_down:
 dec elevation
 rts
key_near:
 lda distance
 cmp #3
 jeq key_end
 dec distance
 rts
key_far:
 lda distance
 cmp #12
 jeq key_end
 inc distance
key_end:
 rts
fail:
 jsr exit
 lda #'!'
 jsr $ffee
 lda #13
 jmp $ffee
exit:
 lda #1
 sta $bf40
 lda #$40
 sta $bfff
 lda #1
 sta $bff5
 rts
angle: .byte 0
elevation: .byte 16
distance: .byte 5
speed: .byte 2
paused: .byte 0
quit: .byte 0
page: .byte 1
matrix_desc: .res 55,0
descriptor:
 .byte 0,4,0,0,8,0
 .word 6
 .res 18,0
 .word 0,0,$0500,100,$0100,128,120
 .byte 0,0,0,$31
scene:
 .byte 4,40
 .word $ff00,$ff00,$ff00
 .word $ff00,$0100,$ff00
 .word $0100,$0100,$ff00
 .word $0100,$ff00,$ff00
 .res 72,0
 .byte 4,70
 .word $ff00,$ff00,$0100
 .word $0100,$ff00,$0100
 .word $0100,$0100,$0100
 .word $ff00,$0100,$0100
 .res 72,0
 .byte 4,100
 .word $ff00,$ff00,$ff00
 .word $0100,$ff00,$ff00
 .word $0100,$ff00,$0100
 .word $ff00,$ff00,$0100
 .res 72,0
 .byte 4,130
 .word $ff00,$0100,$ff00
 .word $ff00,$0100,$0100
 .word $0100,$0100,$0100
 .word $0100,$0100,$ff00
 .res 72,0
 .byte 4,160
 .word $ff00,$ff00,$ff00
 .word $ff00,$ff00,$0100
 .word $ff00,$0100,$0100
 .word $ff00,$0100,$ff00
 .res 72,0
 .byte 4,190
 .word $0100,$ff00,$ff00
 .word $0100,$0100,$ff00
 .word $0100,$0100,$0100
 .word $0100,$ff00,$0100
 .res 72,0
