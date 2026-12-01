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
jmp test_alloc
jmp test_data
jmp test_release
jmp fat_entry_write
jmp fat_data_lba
jmp fat_free_slot
jmp test_directory
jmp file_save
jmp file_load
jmp disk_command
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

; Demo-only tests. Backup sector in $7800-$79ff, no BASIC caller.
; Save cluster and original FAT value; verify each FAT independently.
TESTCL=$7c60
TESTERR=$7c62
TESTLBA=$7c64
test_alloc:
 jsr fat_alloc
 jcs test_return
 lda CLUSTER
 sta TESTCL
 lda CLUSTER+1
 sta TESTCL+1
 lda #$ff
 sta FATVAL
 sta FATVAL+1
 jsr test_verify_fats
 jcc test_return
 pha
 jsr test_release
 pla
 sec
test_return:
 rts
; FATVAL is expected value; verify raw entries in both copies.
test_verify_fats:
 jsr fat_address
 jcs test_return
 jsr read_sector
 jcs test_return
 jsr test_compare_fat
 jcs test_return
 lda FATCOUNT
 cmp #2
 jne test_good
 clc
 lda LBA
 adc FATSIZE
 sta LBA
 lda LBA+1
 adc FATSIZE+1
 sta LBA+1
 jsr read_sector
 jcs test_return
 jmp test_compare_fat
test_compare_fat:
 lda CLUSTER
 asl
 tax
 bcs @upper
 lda BUF,x
 cmp FATVAL
 jne test_bad
 lda BUF+1,x
 bra @high
@upper:
 lda BUF+256,x
 cmp FATVAL
 bne test_bad
 lda BUF+257,x
@high:
 cmp FATVAL+1
 bne test_bad
test_good:
 lda #0
 clc
 rts
test_bad:
 lda #$e3
 sec
 rts
test_release:
 lda TESTCL
 sta CLUSTER
 lda TESTCL+1
 sta CLUSTER+1
 stz FATVAL
 stz FATVAL+1
 jsr fat_set
 jcs test_return
 jmp test_verify_fats
test_data:
 ; Allocated cluster is isolated from existing files.
 sec
 lda TESTCL
 sbc #2
 tax
 lda TESTCL+1
 sbc #0
 tay
 txa
 clc
 adc DATASTART
 sta TESTLBA
 tya
 adc DATASTART+1
 sta TESTLBA+1
 jsr test_set_lba
 jsr read_sector
 jcs test_data_fail
 ldx #0
@backup:
 lda BUF,x
 sta $7800,x
 eor #$ff
 sta BUF,x
 lda BUF+256,x
 sta $7900,x
 eor #$ff
 sta BUF+256,x
 inx
 bne @backup
 stz TESTERR
 jsr write_sector
 bcs @record
 jsr read_sector
 bcs @record
 ldx #0
@compare:
 lda $7800,x
 eor #$ff
 cmp BUF,x
 bne @mismatch
 lda $7900,x
 eor #$ff
 cmp BUF+256,x
 bne @mismatch
 inx
 bne @compare
 bra @restore
@mismatch:
 lda #$e3
@record:
 sta TESTERR
 lda TESTERR
 bne @restore
 inc TESTERR
@restore:
 ldx #0
@copy:
 lda $7800,x
 sta BUF,x
 lda $7900,x
 sta BUF+256,x
 inx
 bne @copy
 jsr test_set_lba
 jsr write_sector
 bcs @restore_error
 jsr read_sector
 bcs @restore_error
 ldx #0
@verify:
 lda BUF,x
 cmp $7800,x
 bne @restore_error
 lda BUF+256,x
 cmp $7900,x
 bne @restore_error
 inx
 bne @verify
 lda TESTERR
 beq @ok
 bra test_data_fail
@restore_error:
 lda #$e4
 bra test_data_fail
@ok:
 clc
 rts
test_data_fail:
 pha
 jsr test_release
 pla
 sec
 rts
test_set_lba:
 lda TESTLBA
 sta LBA
 lda TESTLBA+1
 sta LBA+1
 stz LBA+2
 stz LBA+3
 rts

; Directory lifecycle test. Refuse to overwrite an existing TEST.DAT.
test_directory:
 ldx #10
@name:
 lda test_name,x
 sta NAME83,x
 dex
 bpl @name
 jsr fat_find
 jcc test_bad
 cmp #$e2
 jne test_return
 jsr fat_free_slot
 jcs test_return
 lda $7c50
 sta $7c66
 lda $7c51
 sta $7c67
 lda $7c52
 sta $7c68
 jsr test_alloc
 jcs test_return
 jsr fat_data_lba
 jcs @cleanup
 ; Independently verify LBA - DATASTART + 2 = allocated cluster.
 sec
 lda LBA
 sbc DATASTART
 tax
 lda LBA+1
 sbc DATASTART+1
 tay
 txa
 clc
 adc #2
 tax
 tya
 adc #0
 cmp TESTCL+1
 jne @bad
 cpx TESTCL
 jne @bad
 ldx #31
 lda #0
@clear:
 sta DIRENT,x
 dex
 bpl @clear
 ldx #10
@copy:
 lda NAME83,x
 sta DIRENT,x
 dex
 bpl @copy
 lda #$20
 sta DIRENT+11
 lda TESTCL
 sta DIRENT+26
 lda TESTCL+1
 sta DIRENT+27
 jsr fat_entry_write
 jcs @cleanup
 jsr fat_find
 jcs @cleanup
 lda DIRENT+26
 cmp TESTCL
 bne @bad
 lda DIRENT+27
 cmp TESTCL+1
 bne @bad
 lda DIRENT+11
 cmp #$20
 bne @bad
 lda #$e5
 sta DIRENT
 jsr fat_entry_write
 jcs @cleanup
 jsr fat_find
 bcc @bad
 cmp #$e2
 bne @cleanup
 jsr fat_free_slot
 bcs @cleanup
 lda $7c50
 cmp $7c66
 bne @bad
 lda $7c51
 cmp $7c67
 bne @bad
 lda $7c52
 cmp $7c68
 bne @bad
 jmp test_release
@bad:
 lda #$e3
@cleanup:
 ; On error leave allocation intact if directory write may have occurred.
 ; Avoid releasing a cluster potentially referenced by a live entry.
 sec
 rts
test_name: .byte "TEST    DAT"

; File ABI: NAME83, $7c80 pointer, $7c82 byte count/capacity.
; $7c84 first cluster, $7c86 previous, $7c88 original length.
; Zero page $06/07 saved by fixed ROM wrapper.
file_save:
 jsr fat_mount
 jcs fat_return
 jsr fat_find
 jcc fat_invalid
 cmp #$e2
 jne fat_return
 jsr fat_free_slot
 jcs fat_return
 stz $7c84
 stz $7c85
 stz $7c86
 stz $7c87
 lda $7c82
 sta $7c88
 lda $7c83
 sta $7c89
@sector:
 jsr fat_alloc
 jcs fat_return
 lda CLUSTER
 sta $7c8a
 lda CLUSTER+1
 sta $7c8b
 lda $7c84
 ora $7c85
 bne @link
 lda CLUSTER
 sta $7c84
 lda CLUSTER+1
 sta $7c85
 bra @data
@link:
 lda CLUSTER
 sta FATVAL
 lda CLUSTER+1
 sta FATVAL+1
 lda $7c86
 sta CLUSTER
 lda $7c87
 sta CLUSTER+1
 jsr fat_set
 jcs fat_return
@data:
 lda $7c8a
 sta CLUSTER
 sta $7c86
 lda $7c8b
 sta CLUSTER+1
 sta $7c87
 jsr fat_data_lba
 jcs fat_return
 jsr file_pointer
 ldx #0
 ldy #0
@lo:
 jsr file_take
 sta BUF,x
 inx
 bne @lo
@hi:
 jsr file_take
 sta BUF+256,x
 inx
 bne @hi
 jsr file_store_pointer
 jsr write_sector
 jcs fat_return
 lda $7c82
 ora $7c83
 jne @sector
 ldx #31
 lda #0
@clear:
 sta DIRENT,x
 dex
 bpl @clear
 ldx #10
@name:
 lda NAME83,x
 sta DIRENT,x
 dex
 bpl @name
 lda #$20
 sta DIRENT+11
 lda $7c84
 sta DIRENT+26
 lda $7c85
 sta DIRENT+27
 lda $7c88
 sta DIRENT+28
 lda $7c89
 sta DIRENT+29
 jmp fat_entry_write
file_pointer:
 lda $7c80
 sta $06
 lda $7c81
 sta $07
 rts
file_store_pointer:
 lda $06
 sta $7c80
 lda $07
 sta $7c81
 rts
file_take:
 lda $7c82
 ora $7c83
 beq @zero
 lda ($06)
 pha
 jsr file_advance
 pla
 rts
@zero:
 lda #0
 rts
file_advance:
 inc $06
 bne :+
 inc $07
:
 lda $7c82
 bne :+
 dec $7c83
:
 dec $7c82
 rts
file_load:
 jsr fat_mount
 jcs fat_return
 jsr fat_find
 jcs fat_return
 lda DIRENT+11
 and #$18
 jne fat_invalid
 lda DIRENT+30
 ora DIRENT+31
 jne fat_invalid
 lda DIRENT+29
 cmp $7c83
 bcc @size
 jne fat_invalid
 lda DIRENT+28
 cmp $7c82
 bcc @size
 jne fat_invalid
@size:
 lda DIRENT+28
 sta $7c82
 lda DIRENT+29
 sta $7c83
 lda $7c82
 ora $7c83
 jeq fat_invalid
 lda DIRENT+26
 sta CLUSTER
 lda DIRENT+27
 sta CLUSTER+1
@sector:
 jsr fat_data_lba
 jcs fat_return
 jsr read_sector
 jcs fat_return
 jsr file_pointer
 ldx #0
@lo:
 lda BUF,x
 jsr file_put
 inx
 bne @lo
@hi:
 lda BUF+256,x
 jsr file_put
 inx
 bne @hi
 jsr file_store_pointer
 lda $7c82
 ora $7c83
 beq @done
 jsr fat_get
 jcs fat_return
 lda FATVAL
 sta CLUSTER
 lda FATVAL+1
 sta CLUSTER+1
 bra @sector
@done:
 lda #0
 clc
 rts
file_put:
 pha
 lda $7c82
 ora $7c83
 beq @skip
 pla
 sta ($06)
 jmp file_advance
@skip:
 pla
 rts
