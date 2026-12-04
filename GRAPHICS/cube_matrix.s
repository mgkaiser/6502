.setcpu "65C02"
.macpack longbranch
.segment "CODE"
start:
 ; Own VBlank pending bit while demo runs; restore prior enable on exit.
 lda $bf84
 sta saved_irq
 and #$fe
 sta $bf84
 lda #1
 sta $bf88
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
 jsr wait_blank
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
 ; GDC now runs concurrently with CPU input processing.
 stz quit
 jsr poll_key
 ; Wait for first refresh of the two-refresh presentation interval.
 jsr wait_blank
render_poll:
 jsr poll_key
 jsr $f024
 jcs exit
 and #1
 beq render_ready
 lda $bf80
 and #1
 beq render_poll
 ; Missed deadline: skip this presentation slot, preserve cadence.
 lda #1
 sta $bf88
 inc missed
 jsr wait_blank
 bra render_poll
render_ready:
 lda quit
 jne exit
 lda page
 ora #$80
 sta $bfff
waitflip:
 lda $bfff
 bmi waitflip
 lda #1
 sta $bf88
 jmp advance
wait_blank:
 lda $bf80
 and #1
 beq wait_blank
 lda #1
 sta $bf88
 rts
poll_key:
 lda $bff9
 and #1
 beq input_done
 lda $bff8
 sta keycode
 cmp #27
 beq request_quit
 and #$df
 cmp #'Q'
 beq request_quit
 cmp #'R'
 beq reset_speed
 ; Recover original punctuation key.
 bra key_other
request_quit:
 lda #1
 sta quit
 rts
reset_speed:
 lda #2
 sta speed
 stz paused
 bra input_done
key_other:
 lda keycode
 cmp #'+'
 beq faster
 cmp #'='
 beq faster
 cmp #'-'
 beq slower
 cmp #'0'
 bne input_done
 lda paused
 eor #1
 sta paused
 bra input_done
faster:
 lda speed
 cmp #16
 bcs input_done
 inc speed
 bra input_done
slower:
 lda speed
 cmp #1
 beq input_done
 dec speed
input_done:
 rts
advance:
 lda page
 eor #3
 sta page
 lda paused
 bne next_frame
 clc
 lda angle
 adc speed
 sta angle
next_frame:
 jmp loop
exit:
exit_display:
 lda saved_irq
 sta $bf84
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
 jsr exit_display
 lda #'!'
 jsr $ffee
 lda #13
 jmp $ffee
frame_sp: .byte 0
page: .byte 0
angle: .byte 0
speed: .byte 2
paused: .byte 0
keycode: .byte 0
saved_irq: .byte 0
quit: .byte 0
missed: .byte 0
vx: .res 8,0
vy: .res 8,0
vz: .res 8,0
record: .res 64,0
desc: .res 55,0
vertex: .byte 0
depthlo: .byte 0
geometry:
 lda angle
 sta desc+6
 asl a
 sta desc+7
 stz desc+8
 lda #100
 sta desc+9
 ldx #<desc
 ldy #>desc
 jsr $f036
 jcs math_fail
 stz vertex
@vertex:
 stz desc
 stz desc+2
 stz desc+4
 ldx vertex
 txa
 and #1
 beq :+
 lda #1
 bra :++
:
 lda #$ff
:
 sta desc+1
 txa
 and #2
 beq :+
 lda #1
 bra :++
:
 lda #$ff
:
 sta desc+3
 txa
 and #4
 beq :+
 lda #1
 bra :++
:
 lda #$ff
:
 sta desc+5
 ldx #<desc
 ldy #>desc
 jsr $f039
 jcs math_fail
 ; Depth for existing face culling: signed Q5 from Q8.8.
 lda desc+4
 sta depthlo
 lda desc+5
 ldy #3
@shift:
 cmp #$80
 ror a
 ror depthlo
 dey
 bne @shift
 ldx vertex
 lda depthlo
 sta vz,x
 clc
 lda desc+5
 adc #5
 sta desc+5
 ldx #<desc
 ldy #>desc
 jsr $f033
 jcs math_fail
 ldx vertex
 lda desc+10
 clc
 adc #128
 sta vx,x
 lda desc+12
 clc
 adc #120
 sta vy,x
 inc vertex
 lda vertex
 cmp #8
 jeq @done
 jmp @vertex
@done:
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
