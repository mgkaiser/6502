.org $8000
; Fill 256 bytes of VRAM starting at $2000 with palette indices 0..255.
start:
        LDA #$00
        STA $7FF0
        LDA #$20
        STA $7FF1
        LDA #$01
        STA $7FF4
        LDX #$00
fill:
        TXA
        STA $7FF3
        INX
        BNE fill
idle:
        BRA idle
; NMI, RESET, and IRQ/BRK vectors all enter at $8000.
.org $FFFA
        .word start
        .word start
        .word start
