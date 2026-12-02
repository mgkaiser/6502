.setcpu "65C02"
.segment "CODE"
; Loaded at $4000; destructive to BASIC, reset to exit.
ptr=$06
failures=$0a
start:
 sei
 cld
 stz failures
 lda $bbc0
 sta saved_handler
 lda $bbc1
 sta saved_handler+1
 stz $bf8d
 jsr $ffd0
 ldx #0
header_loop:
 lda header,x
 beq ram_start
 jsr $ffee
 inx
 bra header_loop
ram_start:
 ; Two complementary patterns, write all pages before verifying aliases.
 lda #0
 sta $0c
ram_pass:
 lda #$03
 sta ptr+1
 stz ptr
ram_page:
 ldy #0
ram_write:
 tya
 eor ptr+1
 eor $0c
 sta (ptr),y
 iny
 bne ram_write
 jsr next_page
 bcc ram_page
 lda #$03
 sta ptr+1
ram_verify:
 ldy #0
ram_read:
 tya
 eor ptr+1
 eor $0c
 cmp (ptr),y
 bne ram_fail
 iny
 bne ram_read
 jsr next_page
 bcc ram_verify
 lda $0c
 bne ram_ok
 lda #$ff
 sta $0c
 bra ram_pass
ram_ok:
 ldx #0
 bra ram_report
ram_fail:
 ; A contains expected byte; Y is failing offset.
 pha
 lda ptr+1
 jsr hexbyte
 tya
 jsr hexbyte
 lda #32
 jsr $ffee
 pla
 jsr hexbyte
 lda #32
 jsr $ffee
 lda (ptr),y
 jsr hexbyte
 lda #13
 jsr $ffee
 ldx #1
 bra ram_report
next_page:
 inc ptr+1
 lda ptr+1
 cmp #$40
 bne page_limit
 lda #$a0
 sta ptr+1
page_limit:
 cmp #$bf
 rts
ram_report:
 lda #'R'
 jsr report
 ; Verify bank selector and fixed ROM visibility across all banks.
 lda $e000
 sta $0b
 ldy #0
bank_loop:
 sty $bffd
 cpy $bffd
 bne bank_fail
 lda $e000
 cmp $0b
 bne bank_fail
 iny
 cpy #15
 bne bank_loop
 ldx #0
 bra bank_report
bank_fail:
 ldx #1
bank_report:
 stz $bffd
 lda #'B'
 jsr report
 ; Test distinct VRAM addresses in each of four 64K regions.
 ldy #0
vwrite:
 stz $bff0
 lda #$e0
 sta $bff1
 sty $bff2
 lda #1
 sta $bff4
 tya
 eor #$a5
 sta $bff3
 iny
 cpy #4
 bne vwrite
 ldy #0
vread:
 stz $bff0
 lda #$e0
 sta $bff1
 sty $bff2
 tya
 eor #$a5
 cmp $bff3
 bne vfail
 iny
 cpy #4
 bne vread
 ldx #0
 bra vreport
vfail:
 pha
 tya
 jsr hexbyte
 lda #32
 jsr $ffee
 pla
 jsr hexbyte
 ; Do not read the advanced pointer: rewind to failing address.
 stz $bff0
 lda #$e0
 sta $bff1
 sty $bff2
 lda #32
 jsr $ffee
 lda $bff3
 jsr hexbyte
 lda #13
 jsr $ffee
 ldx #1
vreport:
 lda #'V'
 jsr report
 ; Unallocated I/O must not alias legacy video.
 ldx #0
 lda $bf70
 cmp #$ff
 beq io_report
 inx
io_report:
 lda #'I'
 jsr report
 ; CPU arithmetic, decimal mode, stack and indexed page crossing.
 ldx #1
 clc
 lda #$7f
 adc #1
 bvc cpu_report
 cmp #$80
 bne cpu_report
 sed
 clc
 lda #$49
 adc #$51
 cld
 bcc cpu_report
 cmp #0
 bne cpu_report
 lda #$a5
 pha
 lda #0
 pla
 cmp #$a5
 bne cpu_report
 ldy #1
 lda #$ff
 sta $0d
 lda #$a0
 sta $0e
 lda #$69
 sta $a100
 lda ($0d),y
 cmp #$69
 bne cpu_report
 ldx #0
cpu_report:
 lda #'C'
 jsr report
 ; VRAM pointer carry and increment zero (=256).
 ldx #1
 lda #$ff
 sta $bff0
 sta $bff1
 stz $bff2
 lda #1
 sta $bff4
 lda #$55
 sta $bff3
 lda $bff0
 ora $bff1
 bne advance_report
 lda $bff2
 cmp #1
 bne advance_report
 stz $bff4
 lda #$aa
 sta $bff3
 lda $bff1
 cmp #1
 bne advance_report
 ldx #0
advance_report:
 lda #1
 sta $bff4
 lda #'A'
 jsr report
 jsr irq_sprite_test
 jsr timer_test
 lda failures
 beq all_pass
 ldx #1
 bra summary
all_pass:
 ldx #0
summary:
 lda #'T'
 jsr report
halt:
 jmp halt
; A=test identifier, X=0 pass, nonzero fail.
report:
 jsr $ffee
 lda #':'
 jsr $ffee
 cpx #0
 beq pass
 inc failures
 lda #'F'
 bra print_result
pass:
 lda #'P'
print_result:
 jsr $ffee
 lda #13
 jmp $ffee
hexbyte:
 pha
 lsr
 lsr
 lsr
 lsr
 jsr nibble
 pla
 and #$0f
nibble:
 cmp #10
 bcc digit
 adc #6
digit:
 clc
 adc #$30
 jmp $ffee
irq_sprite_test:
 sei
 stz $bf8d
 ldx #3
@mask:
 stz $bf84,x
 lda #$ff
 sta $bf88,x
 dex
 bpl @mask
 ldx #0
@clear:
 stz $bb00,x
 inx
 bpl @clear
 lda #<test_handler
 sta $bbc0
 lda #>test_handler
 sta $bbc1
 stz ticks
 ; Four frames: move (10,20) to (18,16), cycle frames 1..3.
 lda #10
 sta $bb00
 lda #20
 sta $bb01
 lda #4
 sta $bb02
 sta $bb06
 sta $bb07
 lda #18
 sta $bb03
 lda #16
 sta $bb04
 lda #8
 sta $bb05
 lda #1
 sta $bb0a
 sta $bb0b
 sta $bb0d
 sta $bb0e
 sta $bb0f
 lda #3
 sta $bb0c
 lda #1
 sta $bf88
 sta $bf84
 sta $bf8d
 cli
 ; Bounded wait, about millions of CPU cycles.
 ldx #0
 ldy #0
 lda #32
 sta timeout
@wait:
 lda ticks
 cmp #4
 beq @done
 inx
 bne @wait
 iny
 bne @wait
 dec timeout
 bne @wait
@done:
 sei
 stz $bf8d
 stz $bf84
 lda #1
 sta $bf88
 lda saved_handler
 sta $bbc0
 lda saved_handler+1
 sta $bbc1
 lda #'Q'
 ldy #4
 lda ticks
 jsr check_byte
 lda #'Q'
 jsr report
 ; Check movement, remaining count, animation and actual VRAM.
 lda $bb00
 ldy #18
 jsr check_byte
 lda #'X'
 jsr report
 lda $bb01
 ldy #16
 jsr check_byte
 lda #'Y'
 jsr report
 lda $bb02
 ldy #0
 jsr check_byte
 lda #'M'
 jsr report
 lda $bb0d
 ldy #2
 jsr check_byte
 lda #'F'
 jsr report
 stz $bff0
 lda #$f9
 sta $bff1
 lda #3
 sta $bff2
 lda #1
 sta $bff4
 lda $bff3
 ldy #18
 jsr check_byte
 lda #'U'
 jsr report
 lda #1
 sta $bff0
 lda #$f9
 sta $bff1
 lda #3
 sta $bff2
 lda #1
 sta $bff4
 lda $bff3
 ldy #16
 jsr check_byte
 lda #'W'
 jsr report
 lda #2
 sta $bff0
 lda #$f9
 sta $bff1
 lda #3
 sta $bff2
 lda #1
 sta $bff4
 lda $bff3
 ldy #16
 jsr check_byte
 lda #'G'
 jsr report
 rts
; A actual, Y expected. X result; print expected/actual on mismatch.
check_byte:
 sta actual
 sty expected
 cmp expected
 beq @ok
 lda expected
 jsr hexbyte
 lda #32
 jsr $ffee
 lda actual
 jsr hexbyte
 lda #13
 jsr $ffee
 ldx #1
 rts
@ok:
 ldx #0
 rts
test_handler:
 jsr call_sprite
 inc ticks
 lda ticks
 cmp #4
 bne @return
 stz $bf84
@return:
 rts
call_sprite:
 jmp (saved_handler)
timer_test:
 sei
 stz $bf8d
 stz $bf85
 lda #$1e
 sta $bf89
 ldx #0
@init:
 stz timer_hits,x
 inx
 cpx #4
 bne @init
 lda #<timer0
 sta $bbd2
 lda #>timer0
 sta $bbd3
 lda #<timer1
 sta $bbd4
 lda #>timer1
 sta $bbd5
 lda #<timer2
 sta $bbd6
 lda #>timer2
 sta $bbd7
 lda #<timer3
 sta $bbd8
 lda #>timer3
 sta $bbd9
 ldx #0
@arm:
 stz $bf92,x
 lda #$ff
 sta $bf90,x
 lda #0
 sta $bf91,x
 lda #1
 sta $bf92,x
 inx
 inx
 inx
 inx
 cpx #16
 bne @arm
 ; Allow all one-shots to expire while masked.
 ldy #0
@delay:
 dey
 bne @delay
 lda $bf81
 and #$1e
 ldy #$1e
 jsr check_byte
 lda #'H'
 jsr report
 lda #$1e
 sta $bf85
 lda #1
 sta $bf8d
 cli
 ldy #0
@wait:
 dey
 bne @wait
 sei
 stz $bf8d
 stz $bf85
 stz timer_index
@check:
 ldx timer_index
 lda timer_hits,x
 ldy #1
 jsr check_byte
 lda timer_index
 clc
 adc #'0'
 jsr report
 inc timer_index
 lda timer_index
 cmp #4
 bne @check
 lda #$1e
 sta $bf89
 rts
timer0:
 inc timer_hits
 rts
timer1:
 inc timer_hits+1
 rts
timer2:
 inc timer_hits+2
 rts
timer3:
 inc timer_hits+3
 rts
timer_hits: .res 4,0
timer_index: .byte 0
saved_handler: .word 0
ticks: .byte 0
timeout: .byte 0
actual: .byte 0
expected: .byte 0
header:
 .byte "MGK DIAGNOSTICS",13,"R RAM B BANK V VRAM I IO",13,"C CPU A VRAM ADVANCE",13,"P PASS F FAIL T TOTAL",13,"R/V FAIL: ADDR EXP GOT (HEX)",13,"Q IRQ X/Y MOVE M REM F FRAME",13,"U/W VRAM XY G GLYPH",13,"H MASKED 0-3 TIMER IRQ",13,"NEW FAIL: EXP GOT (HEX)",13,0
