.setcpu "65C02"
.segment "CODE"
; Loaded at $4000; destructive to BASIC, reset to exit.
ptr=$06
failures=$0a
start:
 sei
 cld
 stz failures
 stz diag_lines
 stz total_tests
 lda $bbc0
 sta saved_handler
 lda $bbc1
 sta saved_handler+1
 stz $bf8d
 jsr $ffd0
 lda #<header
 sta ptr
 lda #>header
 sta ptr+1
header_loop:
 lda (ptr)
 beq ram_start
 jsr diag_out
 inc ptr
 bne header_loop
 inc ptr+1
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
 jsr diag_out
 pla
 jsr hexbyte
 lda #32
 jsr diag_out
 lda (ptr),y
 jsr hexbyte
 lda #13
 jsr diag_out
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
 jsr diag_out
 pla
 jsr hexbyte
 ; Do not read the advanced pointer: rewind to failing address.
 stz $bff0
 lda #$e0
 sta $bff1
 sty $bff2
 lda #32
 jsr diag_out
 lda $bff3
 jsr hexbyte
 lda #13
 jsr diag_out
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
 jsr irq_api_test
 jsr reu_test
 jsr video_dma_test
 jsr kernal_dma_test
 jsr kd_extended_test
 jsr gdc_diag
 ; Summary is not itself a test. Reserve space before printing.
 lda diag_lines
 cmp #20
 bcc summary
 jsr next_diag_page
summary:
 ldx #0
@title:
 lda summary_title,x
 beq @counts
 jsr $ffee
 inx
 bra @title
@counts:
 lda total_tests
 jsr decimal_byte
 ldx #0
@passed:
 lda passed_label,x
 beq @pass_count
 jsr $ffee
 inx
 bra @passed
@pass_count:
 lda total_tests
 sec
 sbc failures
 jsr decimal_byte
 ldx #0
@failed:
 lda failed_label,x
 beq @fail_count
 jsr $ffee
 inx
 bra @failed
@fail_count:
 lda failures
 jsr decimal_byte
 lda #13
 jsr $ffee
 lda #'T'
 jsr $ffee
 lda #':'
 jsr $ffee
 lda failures
 beq @ok
 lda #'F'
 bra @result
@ok:
 lda #'P'
@result:
 jsr $ffee
 lda #13
 jsr $ffee
halt:
 jmp halt
; A=test identifier, X=0 pass, nonzero fail.
report:
 inc total_tests
 jsr diag_out
 lda #':'
 jsr diag_out
 cpx #0
 beq pass
 inc failures
 lda #'F'
 bra print_result
pass:
 lda #'P'
print_result:
 jsr diag_out
 lda #13
 jmp diag_out
 ; Paginate at 26 lines, leaving room for prompt and failure details.
 ; Preserve registers and flags just like K_COUT.
diag_out:
 php
 pha
 phx
 phy
 jsr $ffee
 cmp #13
 bne @done
 inc diag_lines
 lda diag_lines
 cmp #26
 bcc @done
 jsr next_diag_page
@done:
 ply
 plx
 pla
 plp
 rts
next_diag_page:
 ldx #0
@prompt:
 lda page_prompt,x
 beq @key
 jsr $ffee
 inx
 bra @prompt
@key:
 ; Poll FIFO directly, avoiding cursor rendering or scroll.
 lda $bff9
 and #1
 beq @key
 lda $bff8
 jsr $ffd0
 stz diag_lines
 rts
decimal_byte:
 ldx #0
@hundreds:
 cmp #100
 bcc @hundred_done
 sec
 sbc #100
 inx
 bra @hundreds
@hundred_done:
 pha
 txa
 ora #$30
 jsr $ffee
 pla
 ldx #0
@tens:
 cmp #10
 bcc @tens_done
 sec
 sbc #10
 inx
 bra @tens
@tens_done:
 pha
 txa
 ora #$30
 jsr $ffee
 pla
 ora #$30
 jmp $ffee
total_tests: .byte 0
summary_title: .byte 13,"DIAGNOSTIC SUMMARY",13,"TESTS:  ",0
passed_label: .byte 13,"PASSED: ",0
failed_label: .byte 13,"FAILED: ",0
diag_lines: .byte 0
page_prompt: .byte "PRESS ANY KEY TO CONTINUE",0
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
 jmp diag_out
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
 jsr diag_out
 lda actual
 jsr hexbyte
 lda #13
 jsr diag_out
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
irq_api_test:
 sei
 stz $bf8d
 stz $bf85
 stz $bf87
 lda #$ff
 sta $bf89
 sta $bf8b
 stz timer_hits
 ; J: install source 9 and verify pointer and carry.
 lda #9
 ldx #<timer0
 ldy #>timer0
 jsr $f009
 bcs @install_fail
 lda $bbd2
 cmp #<timer0
 bne @install_fail
 lda $bbd3
 cmp #>timer0
 bne @install_fail
 ldx #0
 bra @install_report
@install_fail:
 ldx #1
@install_report:
 lda #'J'
 jsr report
 ; E: enable source 9, preserve SEI, then deliver a real timer IRQ.
 lda #9
 jsr $f00c
 bcs @enable_fail
 php
 pla
 and #4
 beq @enable_fail
 lda $bf85
 cmp #2
 bne @enable_fail
 lda $bf8d
 and #1
 beq @enable_fail
 stz $bf92
 lda #$ff
 sta $bf90
 stz $bf91
 lda #1
 sta $bf92
 cli
 ldy #0
@wait:
 dey
 bne @wait
 sei
 lda timer_hits
 cmp #1
 bne @enable_fail
 ldx #0
 bra @enable_report
@enable_fail:
 sei
 ldx #1
@enable_report:
 lda #'E'
 jsr report
 ; D: disable with I clear; expiry remains pending but not delivered.
 cli
 lda #9
 jsr $f00f
 bcs @disable_fail
 php
 pla
 and #4
 bne @disable_fail
 lda $bf85
 and #2
 bne @disable_fail
 lda #1
 sta $bf92
 ldy #0
@masked_wait:
 dey
 bne @masked_wait
 sei
 lda timer_hits
 cmp #1
 bne @disable_fail
 lda $bf81
 and #2
 beq @disable_fail
 ldx #0
 bra @disable_report
@disable_fail:
 sei
 ldx #1
@disable_report:
 lda #'D'
 jsr report
 stz $bf8d
 stz $bf85
 lda #2
 sta $bf89
 ; N: reject out-of-range sources without changing masks.
 lda #32
 jsr $f009
 bcc @invalid_fail
 lda #255
 jsr $f00c
 bcc @invalid_fail
 lda #32
 jsr $f00f
 bcc @invalid_fail
 lda $bf85
 ora $bf87
 ora $bf8d
 bne @invalid_fail
 ldx #0
 bra @invalid_report
@invalid_fail:
 ldx #1
@invalid_report:
 lda #'N'
 jsr report
 ; Z: boundary source 31, independent enable/disable.
 lda #31
 ldx #<timer0
 ldy #>timer0
 jsr $f009
 bcs @boundary_fail
 lda $bbfe
 cmp #<timer0
 bne @boundary_fail
 lda $bbff
 cmp #>timer0
 bne @boundary_fail
 lda #31
 jsr $f00c
 bcs @boundary_fail
 lda $bf87
 cmp #$80
 bne @boundary_fail
 lda #31
 jsr $f00f
 bcs @boundary_fail
 lda $bf87
 bne @boundary_fail
 ldx #0
 bra @boundary_report
@boundary_fail:
 ldx #1
@boundary_report:
 stz $bf8d
 stz $bf87
 lda #'Z'
 jsr report
 rts

; REU tests use scratch RAM outside diagnostic image and KERNAL workspace.
reu_test:
 sei
 stz $bf8d
 stz $bf84
 lda #8
 sta $bf88
 stz $bfca
 lda #6
 sta $bfc0
 lda #$34
 sta $bfc2
 lda #$12
 sta $bfc3
 lda #$56
 sta $bfc4
 lda #$78
 sta $bfc5
 lda #1
 sta $bfc6
 lda #16
 sta $bfc7
 stz $bfc8
 lda $bfc2
 cmp #$34
 bne @a_fail
 lda $bfc3
 cmp #$12
 bne @a_fail
 lda $bfc4
 cmp #$56
 bne @a_fail
 lda $bfc5
 cmp #$78
 bne @a_fail
 lda $bfc6
 cmp #1
 bne @a_fail
 lda $bfc7
 cmp #16
 bne @a_fail
 lda $bfc8
 bne @a_fail
 ldx #0
 bra @a_report
@a_fail:
 ldx #1
@a_report:
 lda #'A'
 jsr reu_report
 lda $bfcc
 cmp #18
 bcc @b_fail
 cmp #25
 bcs @b_fail
 ldx #0
 bra @b_report
@b_fail:
 ldx #1
@b_report:
 lda #'B'
 jsr reu_report
 ldx #15
@seed:
 txa
 eor #$a5
 sta $a200,x
 stz $a300,x
 dex
 bpl @seed
 jsr reu_setup
 lda #$80
 sta $bfc1
 jsr reu_wait
 cmp #2
 bne @c_fail
 ldx #0
 bra @c_report
@c_fail:
 ldx #1
@c_report:
 lda #'C'
 jsr reu_report
 lda #$a3
 sta $bfc3
 lda #$81
 sta $bfc1
 jsr reu_wait
 cmp #2
 bne @d_fail
 ldx #0
 bra @d_report
@d_fail:
 ldx #1
@d_report:
 lda #'D'
 jsr reu_report
 ldy #15
@compare:
 tya
 eor #$a5
 cmp $a300,y
 bne @e_fail
 dey
 bpl @compare
 ldx #0
 bra @e_report
@e_fail:
 ldx #1
@e_report:
 lda #'E'
 jsr reu_report
 lda #$5a
 sta $bfcb
 lda #$82
 sta $bfc1
 jsr reu_wait
 cmp #2
 bne @f_fail
 lda #$81
 sta $bfc1
 jsr reu_wait
 cmp #2
 bne @f_fail
 ldy #15
@fill:
 lda $a300,y
 cmp #$5a
 bne @f_fail
 dey
 bpl @fill
 ldx #0
 bra @f_report
@f_fail:
 ldx #1
@f_report:
 lda #'F'
 jsr reu_report
 jsr reu_setup
 lda #$f8
 sta $bfc4
 lda #$ff
 sta $bfc5
 stz $bfc6
 lda #$80
 sta $bfc1
 jsr reu_wait
 cmp #2
 bne @g_fail
 lda #$a3
 sta $bfc3
 lda #$81
 sta $bfc1
 jsr reu_wait
 cmp #2
 bne @g_fail
 ldy #15
@cross:
 tya
 eor #$a5
 cmp $a300,y
 bne @g_fail
 dey
 bpl @cross
 ldx #0
 bra @g_report
@g_fail:
 ldx #1
@g_report:
 lda #'G'
 jsr reu_report
 jsr reu_setup
 lda #$ff
 sta $bfc4
 sta $bfc5
 sta $bfc6
 lda #$80
 sta $bfc1
 jsr reu_wait
 cmp #4
 bne @h_fail
 ldx #0
 bra @h_report
@h_fail:
 ldx #1
@h_report:
 lda #'H'
 jsr reu_report
 jsr reu_setup
 lda #$bf
 sta $bfc3
 lda #$81
 sta $bfc1
 jsr reu_wait
 cmp #4
 bne @i_fail
 lda #$c0
 sta $bfc3
 lda #$81
 sta $bfc1
 jsr reu_wait
 cmp #4
 bne @i_fail
 ldx #0
 bra @i_report
@i_fail:
 ldx #1
@i_report:
 lda #'I'
 jsr reu_report
 jsr reu_setup
 ldx #$37
 ldy #$69
 sec
 lda #$80
 sta $bfc1
 bcc @j_fail
 cmp #$80
 bne @j_fail
 cpx #$37
 bne @j_fail
 cpy #$69
 bne @j_fail
 jsr reu_wait
 cmp #2
 bne @j_fail
 ldx #0
 bra @j_report
@j_fail:
 ldx #1
@j_report:
 lda #'J'
 jsr reu_report
 stz reu_hits
 lda #<reu_handler
 sta $bbc6
 lda #>reu_handler
 sta $bbc7
 lda #8
 sta $bf88
 sta $bf84
 lda #1
 sta $bfca
 sta $bf8d
 cli
 lda #$80
 sta $bfc1
 jsr reu_wait
 ldy #0
@irqwait:
 dey
 bne @irqwait
 sei
 stz $bf8d
 stz $bf84
 lda reu_hits
 cmp #1
 bne @k_fail
 ldx #0
 bra @k_report
@k_fail:
 ldx #1
@k_report:
 lda #'K'
 jsr reu_report
 sei
 stz $bf8d
 stz $bf84
 lda #8
 sta $bf88
 lda #$80
 sta $bfc1
 jsr reu_wait
 cmp #2
 bne @l_fail
 lda $bf80
 and #8
 beq @l_fail
 lda #8
 sta $bf88
 lda $bf80
 and #8
 bne @l_fail
 ldx #0
 bra @l_report
@l_fail:
 ldx #1
@l_report:
 lda #'L'
 jsr reu_report
 ; RM: long fill must still be busy when CPU executes next instruction.
 stz $bfca
 jsr reu_setup
 stz $bfc7
 lda #1
 sta $bfc8
 lda #$82
 sta $bfc1
 lda $bfc0
 and #1
 beq @m_fail
 jsr reu_wait
 cmp #2
 bne @m_fail
 ldx #0
 bra @m_report
@m_fail:
 ldx #1
@m_report:
 lda #'M'
 jsr reu_report
 stz $bfca
 lda #8
 sta $bf88
 lda #6
 sta $bfc0
 rts
reu_setup:
 stz $bfc2
 lda #$a2
 sta $bfc3
 stz $bfc4
 stz $bfc5
 stz $bfc6
 lda #16
 sta $bfc7
 stz $bfc8
 rts
reu_wait:
 phx
 ldx #0
@poll:
 lda $bfc0
 and #7
 cmp #1
 bne @exit
 dex
 bne @poll
@exit:
 plx
 rts
reu_handler:
 inc reu_hits
 rts
reu_hits: .byte 0
reu_report:
 pha
 lda #'R'
 jsr diag_out
 pla
 jmp report


; VRAM DMA scratch: $1FFF8-$20007, $30000-$300FF, $31000-$310FF.
; REU scratch $0200-$02FF. No palette or sprite descriptor writes.
video_dma_test:
 sei
 stz $bf8d
 stz $bf84
 stz $bfca
 lda #8
 sta $bf88
 lda #3
 sta $bfc9
 lda $bfc9
 cmp #3
 bne @A_fail
 ldx #0
 bra @A_report
@A_fail:
 ldx #1
@A_report:
 lda #'A'
 jsr video_dma_report
 jsr video_dma_setup
 ; CPU seeds a pattern across the 64K boundary.
 lda #$f8
 sta $bff0
 lda #$ff
 sta $bff1
 lda #1
 sta $bff2
 sta $bff4
 ldx #0
@seed:
 txa
 eor #$c3
 sta $bff3
 inx
 cpx #16
 bne @seed
 lda #$83
 sta $bfc1
 jsr reu_wait
 cmp #2
 bne @B_fail
 ldx #0
 bra @B_report
@B_fail:
 ldx #1
@B_report:
 lda #'B'
 jsr video_dma_report
 jsr video_dma_setup
 stz $bfc2
 stz $bfc3
 lda #3
 sta $bfc9
 lda #$84
 sta $bfc1
 jsr reu_wait
 cmp #2
 bne @C_fail
 ldx #0
 bra @C_report
@C_fail:
 ldx #1
@C_report:
 lda #'C'
 jsr video_dma_report
 stz $bff0
 stz $bff1
 lda #3
 sta $bff2
 lda #1
 sta $bff4
 ldx #0
@verify:
 txa
 eor #$c3
 cmp $bff3
 bne @D_fail
 inx
 cpx #16
 bne @verify
 ldx #0
 bra @D_report
@D_fail:
 ldx #1
@D_report:
 lda #'D'
 jsr video_dma_report
 jsr video_dma_setup
 ; Both directions reject a range beyond $3FFFF.
 lda #$f8
 sta $bfc2
 lda #$ff
 sta $bfc3
 lda #3
 sta $bfc9
 lda #$83
 sta $bfc1
 jsr reu_wait
 cmp #4
 bne @E_fail
 lda #$84
 sta $bfc1
 jsr reu_wait
 cmp #4
 bne @E_fail
 ldx #0
 bra @E_report
@E_fail:
 ldx #1
@E_report:
 lda #'E'
 jsr video_dma_report
 jsr video_dma_long
 stz $bff0
 stz $bff1
 lda #3
 sta $bff2
 lda #1
 sta $bff4
 ldx #0
@longseed:
 txa
 eor #$5a
 sta $bff3
 inx
 bne @longseed
 lda #$83
 sta $bfc1
 lda $bfc0
 and #1
 beq @F_fail
 jsr reu_wait
 cmp #2
 bne @F_fail
 ldx #0
 bra @F_report
@F_fail:
 ldx #1
@F_report:
 lda #'F'
 jsr video_dma_report
 jsr video_dma_long
 lda #$10
 sta $bfc3
 lda #$84
 sta $bfc1
 lda $bfc0
 and #1
 beq @G_fail
 jsr reu_wait
 cmp #2
 bne @G_fail
 stz $bff0
 lda #$10
 sta $bff1
 lda #3
 sta $bff2
 lda #1
 sta $bff4
 ldx #0
@longverify:
 txa
 eor #$5a
 cmp $bff3
 bne @G_fail
 inx
 bne @longverify
 ldx #0
 bra @G_report
@G_fail:
 ldx #1
@G_report:
 lda #'G'
 jsr video_dma_report
 jsr video_dma_long
 lda #$55
 sta $bff0
 lda #$44
 sta $bff1
 lda #2
 sta $bff2
 lda #7
 sta $bff4
 lda #$83
 sta $bfc1
 jsr reu_wait
 cmp #2
 bne @H_fail
 lda $bff0
 cmp #$55
 bne @H_fail
 lda $bff1
 cmp #$44
 bne @H_fail
 lda $bff2
 cmp #2
 bne @H_fail
 lda $bff4
 cmp #7
 bne @H_fail
 ldx #0
 bra @H_report
@H_fail:
 ldx #1
@H_report:
 lda #'H'
 jsr video_dma_report
 jsr video_dma_long
 ; CPU writes a separate VRAM region during DMA.
 stz $bff0
 lda #$20
 sta $bff1
 lda #3
 sta $bff2
 lda #1
 sta $bff4
 lda #$83
 sta $bfc1
 ldx #0
@cpuwrite:
 txa
 eor #$96
 sta $bff3
 inx
 cpx #16
 bne @cpuwrite
 jsr reu_wait
 cmp #2
 bne @I_fail
 stz $bff0
 lda #$20
 sta $bff1
 lda #3
 sta $bff2
 lda #1
 sta $bff4
 ldx #0
@cpuread:
 txa
 eor #$96
 cmp $bff3
 bne @I_fail
 inx
 cpx #16
 bne @cpuread
 ldx #0
 bra @I_report
@I_fail:
 ldx #1
@I_report:
 lda #'I'
 jsr video_dma_report
 jsr video_dma_long
 stz reu_hits
 lda #<reu_handler
 sta $bbc6
 lda #>reu_handler
 sta $bbc7
 lda #8
 sta $bf88
 sta $bf84
 lda #1
 sta $bfca
 sta $bf8d
 cli
 lda #$84
 sta $bfc1
 jsr reu_wait
 sta video_dma_status
 ldy #0
@irqwait:
 dey
 bne @irqwait
 sei
 stz $bf8d
 stz $bf84
 lda video_dma_status
 cmp #2
 bne @J_fail
 lda reu_hits
 cmp #1
 bne @J_fail
 ldx #0
 bra @J_report
@J_fail:
 ldx #1
@J_report:
 lda #'J'
 jsr video_dma_report
 stz $bfca
 stz $bfc9
 lda #8
 sta $bf88
 lda #6
 sta $bfc0
 lda #1
 sta $bff4
 rts
video_dma_setup:
 lda #$f8
 sta $bfc2
 lda #$ff
 sta $bfc3
 lda #1
 sta $bfc9
 stz $bfc4
 lda #2
 sta $bfc5
 stz $bfc6
 lda #16
 sta $bfc7
 stz $bfc8
 rts
video_dma_long:
 jsr video_dma_setup
 stz $bfc2
 stz $bfc3
 lda #3
 sta $bfc9
 stz $bfc7
 lda #1
 sta $bfc8
 rts
video_dma_report:
 pha
 lda #'D'
 jsr diag_out
 pla
 jmp report
video_dma_status: .byte 0

timer_hits: .res 4,0
timer_index: .byte 0
saved_handler: .word 0
ticks: .byte 0
timeout: .byte 0
actual: .byte 0
expected: .byte 0
header:
 .byte "MGK DIAGNOSTICS",13,"R RAM B BANK V VRAM I IO",13,"C CPU A VRAM ADVANCE",13,"P PASS F FAIL T TOTAL",13,"R/V FAIL: ADDR EXP GOT (HEX)",13,"Q IRQ X/Y MOVE M REM F FRAME",13,"U/W VRAM XY G GLYPH",13,"H MASKED 0-3 TIMER IRQ",13,"J INSTALL E ENABLE D DISABLE",13,"N INVALID Z SOURCE 31",13,"NEW FAIL: EXP GOT (HEX)",13,"RA-RM REU DMA AND IRQ",13,"DA-DJ VRAM DMA",13,"KA-KJ KERNAL DMA",13,0

kernal_dma_test:
 sei
 lda #$5a
 sta $06
 lda #$a5
 sta $07
 lda #2
 jsr kd_start
 bcs @a_bad
 jsr $f018
 bcs @a_bad
 cmp #2
 bne @a_bad
 lda $06
 cmp #$5a
 bne @a_bad
 lda $07
 cmp #$a5
 bne @a_bad
 ldx #0
 bra @a_out
@a_bad:
 ldx #1
@a_out:
 lda #'A'
 jsr kd_report
 lda #1
 jsr kd_start
 bcs @b_bad
 ldx #15
@verify:
 lda $a400,x
 cmp #$96
 bne @b_bad
 dex
 bpl @verify
 ldx #0
 bra @b_out
@b_bad:
 ldx #1
@b_out:
 lda #'B'
 jsr kd_report
 lda #$37
 sta $a400
 lda #0
 jsr kd_start
 bcs @c_bad
 stz $a400
 lda #1
 jsr kd_start
 bcs @c_bad
 lda $a400
 cmp #$37
 bne @c_bad
 ldx #0
 bra @c_out
@c_bad:
 ldx #1
@c_out:
 lda #'C'
 jsr kd_report
 lda #5
 jsr kd_start
 bcc @d_bad
 cmp #$80
 bne @d_bad
 ldx #0
 bra @d_out
@d_bad:
 ldx #1
@d_out:
 lda #'D'
 jsr kd_report
 jsr $f01b
 cmp $bfcc
 bne @e_bad
 jsr $f015
 bcs @e_bad
 cmp #2
 bne @e_bad
 ldx #0
 bra @e_out
@e_bad:
 ldx #1
@e_out:
 lda #'E'
 jsr kd_report
 lda #$bf
 sta kd_desc+1
 lda #1
 jsr kd_start
 bcc @f_bad
 and #4
 beq @f_bad
 ldx #0
 bra @f_out
@f_bad:
 ldx #1
@f_out:
 lda #'F'
 jsr kd_report
 lda #6
 sta $bfc0
 rts
kd_start:
 ldx #<kd_desc
 ldy #>kd_desc
 jmp $f012
kd_report:
 pha
 lda #'K'
 jsr diag_out
 pla
 jmp report
kd_desc: .byte 0,$a4,0,0,4,0,16,0,$96,0

kd_extended_test:
 sei
 lda #$f8
 sta $bff0
 lda #$ff
 sta $bff1
 lda #1
 sta $bff2
 sta $bff4
 ldx #0
@seed:
 txa
 eor #$69
 sta $bff3
 inx
 cpx #16
 bne @seed
 lda #3
 ldx #<kd_vsrc
 ldy #>kd_vsrc
 jsr $f012
 bcs @g_bad
 jsr $f018
 bcs @g_bad
 cmp #2
 bne @g_bad
 ldx #0
 bra @g_out
@g_bad:
 ldx #1
@g_out:
 lda #'G'
 jsr kd_report
 lda #4
 ldx #<kd_vdst
 ldy #>kd_vdst
 jsr $f012
 bcs @h_bad
 jsr $f018
 bcs @h_bad
 cmp #2
 bne @h_bad
 jsr kd_vptr
 ldx #0
@verify:
 txa
 eor #$69
 cmp $bff3
 bne @h_bad
 inx
 cpx #16
 bne @verify
 ldx #0
 bra @h_out
@h_bad:
 ldx #1
@h_out:
 lda #'H'
 jsr kd_report
 lda #2
 ldx #<kd_long
 ldy #>kd_long
 jsr $f012
 bcs @i_bad
 and #1
 beq @i_bad
 lda #2
 ldx #<kd_reject
 ldy #>kd_reject
 jsr $f012
 bcc @i_bad
 cmp #1
 bne @i_bad
 lda $bfc4
 ora $bfc5
 bne @i_bad
 lda $bfc6
 cmp #2
 bne @i_bad
 lda $bfcb
 cmp #$a7
 bne @i_bad
 ldx #0
 bra @i_wait
@i_bad:
 ldx #1
@i_wait:
 phx
 jsr $f018
 plx
 bcs @i_error
 cmp #2
 beq @i_out
@i_error:
 ldx #1
@i_out:
 lda #'I'
 jsr kd_report
 lda #4
 ldx #<kd_endpoint
 ldy #>kd_endpoint
 jsr $f012
 bcs @j_bad
 jsr $f018
 bcs @j_bad
 cmp #2
 bne @j_bad
 jsr kd_vptr
 ldx #16
@tail:
 lda $bff3
 cmp #$a7
 bne @j_bad
 dex
 bne @tail
 ldx #0
 bra @j_out
@j_bad:
 ldx #1
@j_out:
 lda #'J'
 jsr kd_report
 stz $bfca
 stz $bfc9
 lda #6
 sta $bfc0
 rts
kd_vptr:
 stz $bff0
 lda #$30
 sta $bff1
 lda #3
 sta $bff2
 lda #1
 sta $bff4
 rts
kd_vsrc: .byte $f8,$ff,1,$f8,$ff,0,16,0,0,0
kd_vdst: .byte 0,$30,3,$f8,$ff,0,16,0,0,0
kd_long: .byte 0,0,0,0,0,2,0,0,$a7,0
kd_reject: .byte 0,0,0,0,4,0,16,0,$19,0
kd_endpoint: .byte 0,$30,3,$f0,$ff,2,16,0,0,0

gdc_diag:
 sei
 lda #$10
 sta $bf88
 lda #2
 ldx #<gd_desc
 ldy #>gd_desc
 jsr $f027
 bcs @bad
 jsr $f021
 bcs @bad
 cmp #2
 bne @bad
 lda $bf80
 and #$10
 beq @bad
 stz $bff0
 lda #$20
 sta $bff1
 lda #3
 sta $bff2
 lda #1
 sta $bff4
 lda $bff3
 cmp #$72
 bne @bad
 lda $bff3
 cmp #$72
 bne @bad
 ldx #0
 bra @out
@bad:
 ldx #1
@out:
 lda #$10
 sta $bf88
 stz $bf3f
 lda #'G'
 jsr diag_out
 lda #'A'
 jsr report
 lda #4
 jsr $f027
 bcc @bad2
 cmp #$80
 bne @bad2
 ldx #0
 bra @out2
@bad2:
 ldx #1
@out2:
 lda #'G'
 jsr diag_out
 lda #'B'
 jmp report
gd_desc: .byte 0,$20,1,$21,$72,0,0,3,1
