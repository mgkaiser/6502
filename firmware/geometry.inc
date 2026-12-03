; Include in ca65 application CODE. Hardware math is shared; caller serializes.
; A/X = signed Q8.8 operand low/high, Y preserved. B preloaded in BFB2/3.
; Return A/X = Q8.8 low/high, carry on divide error; multiply wraps.
geo_mul:
 sta $bfb0
 stx $bfb1
 lda #1
 sta $bfbe
 lda $bfb5
 ldx $bfb6
 clc
 rts
geo_div:
 sta $bfb0
 stx $bfb1
 lda #4
 sta $bfbe
@wait:
 lda $bfbe
 lsr
 bcs @wait
 lsr
 bcs @error
 lda $bfb4
 ldx $bfb5
 clc
 rts
@error:
 sec
 rts
; A/X = angle low/high, results in sine/cosine registers.
geo_trig:
 sta $bfb8
 stx $bfb9
 lda #2
 sta $bfbe
 rts
