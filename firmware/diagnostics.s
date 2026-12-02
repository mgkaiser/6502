.setcpu "65C02"
.segment "CODE"
; Loaded at $4000; destructive to BASIC, reset to exit.
ptr=$06
failures=$0a
start:
 sei
 cld
 stz failures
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
header:
 .byte "MGK DIAGNOSTICS",13,"R RAM B BANK V VRAM I IO",13,"C CPU A VRAM ADVANCE",13,"P PASS F FAIL T TOTAL",13,"R/V FAIL: ADDR EXP GOT (HEX)",13,0
