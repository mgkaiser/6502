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
 stz DIRINDEX
 lda CWD
 ora CWD+1
 beq @root
 lda CWD
 sta CLUSTER
 sta DCUR
 lda CWD+1
 sta CLUSTER+1
 sta DCUR+1
 lda TOTAL
 sta DCOUNT
 lda TOTAL+1
 sta DCOUNT+1
 jmp dir_cluster
@root:
 stz DCUR
 stz DCUR+1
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
 bne @read
 jsr dir_follow
 jcs fat_return
@read:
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
 stz DCUR
 stz DCUR+1
 stz DIRLEFT
 stz DIRLEFT+1
 lda #$e2
 sec
 rts
; Find exact uppercase, space-padded 11-byte NAME83 in root.
fat_find:
 jsr fat_dir_open
 jcs fat_return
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
 jcs fat_return
@sector:
 lda DIRLEFT
 ora DIRLEFT+1
 bne @read
 jsr dir_follow
 bcc @read
 cmp #$e2
 jne fat_error
 lda DCUR
 ora DCUR+1
 jeq fat_invalid
 jsr dir_extend
 jcs fat_return
@read:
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

; Directory state, separate from entry and file workspace.
CWD=$7c90
DCUR=$7c92
DCOUNT=$7c94
DNEW=$7c96
DOLD=$7c98
DSAVE=$7c9a
DNEXT=$7c9c
DOP=$7c9e
dir_cluster:
 jsr fat_data_lba
 jcs fat_return
 lda LBA
 sta DIRLBA
 lda LBA+1
 sta DIRLBA+1
 lda #1
 sta DIRLEFT
 stz DIRLEFT+1
 stz DIRINDEX
 clc
 rts
dir_follow:
 lda DCUR
 ora DCUR+1
 beq dir_end
 lda DCOUNT
 ora DCOUNT+1
 jeq fat_invalid
 lda DCOUNT
 bne :+
 dec DCOUNT+1
:
 dec DCOUNT
 lda DCUR
 sta CLUSTER
 lda DCUR+1
 sta CLUSTER+1
 jsr fat_get
 jcs fat_return
 lda FATVAL+1
 cmp #$ff
 bne @next
 lda FATVAL
 cmp #$f8
 bcs dir_end
@next:
 lda FATVAL
 sta DCUR
 sta CLUSTER
 lda FATVAL+1
 sta DCUR+1
 sta CLUSTER+1
 jmp dir_cluster
dir_end:
 lda #$e2
 sec
 rts
dir_zero:
 ldx #0
 lda #0
@loop:
 sta BUF,x
 sta BUF+256,x
 inx
 bne @loop
 rts
dir_extend:
 jsr fat_alloc
 jcs fat_return
 lda CLUSTER
 sta DNEW
 lda CLUSTER+1
 sta DNEW+1
 jsr fat_data_lba
 jcs fat_return
 jsr dir_zero
 jsr write_sector
 jcs fat_return
 lda DCUR
 sta CLUSTER
 lda DCUR+1
 sta CLUSTER+1
 lda DNEW
 sta FATVAL
 lda DNEW+1
 sta FATVAL+1
 jsr fat_set
 jcs fat_return
 lda DNEW
 sta DCUR
 sta CLUSTER
 lda DNEW+1
 sta DCUR+1
 sta CLUSTER+1
 jmp dir_cluster
; A=0 DELETE,1 MKDIR,2 CHDIR,3 RMDIR.
disk_command:
 sta DOP
 jsr fat_mount
 jcs fat_return
 lda DOP
 cmp #1
 jeq disk_mkdir
 cmp #2
 jeq disk_chdir
 lda NAME83
 cmp #'.'
 jeq fat_invalid
 jsr fat_find
 jcs fat_return
 lda DIRENT+11
 and #$10
 ldx DOP
 cpx #3
 beq @directory
 cmp #0
 jne fat_invalid
 jmp @remove
@directory:
 cmp #$10
 jne fat_invalid
 ; Save parent entry location and target cluster across emptiness scan.
 lda $7c50
 sta DSAVE
 lda $7c51
 sta DSAVE+1
 lda $7c52
 sta DSAVE+2
 lda CWD
 sta DOLD
 lda CWD+1
 sta DOLD+1
 lda DIRENT+26
 sta CWD
 sta DNEXT
 lda DIRENT+27
 sta CWD+1
 sta DNEXT+1
 ora CWD
 beq @restore_bad
 jsr fat_dir_open
 bcs @restore
@scan:
 jsr fat_dir_next
 bcs @restore
 lda DIRENT
 cmp #'.'
 bne @restore_bad
 lda DIRENT+1
 cmp #' '
 beq @scan
 cmp #'.'
 bne @restore_bad
 lda DIRENT+2
 cmp #' '
 beq @scan
@restore_bad:
 lda #$e1
 sec
@restore:
 php
 pha
 lda DOLD
 sta CWD
 lda DOLD+1
 sta CWD+1
 pla
 plp
 jcc fat_invalid
 cmp #$e2
 jne fat_error
 lda DSAVE
 sta $7c50
 lda DSAVE+1
 sta $7c51
 lda DSAVE+2
 sta $7c52
 ; Re-read actual parent entry before marking deleted.
 jsr fat_find
 jcs fat_return
@remove:
 lda DIRENT+26
 sta DNEXT
 lda DIRENT+27
 sta DNEXT+1
 lda #$e5
 sta DIRENT
 jsr fat_entry_write
 jcs fat_return
 ; Release chain after unlinking entry.
@release:
 lda DNEXT
 ora DNEXT+1
 beq @ok
 lda DNEXT
 sta CLUSTER
 lda DNEXT+1
 sta CLUSTER+1
 jsr fat_get
 jcs fat_return
 lda FATVAL
 sta DNEXT
 lda FATVAL+1
 sta DNEXT+1
 stz FATVAL
 stz FATVAL+1
 jsr fat_set
 jcs fat_return
 lda DNEXT+1
 cmp #$ff
 bne @release
 lda DNEXT
 cmp #$f8
 bcc @release
@ok:
 lda #0
 clc
 rts
disk_chdir:
 lda NAME83
 cmp #'.'
 bne @find
 lda NAME83+1
 cmp #' '
 beq @ok
 lda CWD
 ora CWD+1
 beq @ok
@find:
 jsr fat_find
 jcs fat_return
 lda DIRENT+11
 and #$10
 jeq fat_invalid
 lda DIRENT+26
 sta CWD
 lda DIRENT+27
 sta CWD+1
@ok:
 lda #0
 clc
 rts
disk_mkdir:
 lda NAME83
 cmp #'.'
 jeq fat_invalid
 jsr fat_find
 jcc fat_invalid
 cmp #$e2
 jne fat_error
 jsr fat_free_slot
 jcs fat_return
 jsr fat_alloc
 jcs fat_return
 lda CLUSTER
 sta DNEW
 lda CLUSTER+1
 sta DNEW+1
 jsr fat_data_lba
 jcs fat_return
 jsr dir_zero
 ldx #10
 lda #' '
@pad:
 sta BUF,x
 sta BUF+32,x
 dex
 bpl @pad
 lda #'.'
 sta BUF
 sta BUF+32
 sta BUF+33
 lda #$10
 sta BUF+11
 sta BUF+43
 lda DNEW
 sta BUF+26
 lda DNEW+1
 sta BUF+27
 lda CWD
 sta BUF+58
 lda CWD+1
 sta BUF+59
 jsr write_sector
 jcs fat_return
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
 lda #$10
 sta DIRENT+11
 lda DNEW
 sta DIRENT+26
 lda DNEW+1
 sta DIRENT+27
 jmp fat_entry_write

fat_error:
 sec
 rts
