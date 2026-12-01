; FAT16 superfloppy mount, 512-byte sectors, one sector per cluster.
; Layout outputs are 16-bit sector numbers; volumes <=65535 sectors.
FATSTART=$7c00
ROOTSTART=$7c02
DATASTART=$7c04
ROOTSECT=$7c06
TOTAL=$7c08
FATSIZE=$7c0a
FATCOUNT=$7c0c
MOUNTED=$7c0d
fat_mount:
 stz MOUNTED
 jsr init
 jcs fat_return
 stz LBA
 stz LBA+1
 stz LBA+2
 stz LBA+3
 jsr read_sector
 jcs fat_return
 lda BUF+510
 cmp #$55
 jne fat_invalid
 lda BUF+511
 cmp #$aa
 jne fat_invalid
 lda BUF+11
 jne fat_invalid
 lda BUF+12
 cmp #2
 jne fat_invalid
 lda BUF+13
 cmp #1
 jne fat_invalid
 lda BUF+14
 sta FATSTART
 lda BUF+15
 sta FATSTART+1
 ora FATSTART
 jeq fat_invalid
 lda BUF+16
 cmp #1
 beq @count
 cmp #2
 jne fat_invalid
@count:
 sta FATCOUNT
 lda BUF+22
 sta FATSIZE
 lda BUF+23
 sta FATSIZE+1
 ora FATSIZE
 jeq fat_invalid
 lda BUF+19
 sta TOTAL
 lda BUF+20
 sta TOTAL+1
 ora TOTAL
 jeq fat_invalid
 ; root entries must be nonzero and a multiple of 16.
 lda BUF+17
 and #15
 jne fat_invalid
 lda BUF+17
 sta ROOTSECT
 lda BUF+18
 sta ROOTSECT+1
 ldx #4
@shift:
 lsr ROOTSECT+1
 ror ROOTSECT
 dex
 bne @shift
 lda ROOTSECT
 ora ROOTSECT+1
 jeq fat_invalid
 lda FATSTART
 sta ROOTSTART
 lda FATSTART+1
 sta ROOTSTART+1
 ldx FATCOUNT
@fat:
 clc
 lda ROOTSTART
 adc FATSIZE
 sta ROOTSTART
 lda ROOTSTART+1
 adc FATSIZE+1
 sta ROOTSTART+1
 jcs fat_invalid
 dex
 bne @fat
 clc
 lda ROOTSTART
 adc ROOTSECT
 sta DATASTART
 lda ROOTSTART+1
 adc ROOTSECT+1
 sta DATASTART+1
 jcs fat_invalid
 ; FAT16 requires at least 4085 data clusters.
 sec
 lda TOTAL
 sbc DATASTART
 tax
 lda TOTAL+1
 sbc DATASTART+1
 jcc fat_invalid
 cmp #$0f
 jcc fat_invalid
 bne @valid
 cpx #$f5
 jcc fat_invalid
@valid:
 lda #1
 sta MOUNTED
 lda #0
 clc
fat_return:
 rts
fat_invalid:
 lda #$e1
 sec
 rts
; Read first root directory sector into the shared buffer.
fat_root:
 lda MOUNTED
 beq fat_invalid
 lda ROOTSTART
 sta LBA
 lda ROOTSTART+1
 sta LBA+1
 stz LBA+2
 stz LBA+3
 jmp read_sector

; Cluster input, FAT value input/output, directory cursor and 8.3 key.
CLUSTER=$7c10
FATVAL=$7c12
DIRLBA=$7c14
DIRLEFT=$7c16
DIRINDEX=$7c18
NAME83=$7c20
DIRENT=$7c30
; Validate cluster and calculate its FAT sector and byte offset.
fat_address:
 lda MOUNTED
 jeq fat_invalid
 lda CLUSTER+1
 bne @range
 lda CLUSTER
 cmp #2
 jcc fat_invalid
@range:
 sec
 lda CLUSTER
 sbc #2
 tax
 lda CLUSTER+1
 sbc #0
 tay
 txa
 clc
 adc DATASTART
 tya
 adc DATASTART+1
 jcs fat_invalid
 cmp TOTAL+1
 bcc @ok
 jne fat_invalid
 txa
 clc
 adc DATASTART
 cmp TOTAL
 jcs fat_invalid
@ok:
 clc
 lda FATSTART
 adc CLUSTER+1
 sta LBA
 lda FATSTART+1
 adc #0
 sta LBA+1
 stz LBA+2
 stz LBA+3
 clc
 rts
fat_get:
 jsr fat_address
 jcs fat_return
 jsr read_sector
 jcs fat_return
 lda CLUSTER
 asl
 tax
 bcs @upper
 lda BUF,x
 sta FATVAL
 lda BUF+1,x
 bra @done
@upper:
 lda BUF+256,x
 sta FATVAL
 lda BUF+257,x
@done:
 sta FATVAL+1
 lda #0
 clc
 rts
fat_set:
 jsr fat_address
 jcs fat_return
 jsr read_sector
 jcs fat_return
 lda CLUSTER
 asl
 tax
 bcs @upper
 lda FATVAL
 sta BUF,x
 lda FATVAL+1
 sta BUF+1,x
 bra @write
@upper:
 lda FATVAL
 sta BUF+256,x
 lda FATVAL+1
 sta BUF+257,x
@write:
 jsr write_sector
 jcs fat_return
 lda FATCOUNT
 cmp #2
 bne @done
 clc
 lda LBA
 adc FATSIZE
 sta LBA
 lda LBA+1
 adc FATSIZE+1
 sta LBA+1
 jmp write_sector
@done:
 lda #0
 clc
 rts
; Allocate one free cluster, mark EOC in both FATs.
; Does not clear data or link to another cluster.
fat_alloc:
 lda #2
 sta CLUSTER
 stz CLUSTER+1
@scan:
 jsr fat_get
 bcs @error
 lda FATVAL
 ora FATVAL+1
 beq @found
 inc CLUSTER
 bne @scan
 inc CLUSTER+1
 bne @scan
@error:
 rts
@found:
 lda #$ff
 sta FATVAL
 sta FATVAL+1
 jmp fat_set
; Root iterator: return next live short entry in DIRENT.
; A=$e2, carry set at end. Skips deleted, LFN and volume labels.
fat_dir_open:
 lda ROOTSTART
 sta DIRLBA
 lda ROOTSTART+1
 sta DIRLBA+1
 lda ROOTSECT
 sta DIRLEFT
 lda ROOTSECT+1
 sta DIRLEFT+1
 stz DIRINDEX
 lda #0
 clc
 rts
fat_dir_next:
 lda DIRLEFT
 ora DIRLEFT+1
 jeq @end
 lda DIRLBA
 sta LBA
 lda DIRLBA+1
 sta LBA+1
 stz LBA+2
 stz LBA+3
 jsr read_sector
 jcs fat_return
 lda DIRINDEX
 and #7
 asl
 asl
 asl
 asl
 asl
 tax
 lda DIRINDEX
 and #8
 bne @upper
 ldy #0
@lowercopy:
 lda BUF,x
 sta DIRENT,y
 inx
 iny
 cpy #32
 bne @lowercopy
 bra @advance
@upper:
 ldy #0
@uppercopy:
 lda BUF+256,x
 sta DIRENT,y
 inx
 iny
 cpy #32
 bne @uppercopy
@advance:
 lda DIRLBA
 sta $7c50
 lda DIRLBA+1
 sta $7c51
 lda DIRINDEX
 sta $7c52
 inc DIRINDEX
 lda DIRINDEX
 cmp #16
 bne @filter
 stz DIRINDEX
 inc DIRLBA
 bne @dec
 inc DIRLBA+1
@dec:
 lda DIRLEFT
 bne @low
 dec DIRLEFT+1
@low:
 dec DIRLEFT
@filter:
 lda DIRENT
 beq @end
 cmp #$e5
 jeq fat_dir_next
 lda DIRENT+11
 and #8
 jne fat_dir_next
 lda #0
 clc
 rts
@end:
 stz DIRLEFT
 stz DIRLEFT+1
 lda #$e2
 sec
 rts
; Find exact uppercase, space-padded 11-byte NAME83 in root.
fat_find:
 jsr fat_dir_open
@next:
 jsr fat_dir_next
 jcs fat_return
 ldx #0
@compare:
 lda DIRENT,x
 cmp NAME83,x
 bne @next
 inx
 cpx #11
 bne @compare
 lda #0
 clc
 rts

; Directory entry writeback: $7c50/41 sector, $7c52 slot.
; DIRENT contains the replacement entry.
fat_entry_write:
 lda $7c50
 sta LBA
 lda $7c51
 sta LBA+1
 stz LBA+2
 stz LBA+3
 jsr read_sector
 jcs fat_return
 lda $7c52
 and #7
 asl
 asl
 asl
 asl
 asl
 tax
 lda $7c52
 and #8
 bne @upper
 ldy #0
@lower:
 lda DIRENT,y
 sta BUF,x
 inx
 iny
 cpy #32
 bne @lower
 jmp write_sector
@upper:
 ldy #0
@copy:
 lda DIRENT,y
 sta BUF+256,x
 inx
 iny
 cpy #32
 bne @copy
 jmp write_sector

; Convert validated cluster to data-sector LBA.
fat_data_lba:
 jsr fat_address
 jcs fat_return
 sec
 lda CLUSTER
 sbc #2
 tax
 lda CLUSTER+1
 sbc #0
 tay
 txa
 clc
 adc DATASTART
 sta LBA
 tya
 adc DATASTART+1
 sta LBA+1
 clc
 rts

; Find free root slot, including deleted entries.
fat_free_slot:
 jsr fat_dir_open
@sector:
 lda DIRLEFT
 ora DIRLEFT+1
 jeq fat_invalid
 lda DIRLBA
 sta LBA
 lda DIRLBA+1
 sta LBA+1
 stz LBA+2
 stz LBA+3
 jsr read_sector
 jcs fat_return
 ldx #0
 ldy #0
@scan:
 lda BUF,x
 beq @found
 cmp #$e5
 beq @found
 iny
 txa
 clc
 adc #32
 tax
 bne @scan
@scan2:
 lda BUF+256,x
 beq @found
 cmp #$e5
 beq @found
 iny
 txa
 clc
 adc #32
 tax
 bne @scan2
 inc DIRLBA
 bne :+
 inc DIRLBA+1
:
 lda DIRLEFT
 bne :+
 dec DIRLEFT+1
:
 dec DIRLEFT
 bra @sector
@found:
 sty $7c52
 lda DIRLBA
 sta $7c50
 lda DIRLBA+1
 sta $7c51
 clc
 rts
