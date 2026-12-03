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

; Checked Q8.8 add: A/X + B (BFB2/3). Carry set on signed overflow.
geo_add:
 clc
 adc $bfb2
 pha
 txa
 adc $bfb3
 tax
 bvs @overflow
 pla
 clc
 rts
@overflow:
 pla
 sec
 rts
; Project one camera-space component: A/X = coordinate Q8.8,
; B = positive depth Q8.8, Y = integer focal length (0..127).
; Returns signed Q8.8 offset, carry on invalid depth or overflow.
; No screen center added. Preserves Y. Clobbers math registers.
geo_project:
 pha
 lda $bfb3
 bmi @bad_depth
 ora $bfb2
 beq @bad_depth
 pla
 sta $bfb0
 stx $bfb1
 lda #4
 sta $bfbe
@wait:
 lda $bfbe
 lsr
 bcs @wait
 lsr
 bcs @bad
 ; Require quotient to fit signed 16 bits before multiplying.
 lda $bfb5
 bmi @negative
 lda $bfb6
 ora $bfb7
 bne @bad
 bra @scale
@negative:
 lda $bfb6
 and $bfb7
 cmp #$ff
 bne @bad
@scale:
 lda $bfb4
 sta $bfb0
 lda $bfb5
 sta $bfb1
 sty $bfb2
 stz $bfb3
 lda #1
 sta $bfbe
 ; Product is already Q8.8 because focal length is integer.
 lda $bfb5
 bmi @neg_product
 lda $bfb6
 ora $bfb7
 bne @bad
 bra @result
@neg_product:
 lda $bfb6
 and $bfb7
 cmp #$ff
 bne @bad
@result:
 lda $bfb4
 ldx $bfb5
 clc
 rts
@bad_depth:
 pla
@bad:
 sec
 rts
