; 2bpp tile demo: four independent color maps and double-width pixels.
.org $8000
start:
        lda #$02
        sta $7FF5
        lda #$00
        sta $7FF2
        sta $7FF0
        lda #$01
        sta $7FF4
        lda #$03
        sta $7FF2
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
        lda #$18
        sta $7FF1
        ldx #$00
glyph_loop:
        lda glyph_table,x
        sta $7FF3
        inx
        bne glyph_loop

        ; Initialize four pages of the char map (including padding).
        lda #$00
        sta $7FF2
        sta $7FF0
        lda #$00
        sta $7FF1
        lda #$04
        sta $02
char_page:
        ldx #$00
char_cell:
        lda char_table,x
        sta $7FF3
        inx
        bne char_cell
        dec $02
        bne char_page

        ; Initialize four pages of the fg map (including padding).
        lda #$00
        sta $7FF2
        sta $7FF0
        lda #$04
        sta $7FF1
        lda #$04
        sta $02
fg_page:
        ldx #$00
fg_cell:
        lda fg_table,x
        sta $7FF3
        inx
        bne fg_cell
        dec $02
        bne fg_page

        ; Initialize four pages of the bg map (including padding).
        lda #$00
        sta $7FF2
        sta $7FF0
        lda #$08
        sta $7FF1
        lda #$04
        sta $02
bg_page:
        ldx #$00
bg_cell:
        lda bg_table,x
        sta $7FF3
        inx
        bne bg_cell
        dec $02
        bne bg_page

        ; Initialize four pages of the color2 map (including padding).
        lda #$00
        sta $7FF2
        sta $7FF0
        lda #$0C
        sta $7FF1
        lda #$04
        sta $02
color2_page:
        ldx #$00
color2_cell:
        lda color2_table,x
        sta $7FF3
        inx
        bne color2_cell
        dec $02
        bne color2_page

        ; Initialize four pages of the color3 map (including padding).
        lda #$00
        sta $7FF2
        sta $7FF0
        lda #$10
        sta $7FF1
        lda #$04
        sta $02
color3_page:
        ldx #$00
color3_cell:
        lda color3_table,x
        sta $7FF3
        inx
        bne color3_cell
        dec $02
        bne color3_page

        lda #$00
        sta $7ff0
        lda #$00
        sta $7ff1
        lda #$01
        sta $7ff2
        lda #$f0
        sta $2
bitmap_a_row:
        ldx #$00
bitmap_a_pixel:
        lda $02
        sta $7ff3
        inx
        bne bitmap_a_pixel
        dec $02
        bne bitmap_a_row
        lda #$00
        sta $7ff0
        lda #$00
        sta $7ff1
        lda #$02
        sta $7ff2
        lda #$f0
        sta $2
bitmap_b_row:
        ldx #$00
bitmap_b_pixel:
        lda fg_table,x
        sta $7ff3
        inx
        bne bitmap_b_pixel
        dec $02
        bne bitmap_b_row
        lda #$00
        sta $7ff0
        lda #$00
        sta $7ff1
        lda #$03
        sta $7ff2
        lda #$80
        sta $7ff3
        lda #$c0
        sta $7ff3
        lda #$e0
        sta $7ff3
        lda #$f0
        sta $7ff3
        lda #$f8
        sta $7ff3
        lda #$fc
        sta $7ff3
        lda #$fe
        sta $7ff3
        lda #$ff
        sta $7ff3
        lda #$1b
        sta $7ff3
        lda #$6c
        sta $7ff3
        lda #$b1
        sta $7ff3
        lda #$c6
        sta $7ff3
        lda #$1b
        sta $7ff3
        lda #$6c
        sta $7ff3
        lda #$b1
        sta $7ff3
        lda #$c6
        sta $7ff3
showcase:
        lda #$02
        sta $7fff
        lda #$01
        sta $7ffe
        lda #$15
        sta $7fff
        lda #$00
        sta $7ffe
        lda #$17
        sta $7fff
        lda #$00
        sta $7ffe
        lda #$1c
        sta $7fff
        lda #$00
        sta $7ffe
        lda #$00
        sta $7ff5
        lda #$0a
        sta $20
bitmap_second:
        lda #$3c
        sta $21
bitmap_frame:
        lda #$01
        sta $7ff6
bitmap_wait:
        lda $7ff6
        bne bitmap_wait
        dec $21
        bne bitmap_frame
        dec $20
        bne bitmap_second
        lda #$01
        sta $7ff5
        lda #$0a
        sta $20
mono_second:
        lda #$3c
        sta $21
mono_frame:
        lda #$01
        sta $7ff6
mono_wait:
        lda $7ff6
        bne mono_wait
        dec $21
        bne mono_frame
        dec $20
        bne mono_second
        lda #$02
        sta $7ff5
        lda #$0a
        sta $20
multi_second:
        lda #$3c
        sta $21
multi_frame:
        lda #$01
        sta $7ff6
multi_wait:
        lda $7ff6
        bne multi_wait
        dec $21
        bne multi_frame
        dec $20
        bne multi_second
        lda #$15
        sta $7fff
        lda #$00
        sta $7ffe
        lda #$17
        sta $7fff
        lda #$00
        sta $7ffe
        lda #$00
        sta $22
        lda #$0a
        sta $20
scroll_second:
        lda #$3c
        sta $21
scroll_frame:
        lda #$01
        sta $7ff6
scroll_wait:
        lda $7ff6
        bne scroll_wait
        inc $22
        lda #$15
        sta $7fff
        lda $22
        sta $7ffe
        lda #$17
        sta $7fff
        lda $22
        sta $7ffe
        dec $21
        bne scroll_frame
        dec $20
        bne scroll_second
        lda #$15
        sta $7fff
        lda #$00
        sta $7ffe
        lda #$17
        sta $7fff
        lda #$00
        sta $7ffe
        lda #$00
        sta $7ff5
        lda #$01
        sta $22
        lda #$0a
        sta $20
flip_second:
        lda #$3c
        sta $21
flip_frame:
        lda #$01
        sta $7ff6
flip_wait:
        lda $7ff6
        bne flip_wait
        lda #$02
        sta $7fff
        lda $22
        sta $7ffe
        cmp #$01
        bne flip_to_one
        lda #$02
        jmp flip_save
flip_to_one:
        lda #$01
flip_save:
        sta $22
        dec $21
        bne flip_frame
        dec $20
        bne flip_second
        lda #$02
        sta $7fff
        lda #$01
        sta $7ffe
        lda #$02
        sta $7ff5
        lda #$1b
        sta $7fff
        lda #$78
        sta $7ffe
        lda #$1c
        sta $7fff
        lda #$80
        sta $7ffe
        lda #$0a
        sta $20
split_second:
        lda #$3c
        sta $21
split_frame:
        lda #$01
        sta $7ff6
split_wait:
        lda $7ff6
        bne split_wait
        dec $21
        bne split_frame
        dec $20
        bne split_second
        lda #$1c
        sta $7fff
        lda #$00
        sta $7ffe
        lda #$00
        sta $7ff0
        lda #$f9
        sta $7ff1
        lda #$03
        sta $7ff2
        lda #$28
        sta $7ff3
        lda #$64
        sta $7ff3
        lda #$00
        sta $7ff3
        lda #$00
        sta $7ff3
        lda #$03
        sta $7ff3
        lda #$07
        sta $7ff3
        lda #$14
        sta $7ff3
        lda #$64
        sta $7ff3
        lda #$b4
        sta $7ff3
        lda #$10
        sta $7ff0
        lda #$f9
        sta $7ff1
        lda #$03
        sta $7ff2
        lda #$58
        sta $7ff3
        lda #$64
        sta $7ff3
        lda #$08
        sta $7ff3
        lda #$00
        sta $7ff3
        lda #$03
        sta $7ff3
        lda #$17
        sta $7ff3
        lda #$46
        sta $7ff3
        lda #$64
        sta $7ff3
        lda #$b4
        sta $7ff3
        lda #$20
        sta $7ff0
        lda #$f9
        sta $7ff1
        lda #$03
        sta $7ff2
        lda #$88
        sta $7ff3
        lda #$64
        sta $7ff3
        lda #$00
        sta $7ff3
        lda #$00
        sta $7ff3
        lda #$03
        sta $7ff3
        lda #$27
        sta $7ff3
        lda #$78
        sta $7ff3
        lda #$64
        sta $7ff3
        lda #$b4
        sta $7ff3
        lda #$30
        sta $7ff0
        lda #$f9
        sta $7ff1
        lda #$03
        sta $7ff2
        lda #$b8
        sta $7ff3
        lda #$64
        sta $7ff3
        lda #$08
        sta $7ff3
        lda #$00
        sta $7ff3
        lda #$03
        sta $7ff3
        lda #$3f
        sta $7ff3
        lda #$aa
        sta $7ff3
        lda #$64
        sta $7ff3
        lda #$b4
        sta $7ff3
        lda #$0a
        sta $20
sprites_second:
        lda #$3c
        sta $21
sprites_frame:
        lda #$01
        sta $7ff6
sprites_wait:
        lda $7ff6
        bne sprites_wait
        dec $21
        bne sprites_frame
        dec $20
        bne sprites_second
        lda #$00
        sta $7ff0
        lda #$f9
        sta $7ff1
        lda #$03
        sta $7ff2
        lda #$64
        sta $7ff3
        lda #$64
        sta $7ff3
        lda #$10
        sta $7ff0
        lda #$f9
        sta $7ff1
        lda #$03
        sta $7ff2
        lda #$68
        sta $7ff3
        lda #$68
        sta $7ff3
        lda #$25
        sta $7fff
        lda #$01
        sta $7ffe
        lda #$0a
        sta $20
collision_second:
        lda #$3c
        sta $21
collision_frame:
        lda #$01
        sta $7ff6
collision_wait:
        lda $7ff6
        bne collision_wait
        lda #$1d
        sta $7fff
        lda $7ffe
        cmp #$03
        bne collision_bad
        lda #$55
        jmp collision_color
collision_bad:
        lda #$00
collision_color:
        sta $23
        lda #$06
        sta $7ff0
        lda #$f9
        sta $7ff1
        lda #$03
        sta $7ff2
        lda $23
        sta $7ff3
        dec $21
        bne collision_frame
        dec $20
        bne collision_second
        lda #$05
        sta $7ff0
        lda #$f9
        sta $7ff1
        lda #$03
        sta $7ff2
        lda #$47
        sta $7ff3
        lda #$0a
        sta $20
priority_second:
        lda #$3c
        sta $21
priority_frame:
        lda #$01
        sta $7ff6
priority_wait:
        lda $7ff6
        bne priority_wait
        dec $21
        bne priority_frame
        dec $20
        bne priority_second
        lda #$05
        sta $7ff0
        lda #$f9
        sta $7ff1
        lda #$03
        sta $7ff2
        lda #$00
        sta $7ff3
        lda #$15
        sta $7ff0
        lda #$f9
        sta $7ff1
        lda #$03
        sta $7ff2
        lda #$00
        sta $7ff3
        lda #$25
        sta $7ff0
        lda #$f9
        sta $7ff1
        lda #$03
        sta $7ff2
        lda #$00
        sta $7ff3
        lda #$35
        sta $7ff0
        lda #$f9
        sta $7ff1
        lda #$03
        sta $7ff2
        lda #$00
        sta $7ff3
        lda #$00
        sta $7ff5
        lda #$02
        sta $7fff
        lda #$01
        sta $7ffe
        lda #$27
        sta $7fff
        lda #$00
        sta $7ffe
        lda #$28
        sta $7fff
        lda #$00
        sta $7ffe
        lda #$29
        sta $7fff
        lda #$00
        sta $7ffe
        lda #$2a
        sta $7fff
        lda #$20
        sta $7ffe
        lda #$2b
        sta $7fff
        lda #$40
        sta $7ffe
        lda #$2c
        sta $7fff
        lda #$01
        sta $7ffe
        lda #$2d
        sta $7fff
        lda #$40
        sta $7ffe
        lda #$2e
        sta $7fff
        lda #$00
        sta $7ffe
        lda #$2f
        sta $7fff
        lda #$40
        sta $7ffe
        lda #$30
        sta $7fff
        lda #$00
        sta $7ffe
        lda #$31
        sta $7fff
        lda #$00
        sta $7ffe
        lda #$32
        sta $7fff
        lda #$01
        sta $7ffe
        lda #$33
        sta $7fff
        lda #$00
        sta $7ffe
        lda #$34
        sta $7fff
        lda #$01
        sta $7ffe
        lda #$35
        sta $7fff
        lda #$a0
        sta $7ffe
        lda #$26
        sta $7fff
        lda #$03
        sta $7ffe
fill_busy:
        lda $7ffe
        bne fill_busy
        lda #$0a
        sta $20
fill_second:
        lda #$3c
        sta $21
fill_frame:
        lda #$01
        sta $7ff6
fill_wait:
        lda $7ff6
        bne fill_wait
        dec $21
        bne fill_frame
        dec $20
        bne fill_second
        lda #$27
        sta $7fff
        lda #$20
        sta $7ffe
        lda #$28
        sta $7fff
        lda #$40
        sta $7ffe
        lda #$29
        sta $7fff
        lda #$01
        sta $7ffe
        lda #$2a
        sta $7fff
        lda #$a0
        sta $7ffe
        lda #$2b
        sta $7fff
        lda #$80
        sta $7ffe
        lda #$2c
        sta $7fff
        lda #$01
        sta $7ffe
        lda #$2d
        sta $7fff
        lda #$40
        sta $7ffe
        lda #$2e
        sta $7fff
        lda #$00
        sta $7ffe
        lda #$2f
        sta $7fff
        lda #$40
        sta $7ffe
        lda #$30
        sta $7fff
        lda #$00
        sta $7ffe
        lda #$31
        sta $7fff
        lda #$00
        sta $7ffe
        lda #$32
        sta $7fff
        lda #$01
        sta $7ffe
        lda #$33
        sta $7fff
        lda #$00
        sta $7ffe
        lda #$34
        sta $7fff
        lda #$01
        sta $7ffe
        lda #$35
        sta $7fff
        lda #$a0
        sta $7ffe
        lda #$26
        sta $7fff
        lda #$01
        sta $7ffe
copy_busy:
        lda $7ffe
        bne copy_busy
        lda #$0a
        sta $20
copy_second:
        lda #$3c
        sta $21
copy_frame:
        lda #$01
        sta $7ff6
copy_wait:
        lda $7ff6
        bne copy_wait
        dec $21
        bne copy_frame
        dec $20
        bne copy_second
        jmp showcase
.org $9000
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

.org $9100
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

.org $9200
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

.org $9300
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


.org $9400
char_table:
        .byte $00,$01,$02,$03,$04,$05,$06,$07,$08,$09,$0a,$0b,$0c,$0d,$0e,$0f
        .byte $10,$11,$12,$13,$14,$15,$16,$17,$18,$19,$1a,$1b,$1c,$1d,$1e,$1f
        .byte $01,$02,$03,$04,$05,$06,$07,$08,$09,$0a,$0b,$0c,$0d,$0e,$0f,$10
        .byte $11,$12,$13,$14,$15,$16,$17,$18,$19,$1a,$1b,$1c,$1d,$1e,$1f,$00
        .byte $02,$03,$04,$05,$06,$07,$08,$09,$0a,$0b,$0c,$0d,$0e,$0f,$10,$11
        .byte $12,$13,$14,$15,$16,$17,$18,$19,$1a,$1b,$1c,$1d,$1e,$1f,$00,$01
        .byte $03,$04,$05,$06,$07,$08,$09,$0a,$0b,$0c,$0d,$0e,$0f,$10,$11,$12
        .byte $13,$14,$15,$16,$17,$18,$19,$1a,$1b,$1c,$1d,$1e,$1f,$00,$01,$02
        .byte $04,$05,$06,$07,$08,$09,$0a,$0b,$0c,$0d,$0e,$0f,$10,$11,$12,$13
        .byte $14,$15,$16,$17,$18,$19,$1a,$1b,$1c,$1d,$1e,$1f,$00,$01,$02,$03
        .byte $05,$06,$07,$08,$09,$0a,$0b,$0c,$0d,$0e,$0f,$10,$11,$12,$13,$14
        .byte $15,$16,$17,$18,$19,$1a,$1b,$1c,$1d,$1e,$1f,$00,$01,$02,$03,$04
        .byte $06,$07,$08,$09,$0a,$0b,$0c,$0d,$0e,$0f,$10,$11,$12,$13,$14,$15
        .byte $16,$17,$18,$19,$1a,$1b,$1c,$1d,$1e,$1f,$00,$01,$02,$03,$04,$05
        .byte $07,$08,$09,$0a,$0b,$0c,$0d,$0e,$0f,$10,$11,$12,$13,$14,$15,$16
        .byte $17,$18,$19,$1a,$1b,$1c,$1d,$1e,$1f,$00,$01,$02,$03,$04,$05,$06

.org $9500
fg_table:
        .byte $00,$08,$10,$18,$20,$28,$30,$38,$40,$48,$50,$58,$60,$68,$70,$78
        .byte $80,$88,$90,$98,$a0,$a8,$b0,$b8,$c0,$c8,$d0,$d8,$e0,$e8,$f0,$f8
        .byte $05,$0d,$15,$1d,$25,$2d,$35,$3d,$45,$4d,$55,$5d,$65,$6d,$75,$7d
        .byte $85,$8d,$95,$9d,$a5,$ad,$b5,$bd,$c5,$cd,$d5,$dd,$e5,$ed,$f5,$fd
        .byte $0a,$12,$1a,$22,$2a,$32,$3a,$42,$4a,$52,$5a,$62,$6a,$72,$7a,$82
        .byte $8a,$92,$9a,$a2,$aa,$b2,$ba,$c2,$ca,$d2,$da,$e2,$ea,$f2,$fa,$02
        .byte $0f,$17,$1f,$27,$2f,$37,$3f,$47,$4f,$57,$5f,$67,$6f,$77,$7f,$87
        .byte $8f,$97,$9f,$a7,$af,$b7,$bf,$c7,$cf,$d7,$df,$e7,$ef,$f7,$ff,$07
        .byte $14,$1c,$24,$2c,$34,$3c,$44,$4c,$54,$5c,$64,$6c,$74,$7c,$84,$8c
        .byte $94,$9c,$a4,$ac,$b4,$bc,$c4,$cc,$d4,$dc,$e4,$ec,$f4,$fc,$04,$0c
        .byte $19,$21,$29,$31,$39,$41,$49,$51,$59,$61,$69,$71,$79,$81,$89,$91
        .byte $99,$a1,$a9,$b1,$b9,$c1,$c9,$d1,$d9,$e1,$e9,$f1,$f9,$01,$09,$11
        .byte $1e,$26,$2e,$36,$3e,$46,$4e,$56,$5e,$66,$6e,$76,$7e,$86,$8e,$96
        .byte $9e,$a6,$ae,$b6,$be,$c6,$ce,$d6,$de,$e6,$ee,$f6,$fe,$06,$0e,$16
        .byte $23,$2b,$33,$3b,$43,$4b,$53,$5b,$63,$6b,$73,$7b,$83,$8b,$93,$9b
        .byte $a3,$ab,$b3,$bb,$c3,$cb,$d3,$db,$e3,$eb,$f3,$fb,$03,$0b,$13,$1b

.org $9600
bg_table:
        .byte $80,$88,$90,$98,$a0,$a8,$b0,$b8,$c0,$c8,$d0,$d8,$e0,$e8,$f0,$f8
        .byte $00,$08,$10,$18,$20,$28,$30,$38,$40,$48,$50,$58,$60,$68,$70,$78
        .byte $85,$8d,$95,$9d,$a5,$ad,$b5,$bd,$c5,$cd,$d5,$dd,$e5,$ed,$f5,$fd
        .byte $05,$0d,$15,$1d,$25,$2d,$35,$3d,$45,$4d,$55,$5d,$65,$6d,$75,$7d
        .byte $8a,$92,$9a,$a2,$aa,$b2,$ba,$c2,$ca,$d2,$da,$e2,$ea,$f2,$fa,$02
        .byte $0a,$12,$1a,$22,$2a,$32,$3a,$42,$4a,$52,$5a,$62,$6a,$72,$7a,$82
        .byte $8f,$97,$9f,$a7,$af,$b7,$bf,$c7,$cf,$d7,$df,$e7,$ef,$f7,$ff,$07
        .byte $0f,$17,$1f,$27,$2f,$37,$3f,$47,$4f,$57,$5f,$67,$6f,$77,$7f,$87
        .byte $94,$9c,$a4,$ac,$b4,$bc,$c4,$cc,$d4,$dc,$e4,$ec,$f4,$fc,$04,$0c
        .byte $14,$1c,$24,$2c,$34,$3c,$44,$4c,$54,$5c,$64,$6c,$74,$7c,$84,$8c
        .byte $99,$a1,$a9,$b1,$b9,$c1,$c9,$d1,$d9,$e1,$e9,$f1,$f9,$01,$09,$11
        .byte $19,$21,$29,$31,$39,$41,$49,$51,$59,$61,$69,$71,$79,$81,$89,$91
        .byte $9e,$a6,$ae,$b6,$be,$c6,$ce,$d6,$de,$e6,$ee,$f6,$fe,$06,$0e,$16
        .byte $1e,$26,$2e,$36,$3e,$46,$4e,$56,$5e,$66,$6e,$76,$7e,$86,$8e,$96
        .byte $a3,$ab,$b3,$bb,$c3,$cb,$d3,$db,$e3,$eb,$f3,$fb,$03,$0b,$13,$1b
        .byte $23,$2b,$33,$3b,$43,$4b,$53,$5b,$63,$6b,$73,$7b,$83,$8b,$93,$9b

.org $9700
color2_table:
        .byte $40,$48,$50,$58,$60,$68,$70,$78,$80,$88,$90,$98,$a0,$a8,$b0,$b8
        .byte $c0,$c8,$d0,$d8,$e0,$e8,$f0,$f8,$00,$08,$10,$18,$20,$28,$30,$38
        .byte $45,$4d,$55,$5d,$65,$6d,$75,$7d,$85,$8d,$95,$9d,$a5,$ad,$b5,$bd
        .byte $c5,$cd,$d5,$dd,$e5,$ed,$f5,$fd,$05,$0d,$15,$1d,$25,$2d,$35,$3d
        .byte $4a,$52,$5a,$62,$6a,$72,$7a,$82,$8a,$92,$9a,$a2,$aa,$b2,$ba,$c2
        .byte $ca,$d2,$da,$e2,$ea,$f2,$fa,$02,$0a,$12,$1a,$22,$2a,$32,$3a,$42
        .byte $4f,$57,$5f,$67,$6f,$77,$7f,$87,$8f,$97,$9f,$a7,$af,$b7,$bf,$c7
        .byte $cf,$d7,$df,$e7,$ef,$f7,$ff,$07,$0f,$17,$1f,$27,$2f,$37,$3f,$47
        .byte $54,$5c,$64,$6c,$74,$7c,$84,$8c,$94,$9c,$a4,$ac,$b4,$bc,$c4,$cc
        .byte $d4,$dc,$e4,$ec,$f4,$fc,$04,$0c,$14,$1c,$24,$2c,$34,$3c,$44,$4c
        .byte $59,$61,$69,$71,$79,$81,$89,$91,$99,$a1,$a9,$b1,$b9,$c1,$c9,$d1
        .byte $d9,$e1,$e9,$f1,$f9,$01,$09,$11,$19,$21,$29,$31,$39,$41,$49,$51
        .byte $5e,$66,$6e,$76,$7e,$86,$8e,$96,$9e,$a6,$ae,$b6,$be,$c6,$ce,$d6
        .byte $de,$e6,$ee,$f6,$fe,$06,$0e,$16,$1e,$26,$2e,$36,$3e,$46,$4e,$56
        .byte $63,$6b,$73,$7b,$83,$8b,$93,$9b,$a3,$ab,$b3,$bb,$c3,$cb,$d3,$db
        .byte $e3,$eb,$f3,$fb,$03,$0b,$13,$1b,$23,$2b,$33,$3b,$43,$4b,$53,$5b

.org $9800
color3_table:
        .byte $c0,$c8,$d0,$d8,$e0,$e8,$f0,$f8,$00,$08,$10,$18,$20,$28,$30,$38
        .byte $40,$48,$50,$58,$60,$68,$70,$78,$80,$88,$90,$98,$a0,$a8,$b0,$b8
        .byte $c5,$cd,$d5,$dd,$e5,$ed,$f5,$fd,$05,$0d,$15,$1d,$25,$2d,$35,$3d
        .byte $45,$4d,$55,$5d,$65,$6d,$75,$7d,$85,$8d,$95,$9d,$a5,$ad,$b5,$bd
        .byte $ca,$d2,$da,$e2,$ea,$f2,$fa,$02,$0a,$12,$1a,$22,$2a,$32,$3a,$42
        .byte $4a,$52,$5a,$62,$6a,$72,$7a,$82,$8a,$92,$9a,$a2,$aa,$b2,$ba,$c2
        .byte $cf,$d7,$df,$e7,$ef,$f7,$ff,$07,$0f,$17,$1f,$27,$2f,$37,$3f,$47
        .byte $4f,$57,$5f,$67,$6f,$77,$7f,$87,$8f,$97,$9f,$a7,$af,$b7,$bf,$c7
        .byte $d4,$dc,$e4,$ec,$f4,$fc,$04,$0c,$14,$1c,$24,$2c,$34,$3c,$44,$4c
        .byte $54,$5c,$64,$6c,$74,$7c,$84,$8c,$94,$9c,$a4,$ac,$b4,$bc,$c4,$cc
        .byte $d9,$e1,$e9,$f1,$f9,$01,$09,$11,$19,$21,$29,$31,$39,$41,$49,$51
        .byte $59,$61,$69,$71,$79,$81,$89,$91,$99,$a1,$a9,$b1,$b9,$c1,$c9,$d1
        .byte $de,$e6,$ee,$f6,$fe,$06,$0e,$16,$1e,$26,$2e,$36,$3e,$46,$4e,$56
        .byte $5e,$66,$6e,$76,$7e,$86,$8e,$96,$9e,$a6,$ae,$b6,$be,$c6,$ce,$d6
        .byte $e3,$eb,$f3,$fb,$03,$0b,$13,$1b,$23,$2b,$33,$3b,$43,$4b,$53,$5b
        .byte $63,$6b,$73,$7b,$83,$8b,$93,$9b,$a3,$ab,$b3,$bb,$c3,$cb,$d3,$db

.org $8B00
sprite_glyphs:
        .byte $3C,$7E,$DB,$FF,$FF,$DB,$7E,$3C
        .byte $14,$69,$BF,$E7,$E7,$BF,$69,$14
.org $FFF8
nmi_handler:
    rti
irq_handler:
    rti
.word nmi_handler, start, irq_handler
