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
 ; Test upper RAM outside diagnostic code and firmware workspaces.
 lda #0
 sta ptr
 lda #$a0
 sta ptr+1
ram_page:
 ldy #0
ram_write:
 tya
 eor ptr+1
 sta (ptr),y
 iny
 bne ram_write
ram_read:
 tya
 eor ptr+1
 cmp (ptr),y
 bne ram_fail
 iny
 bne ram_read
 inc ptr+1
 lda ptr+1
 cmp #$b8
 bne ram_page
 ldx #0
 bra ram_report
ram_fail:
 ldx #1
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
header:
 .byte "MGK DIAGNOSTICS",13,"R RAM B BANK V VRAM I IO",13,"P PASS F FAIL T TOTAL",13,0
