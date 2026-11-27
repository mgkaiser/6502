.org $8000
; The video RAM initializes the rainbow bands and advances the
; vertical scroll once per video frame. Keep the 65C02 running.
start:
idle:
        BRA idle

; NMI, RESET, and IRQ/BRK vectors all enter at $8000.
.org $FFFA
        .word start
        .word start
        .word start
