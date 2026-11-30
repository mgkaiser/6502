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
