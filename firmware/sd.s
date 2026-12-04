.setcpu "65C02"
.macpack longbranch
.segment "CODE"
; Bank 2 ABI: fixed sector buffer $bD00-$bEFF, LBA little endian $bCF0.
; Reserve $bC00-$bEFF before calling from BASIC.
LBA=$bcf0
ARG=$bcf4
CRC=$bcf8
CMD=$bcf9
BUF=$bd00
SPI=$bffb
CTL=$bffc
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

; Demo-only tests. Backup sector in $b800-$b9ff, no BASIC caller.
; Save cluster and original FAT value; verify each FAT independently.
TESTCL=$bc60
TESTERR=$bc62
TESTLBA=$bc64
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
 sta $b800,x
 eor #$ff
 sta BUF,x
 lda BUF+256,x
 sta $b900,x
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
 lda $b800,x
 eor #$ff
 cmp BUF,x
 bne @mismatch
 lda $b900,x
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
 lda $b800,x
 sta BUF,x
 lda $b900,x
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
 cmp $b800,x
 bne @restore_error
 lda BUF+256,x
 cmp $b900,x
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
 lda $bc50
 sta $bc66
 lda $bc51
 sta $bc67
 lda $bc52
 sta $bc68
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
 lda $bc50
 cmp $bc66
 bne @bad
 lda $bc51
 cmp $bc67
 bne @bad
 lda $bc52
 cmp $bc68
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

; File ABI: NAME83, $bc80 pointer, $bc82 byte count/capacity.
; $bc84 first cluster, $bc86 previous, $bc88 original length.
; Zero page $06/07 saved by fixed ROM wrapper.
file_save:
 stz $bca1
 lda $bca0
 stz $bca0
 cmp #$a2
 bne :+
 inc $bca1
 jsr bin_validate
 jcs fat_return
:
 jsr fat_mount
 jcs fat_return
 jsr fat_find
 jcc fat_invalid
 cmp #$e2
 jne fat_return
 jsr fat_free_slot
 jcs fat_return
 stz $bc84
 stz $bc85
 stz $bc86
 stz $bc87
 lda $bc82
 sta $bc88
 lda $bc83
 sta $bc89
 lda $bca1
 beq @sector
 clc
 lda $bc88
 adc #12
 sta $bc88
 bcc @sector
 inc $bc89
@sector:
 jsr fat_alloc
 jcs fat_return
 lda CLUSTER
 sta $bc8a
 lda CLUSTER+1
 sta $bc8b
 lda $bc84
 ora $bc85
 bne @link
 lda CLUSTER
 sta $bc84
 lda CLUSTER+1
 sta $bc85
 bra @data
@link:
 lda CLUSTER
 sta FATVAL
 lda CLUSTER+1
 sta FATVAL+1
 lda $bc86
 sta CLUSTER
 lda $bc87
 sta CLUSTER+1
 jsr fat_set
 jcs fat_return
@data:
 lda $bc8a
 sta CLUSTER
 sta $bc86
 lda $bc8b
 sta CLUSTER+1
 sta $bc87
 jsr fat_data_lba
 jcs fat_return
 jsr file_pointer
 ldx #0
 ldy #0
 lda $bca1
 beq @lo
 ldx #0
@header:
 lda bin_magic,x
 cpx #4
 bcc :+
 lda $bc9e,x
:
 sta BUF,x
 inx
 cpx #12
 bne @header
 stz $bca1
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
 lda $bc82
 ora $bc83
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
 lda $bc84
 sta DIRENT+26
 lda $bc85
 sta DIRENT+27
 lda $bc88
 sta DIRENT+28
 lda $bc89
 sta DIRENT+29
 jmp fat_entry_write
file_pointer:
 lda $bc80
 sta $06
 lda $bc81
 sta $07
 rts
file_store_pointer:
 lda $06
 sta $bc80
 lda $07
 sta $bc81
 rts
file_take:
 lda $bc82
 ora $bc83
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
 lda $bc82
 bne :+
 dec $bc83
:
 dec $bc82
 rts
file_load:
 stz $bca1
 lda $bca0
 stz $bca0
 cmp #$a1
 bne :+
 inc $bca1
:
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
 lda $bca1
 bne @size
 lda DIRENT+29
 cmp $bc83
 bcc @size
 jne fat_invalid
 lda DIRENT+28
 cmp $bc82
 bcc @size
 jne fat_invalid
@size:
 lda DIRENT+28
 sta $bc82
 lda DIRENT+29
 sta $bc83
 lda $bc82
 ora $bc83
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
 ldx #0
 lda $bca1
 beq @payload
 stz $bca1
@magic:
 lda BUF,x
 cmp bin_magic,x
 jne fat_invalid
 inx
 cpx #4
 bne @magic
@fields:
 lda BUF,x
 sta $bc9e,x
 inx
 cpx #12
 bne @fields
 lda $bca8
 ora $bca9
 jne fat_invalid
 sec
 lda $bc82
 sbc #12
 sta $bc82
 lda $bc83
 sbc #0
 sta $bc83
 jcc fat_invalid
 lda $bc82
 cmp $bca6
 jne fat_invalid
 lda $bc83
 cmp $bca7
 jne fat_invalid
 jsr bin_validate
 jcs fat_return
 lda $bca2
 sta $bc80
 lda $bca3
 sta $bc81
 ldx #12
@payload:
 jsr file_pointer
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
 lda $bc82
 ora $bc83
 beq @done
 jsr fat_get
 jcs fat_return
 lda FATVAL
 sta CLUSTER
 lda FATVAL+1
 sta CLUSTER+1
 jmp @sector
@done:
 lda #0
 clc
 rts
file_put:
 pha
 lda $bc82
 ora $bc83
 beq @skip
 pla
 sta ($06)
 jmp file_advance
@skip:
 pla
 rts

; Header fields $bca2 load, $bca4 entry, $bca6 length, $bca8 flags.
; Bounds supplied by BASIC: $bcac lower inclusive, $bcae upper exclusive.
bin_magic: .byte "MGK1"
bin_validate:
 stz $bca8
 stz $bca9
 lda $bca6
 ora $bca7
 jeq fat_invalid
 lda $bca3
 cmp $bcad
 jcc fat_invalid
 bne :+
 lda $bca2
 cmp $bcac
 jcc fat_invalid
:
 clc
 lda $bca2
 adc $bca6
 sta $bcaa
 lda $bca3
 adc $bca7
 sta $bcab
 jcs fat_invalid
 cmp $bcaf
 bcc :+
 jne fat_invalid
 lda $bcaa
 cmp $bcae
 bcc :+
 jne fat_invalid
:
 lda $bca5
 cmp $bca3
 jcc fat_invalid
 bne :+
 lda $bca4
 cmp $bca2
 jcc fat_invalid
:
 lda $bca5
 cmp $bcab
 bcc @ok
 jne fat_invalid
 lda $bca4
 cmp $bcaa
 jcs fat_invalid
@ok:
 clc
 rts
