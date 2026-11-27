; Eightbit Studio 6502 source for the custom 65C02 video simulator.
; Assemble this file for the 6502 architecture and load the resulting
; image at $8000. Only NMOS 6502 instructions are used.
.arch 6502

.org $8000

; Zero-page working variables:
; $00 = current palette index for this row
; $01 = row offset within the current 30-row colour band
; $02 = number of framebuffer rows left
; $03 = first colour band (0..7)
; $04 = first row within that band (0..29)

start:
        ; Set VRAM auto-increment to one byte.
        LDA #$01
        STA $7FF4

        ; Write the complete 256-entry RGB palette at $FD00.
        LDA #$00
        STA $7FF0
        LDA #$FD
        STA $7FF1
        LDX #$00
palette_loop:
        LDA red_table,X
        STA $7FF3
        LDA green_table,X
        STA $7FF3
        LDA blue_table,X
        STA $7FF3
        INX
        BNE palette_loop

        ; Begin with red at the top and draw all 240 rows.
        LDA #$00
        STA $03
        STA $04

frame_loop:
        ; Reset VRAM pointer to the first framebuffer byte.
        LDA #$00
        STA $7FF0
        STA $7FF1

        ; The top row starts at (first_band, first_row).
        LDA $03
        ASL A
        ASL A
        ASL A
        ASL A
        ASL A
        STA $00
        LDA $04
        STA $01
        LDA #$F0
        STA $02                 ; 240 rows

row_loop:
        ; Fill one 256-pixel row with its current palette index.
        LDA $00
        LDX #$00
pixel_loop:
        STA $7FF3
        INX
        BNE pixel_loop          ; 256 writes (X wraps to zero)

        ; Advance to the next source row, changing colour every 30 rows.
        INC $01
        LDA $01
        CMP #$1E
        BNE row_done
        LDA #$00
        STA $01
        LDA $00
        CLC
        ADC #$20
        STA $00                 ; next band, palette index + 32
row_done:
        DEC $02
        BNE row_loop

        ; Advance the software scroll by one source row.
        INC $04
        LDA $04
        CMP #$1E
        BNE frame_loop
        LDA #$00
        STA $04
        INC $03
        LDA $03
        CMP #$08
        BNE frame_loop
        LDA #$00
        STA $03
        JMP frame_loop

; Tables are placed after the executable code in the ROM image.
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


; NMI, RESET, and IRQ/BRK vectors.
.org $FFFA
        .word start
        .word start
        .word start
