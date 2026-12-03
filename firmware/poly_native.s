.setcpu "65C02"
.include "kernal.inc"
.segment "CODE"
; MODE 3 invokes this bank; scratch A000-A01F and REU 0-26.
buf=$a000
page=$a01b
angle=$a01c
frames=$a01d
vertex=$a01e
phase=$a01f
status=$a020
entry:
 php
 sei
 stz status
 stz $bf15
 stz $bf16
 stz $bf17
 stz $bf18
 stz $bf00
 stz $bf01
 lda #1
 sta $bf02
 stz $bff5
 lda #64
 sta $bfff
 lda #2
 sta page
 stz angle
 stz frames
 ; X is zero for live mode, one for precomputed mode.
 stx $a021
 stz $a022
 lda $a021
 beq start_timing
 ; Generate exactly the same 60 sets of vertices before timing.
precompute:
 jsr geometry
 ldx $a022
 ldy #0
@store:
 lda buf+18,y
 sta $a100,x
 inx
 iny
 cpy #8
 bne @store
 stx $a022
 inc angle
 inc angle
 inc angle
 inc frames
 lda frames
 cmp #32
 bne precompute
 ; second half uses a separate page
 stz $a022
precompute2:
 jsr geometry
 ldx $a022
 ldy #0
@store:
 lda buf+18,y
 sta $a200,x
 inx
 iny
 cpy #8
 bne @store
 stx $a022
 inc angle
 inc angle
 inc angle
 inc frames
 lda frames
 cmp #60
 bne precompute2
 stz frames
 stz angle
 stz $a022
start_timing:
 stz $bfe8
frame:
 ldx #26
@copy:
 lda template,x
 sta buf,x
 dex
 bpl @copy
 lda page
 sta buf+8
 sta buf+17
 lda $a021
 bne @cached
 jsr geometry
 bra @submit
@cached:
 ldx $a022
 ldy #0
 lda frames
 cmp #32
 bcs @second
@first:
 lda $a100,x
 sta buf+18,y
 inx
 iny
 cpy #8
 bne @first
 bra @loaded
@second:
 lda $a200,x
 sta buf+18,y
 inx
 iny
 cpy #8
 bne @second
@loaded:
 stx $a022
@submit:
 lda #0
 ldx #<dma_desc
 ldy #>dma_desc
 ; DMA descriptor in ROM is readable by CPU; KERNAL copies it.
 jsr K_DMA_START
 bcc :+
 jmp fail
:
 jsr K_DMA_WAIT
 bcc :+
 jmp fail
:
 lda #3
 ldx #<list_desc
 ldy #>list_desc
 jsr K_GDC_SUBMIT
 bcc :+
 jmp fail
:
 jsr K_GDC_WAIT
 bcc :+
 jmp fail
:
 lda page
 ora #128
 sta $bfff
@flip:
 lda $bfff
 bmi @flip
 and #$63
 sta phase
 lda page
 ora #$60
 cmp phase
 beq :+
 jmp fail
:
 inc frames
 lda frames
 cmp #60
 bne :+
 jmp finish
:
 lda $bff9
 and #1
 beq :+
 lda $bff8
 bra finish
:
 lda page
 eor #3
 sta page
 inc angle
 inc angle
 inc angle
 jmp frame
fail:
 lda #1
 sta status
finish:
 lda #1
 sta $bfe8
 lda #64
 sta $bfff
 lda #1
 sta $bff5
 plp
 clc
 rts
geometry:
 stz vertex
 lda angle
 sta phase
@vertex:
 stz $bfb8
 lda phase
 sta $bfb9
 lda #2
 sta $bfbe
 lda #70
 sta $bfb2
 stz $bfb3
 lda $bfbc
 sta $bfb0
 lda $bfbd
 sta $bfb1
 lda #1
 sta $bfbe
 lda $bfb5
 clc
 adc #128
 ldx vertex
 sta buf+18,x
 lda $bfba
 sta $bfb0
 lda $bfbb
 sta $bfb1
 lda #1
 sta $bfbe
 lda $bfb5
 clc
 adc #120
 sta buf+19,x
 inc vertex
 inc vertex
 lda phase
 clc
 adc #64
 sta phase
 lda vertex
 cmp #8
 bne @vertex
 rts
template: .byte 6,0,0,0,0,0,0,0,0,5,4,0,0,0,200,0,0,0,0,0,0,0,0,0,0,0,255
dma_desc: .byte 0,$a0,0,0,0,0,27,0,0,0
list_desc: .byte 0,0,0,27,0,0,0,0,0
