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
jmp entry_init
jmp entry_read_sector
jmp entry_write_sector
jmp entry_fat_mount
jmp entry_fat_root
jmp entry_fat_get
jmp entry_fat_set
jmp entry_fat_alloc
jmp entry_fat_dir_open
jmp entry_fat_dir_next
jmp entry_fat_find
jmp entry_capacity
jmp entry_format_card
entry_init:
 tsx
 stx $7c54
 jmp init
entry_read_sector:
 tsx
 stx $7c54
 jmp read_sector
entry_write_sector:
 tsx
 stx $7c54
 jmp write_sector
entry_fat_mount:
 tsx
 stx $7c54
 jmp fat_mount
entry_fat_root:
 tsx
 stx $7c54
 jmp fat_root
entry_fat_get:
 tsx
 stx $7c54
 jmp fat_get
entry_fat_set:
 tsx
 stx $7c54
 jmp fat_set
entry_fat_alloc:
 tsx
 stx $7c54
 jmp fat_alloc
entry_fat_dir_open:
 tsx
 stx $7c54
 jmp fat_dir_open
entry_fat_dir_next:
 tsx
 stx $7c54
 jmp fat_dir_next
entry_fat_find:
 tsx
 stx $7c54
 jmp fat_find
entry_capacity:
 tsx
 stx $7c54
 jmp capacity
entry_format_card:
 tsx
 stx $7c54
 jmp format_card
; A=outgoing byte, returns incoming byte; X/Y preserved.
transfer:
 sta SPI
 phx
 phy
 ldx #0
 ldy #4
@wait:
 bit CTL
 bpl @ready
 dex
 bne @wait
 dey
 bne @wait
 ; Abort entire disk operation using saved entry stack pointer.
 ldx $7c54
 txs
 lda #$e3
 sec
 rts
@ready:
 ply
 plx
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

; CSD v2 capacity, 32-bit sector count at $7C50 (zero on overflow).
CAP=$7c50
capacity:
 jsr zeroarg
 lda #1
 sta CRC
 lda #9
 jsr command
 jne fail
 ldx #0
 ldy #0
@poll:
 jsr dummy
 cmp #$fe
 beq @read
 cmp #$ff
 jne fail
 dex
 bne @poll
 dey
 bne @poll
 jmp fail
@read:
 ldx #0
@csd:
 jsr dummy
 sta BUF,x
 inx
 cpx #16
 bne @csd
 jsr dummy
 jsr dummy
 lda BUF
 and #$c0
 cmp #$40
 jne fail
 lda BUF+9
 sta CAP
 lda BUF+8
 sta CAP+1
 lda BUF+7
 and #$3f
 sta CAP+2
 stz CAP+3
 inc CAP
 bne @shift
 inc CAP+1
 bne @shift
 inc CAP+2
@shift:
 ldx #10
@bit:
 asl CAP
 rol CAP+1
 rol CAP+2
 rol CAP+3
 jcs fail
 dex
 bne @bit
 jmp success
; Initial formatter accepts only the supported 8192-sector geometry.
; Refuse all other capacities before writing anything.
format_card:
 lda #13
 jsr $ffee
 lda #'I'
 jsr $ffee
 stz MOUNTED
 jsr init
 jcs fat_return
 lda #'C'
 jsr $ffee
 jsr capacity
 jcs fat_return
 lda CAP
 ora CAP+2
 ora CAP+3
 jne fat_invalid
 lda CAP+1
 cmp #32
 jne fat_invalid
 lda #'F'
 jsr $ffee
 jsr clear_buffer
 ldx #0
@bpb:
 lda format_bpb,x
 sta BUF,x
 inx
 cpx #62
 bne @bpb
 lda #$55
 sta BUF+510
 lda #$aa
 sta BUF+511
 stz LBA
 stz LBA+1
 stz LBA+2
 stz LBA+3
 jsr write_sector
 jcs fat_return
 jsr clear_buffer
 lda #1
 sta LBA
@sector:
 lda LBA
 cmp #1
 beq @header
 cmp #33
 beq @header
 bra @write
@header:
 lda #$f8
 sta BUF
 lda #$ff
 sta BUF+1
 sta BUF+2
 sta BUF+3
@write:
 jsr write_sector
 jcs fat_return
 stz BUF
 stz BUF+1
 stz BUF+2
 stz BUF+3
 inc LBA
 lda LBA
 and #7
 bne @nodot
 lda #'.'
 jsr $ffee
@nodot:
 lda LBA
 cmp #97
 bne @sector
 lda #'M'
 jsr $ffee
 jsr fat_mount
 php
 pha
 lda #13
 jsr $ffee
 pla
 plp
 rts
clear_buffer:
 lda #0
 tax
@loop:
 sta BUF,x
 sta BUF+256,x
 inx
 bne @loop
 rts
format_bpb:
 .byte $eb,$3c,$90,"MGK FAT "
 .word 512
 .byte 1
 .word 1
 .byte 2
 .word 512,8192
 .byte $f8
 .word 32,32,64
 .dword 0,0
 .byte $80,0,$29
 .dword $65020001
 .byte "NO NAME    ","FAT16   "
