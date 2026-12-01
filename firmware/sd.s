.setcpu "65C02"
.macpack longbranch
.segment "CODE"
; Bank 2 ABI: fixed sector buffer $7D00-$7EFF, LBA little endian $7CF0.
; Reserve $7C00-$7EFF before calling from BASIC.
LBA=$7cf0
ARG=$7cf4
CRC=$7cf8
CMD=$7cf9
BUF=$7d00
SPI=$7ffb
CTL=$7ffc
jmp init
jmp read_sector
jmp write_sector
jmp fat_mount
jmp fat_root
jmp fat_get
jmp fat_set
jmp fat_alloc
jmp fat_dir_open
jmp fat_dir_next
jmp fat_find
; A=outgoing byte, returns incoming byte; X/Y preserved.
transfer:
 sta SPI
@wait:
 bit CTL
 bmi @wait
 lda SPI
 rts
dummy:
 lda #$ff
 bra transfer
release:
 lda CTL
 and #2
 sta CTL
 jmp dummy
; A=command number, ARG little endian, CRC supplied.
command:
 sta CMD
 jsr release
 lda CTL
 and #2
 ora #1
 sta CTL
 jsr dummy
 lda CMD
 ora #$40
 jsr transfer
 ldx #3
@arg:
 lda ARG,x
 jsr transfer
 dex
 bpl @arg
 lda CRC
 jsr transfer
 ldx #16
@response:
 jsr dummy
 bpl @done
 dex
 bne @response
 lda #$ff
@done:
 rts
fail:
 pha
 jsr release
 pla
 sec
 rts
success:
 jsr release
 lda #0
 clc
 rts
zeroarg:
 stz ARG
 stz ARG+1
 stz ARG+2
 stz ARG+3
 rts
init:
 lda #2
 sta CTL
 ldy #10
@clock:
 jsr dummy
 dey
 bne @clock
 jsr zeroarg
 lda #$95
 sta CRC
 lda #0
 jsr command
 cmp #1
 jne fail
 lda #$aa
 sta ARG
 lda #1
 sta ARG+1
 lda #$87
 sta CRC
 lda #8
 jsr command
 cmp #1
 jne fail
 jsr dummy
 jsr dummy
 jsr dummy
 cmp #1
 jne fail
 jsr dummy
 cmp #$aa
 jne fail
 lda #1
 sta CRC
 ldy #0
@initloop:
 jsr zeroarg
 lda #55
 jsr command
 cmp #2
 jcs fail
 lda #$40
 sta ARG+3
 lda #41
 jsr command
 beq @ready
 cmp #1
 jne fail
 dey
 bne @initloop
 lda #$ff
 jmp fail
@ready:
 jsr zeroarg
 lda #58
 jsr command
 jne fail
 jsr dummy
 and #$c0
 cmp #$c0
 jne fail
 jsr dummy
 jsr dummy
 jsr dummy
 jsr release
 stz CTL
 lda #0
 clc
 rts
sectorarg:
 ldx #3
@copy:
 lda LBA,x
 sta ARG,x
 dex
 bpl @copy
 lda #1
 sta CRC
 rts
read_sector:
 jsr sectorarg
 lda #17
 jsr command
 beq @token
 jmp fail
@token:
 ldy #0
 ldx #0
@poll:
 jsr dummy
 cmp #$fe
 beq @data
 cmp #$ff
 bne @error
 dex
 bne @poll
 dey
 bne @poll
@error:
 jmp fail
@data:
 ldx #0
@first:
 jsr dummy
 sta BUF,x
 inx
 bne @first
@second:
 jsr dummy
 sta BUF+$100,x
 inx
 bne @second
 jsr dummy
 jsr dummy
 jmp success
write_sector:
 jsr sectorarg
 lda #24
 jsr command
 beq @data
 jmp fail
@data:
 jsr dummy
 lda #$fe
 jsr transfer
 ldx #0
@first:
 lda BUF,x
 jsr transfer
 inx
 bne @first
@second:
 lda BUF+$100,x
 jsr transfer
 inx
 bne @second
 jsr dummy
 jsr dummy
 jsr dummy
 and #$1f
 cmp #5
 beq @busy
 jmp fail
@busy:
 ldx #0
 ldy #0
@poll:
 jsr dummy
 cmp #$ff
 beq @done
 dex
 bne @poll
 dey
 bne @poll
 jmp fail
@done:
 jmp success

.include "fat16.inc"
