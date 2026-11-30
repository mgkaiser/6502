; 2bpp tile demo: four independent color maps and double-width pixels.
.org $8000
start:
        lda #$00
        sta $7FF5
        sta $7FF2
        sta $7FF0
        lda #$01
        sta $7FF4
        lda #$FD
        sta $7FF1
        ldx #$00
palette_loop:
        lda red_table,x
        sta $7FF3
        lda green_table,x
        sta $7FF3
        lda blue_table,x
        sta $7FF3
        inx
        bne palette_loop

        ; Upload 256 bytes defining 32 custom glyphs.
        lda #$00
        sta $7FF2
        sta $7FF0
        lda #$10
        sta $7FF1
        ldx #$00
glyph_loop:
        lda glyph_table,x
        sta $7FF3
        inx
        bne glyph_loop

        ; Fill five maps, 30 rows of 32 cells each.
        lda #$00
        sta $7FF0
        sta $7FF1
        sta $00
        lda #$1E
        sta $02
char_row:
        ldx #$00
char_cell:
        lda $00
        sta $7FF3
        inc $00
        lda $00
        cmp #$20
        bne char_next
        lda #$00
        sta $00
char_next:
        inx
        cpx #$20
        bne char_cell
        inc $00
        lda $00
        cmp #$20
        bne char_row_end
        lda #$00
        sta $00
char_row_end:
        dec $02
        bne char_row

        lda #$00
        sta $7FF0
        sta $00
        lda #$04
        sta $7FF1
        lda #$1E
        sta $02
fg_row:
        ldx #$00
fg_cell:
        lda $00
        sta $7FF3
        clc
        adc #$08
        sta $00
        inx
        cpx #$20
        bne fg_cell
        inc $00
        dec $02
        bne fg_row

        lda #$00
        sta $7FF0
        lda #$08
        sta $7FF1
        lda #$1E
        sta $02
        lda #$80
        sta $00
bg_row:
        ldx #$00
bg_cell:
        lda $00
        sta $7FF3
        clc
        adc #$08
        sta $00
        inx
        cpx #$20
        bne bg_cell
        inc $00
        dec $02
        bne bg_row
        lda #$00
        sta $7FF0
        lda #$0C
        sta $7FF1
        lda #$1E
        sta $02
        lda #$40
        sta $00
color2_row:
        ldx #$00
color2_cell:
        lda $00
        sta $7FF3
        clc
        adc #$08
        sta $00
        inx
        cpx #$20
        bne color2_cell
        inc $00
        dec $02
        bne color2_row
        lda #$00
        sta $7FF0
        lda #$18
        sta $7FF1
        lda #$1E
        sta $02
        lda #$C0
        sta $00
color3_row:
        ldx #$00
color3_cell:
        lda $00
        sta $7FF3
        clc
        adc #$08
        sta $00
        inx
        cpx #$20
        bne color3_cell
        inc $00
        dec $02
        bne color3_row
        lda #$02
        sta $7FF5
idle:
        jmp idle

.org $8200
red_table:
        .byte $FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF
        .byte $FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF
        .byte $FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FD,$F7,$F1,$EB,$E5
        .byte $DF,$D9,$D3,$CD,$C7,$C1,$BB,$B5,$AF,$A9,$A3,$9D,$97,$91,$8B,$85
        .byte $80,$7A,$74,$6E,$68,$62,$5C,$56,$50,$4A,$44,$3E,$38,$32,$2C,$26
        .byte $20,$1A,$14,$0E,$08,$02,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        .byte $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        .byte $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        .byte $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        .byte $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        .byte $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$02,$08,$0E,$14,$1A
        .byte $20,$26,$2C,$32,$38,$3E,$44,$4A,$50,$56,$5C,$62,$68,$6E,$74,$7A
        .byte $80,$85,$8B,$91,$97,$9D,$A3,$A9,$AF,$B5,$BB,$C1,$C7,$CD,$D3,$D9
        .byte $DF,$E5,$EB,$F1,$F7,$FD,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF
        .byte $FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF
        .byte $FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF

.org $8300
green_table:
        .byte $00,$06,$0C,$12,$18,$1E,$24,$2A,$30,$36,$3C,$42,$48,$4E,$54,$5A
        .byte $60,$66,$6C,$72,$78,$7E,$83,$89,$8F,$95,$9B,$A1,$A7,$AD,$B3,$B9
        .byte $BF,$C5,$CB,$D1,$D7,$DD,$E3,$E9,$EF,$F5,$FB,$FF,$FF,$FF,$FF,$FF
        .byte $FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF
        .byte $FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF
        .byte $FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF
        .byte $FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF
        .byte $FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF
        .byte $FF,$F9,$F3,$ED,$E7,$E1,$DB,$D5,$CF,$C9,$C3,$BD,$B7,$B1,$AB,$A5
        .byte $9F,$99,$93,$8D,$87,$81,$7C,$76,$70,$6A,$64,$5E,$58,$52,$4C,$46
        .byte $40,$3A,$34,$2E,$28,$22,$1C,$16,$10,$0A,$04,$00,$00,$00,$00,$00
        .byte $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        .byte $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        .byte $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        .byte $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        .byte $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00

.org $8400
blue_table:
        .byte $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        .byte $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        .byte $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        .byte $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        .byte $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        .byte $00,$00,$00,$00,$00,$00,$04,$0A,$10,$16,$1C,$22,$28,$2E,$34,$3A
        .byte $40,$46,$4C,$52,$58,$5E,$64,$6A,$70,$76,$7C,$81,$87,$8D,$93,$99
        .byte $9F,$A5,$AB,$B1,$B7,$BD,$C3,$C9,$CF,$D5,$DB,$E1,$E7,$ED,$F3,$F9
        .byte $FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF
        .byte $FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF
        .byte $FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF
        .byte $FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF
        .byte $FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF
        .byte $FF,$FF,$FF,$FF,$FF,$FF,$FB,$F5,$EF,$E9,$E3,$DD,$D7,$D1,$CB,$C5
        .byte $BF,$B9,$B3,$AD,$A7,$A1,$9B,$95,$8F,$89,$83,$7E,$78,$72,$6C,$66
        .byte $60,$5A,$54,$4E,$48,$42,$3C,$36,$30,$2A,$24,$1E,$18,$12,$0C,$06

.org $8500
glyph_table:
        .byte $1b,$1b,$1b,$1b,$1b,$1b,$1b,$1b
        .byte $00,$55,$aa,$ff,$ff,$aa,$55,$00
        .byte $1b,$6c,$b1,$c6,$1b,$6c,$b1,$c6
        .byte $00,$14,$69,$6d,$6d,$69,$14,$00
        .byte $ff,$c3,$db,$e7,$e7,$db,$c3,$ff
        .byte $03,$0e,$39,$e4,$93,$4e,$39,$e4
        .byte $11,$44,$bb,$ee,$11,$44,$bb,$ee
        .byte $1b,$e4,$1b,$e4,$1b,$e4,$1b,$e4
        .byte $1b,$1b,$1b,$1b,$1b,$1b,$1b,$1b
        .byte $00,$55,$aa,$ff,$ff,$aa,$55,$00
        .byte $1b,$6c,$b1,$c6,$1b,$6c,$b1,$c6
        .byte $00,$14,$69,$6d,$6d,$69,$14,$00
        .byte $ff,$c3,$db,$e7,$e7,$db,$c3,$ff
        .byte $03,$0e,$39,$e4,$93,$4e,$39,$e4
        .byte $11,$44,$bb,$ee,$11,$44,$bb,$ee
        .byte $1b,$e4,$1b,$e4,$1b,$e4,$1b,$e4
        .byte $1b,$1b,$1b,$1b,$1b,$1b,$1b,$1b
        .byte $00,$55,$aa,$ff,$ff,$aa,$55,$00
        .byte $1b,$6c,$b1,$c6,$1b,$6c,$b1,$c6
        .byte $00,$14,$69,$6d,$6d,$69,$14,$00
        .byte $ff,$c3,$db,$e7,$e7,$db,$c3,$ff
        .byte $03,$0e,$39,$e4,$93,$4e,$39,$e4
        .byte $11,$44,$bb,$ee,$11,$44,$bb,$ee
        .byte $1b,$e4,$1b,$e4,$1b,$e4,$1b,$e4
        .byte $1b,$1b,$1b,$1b,$1b,$1b,$1b,$1b
        .byte $00,$55,$aa,$ff,$ff,$aa,$55,$00
        .byte $1b,$6c,$b1,$c6,$1b,$6c,$b1,$c6
        .byte $00,$14,$69,$6d,$6d,$69,$14,$00
        .byte $ff,$c3,$db,$e7,$e7,$db,$c3,$ff
        .byte $03,$0e,$39,$e4,$93,$4e,$39,$e4
        .byte $11,$44,$bb,$ee,$11,$44,$bb,$ee
        .byte $1b,$e4,$1b,$e4,$1b,$e4,$1b,$e4

.org $FFF8
nmi_handler:
    rti
irq_handler:
    rti
.word nmi_handler, start, irq_handler
