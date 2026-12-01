.setcpu "65C02"
.segment "CODE"
.export file_save_fixed, file_load_fixed, disk_fixed
.export boot, rdkey, cout, stopcheck, cls, color, locate, demo, bankcall, banktest, catalog
col=$0200
row=$0201
ch=$0202
page=$0203
boot:
 sei
 cld
 ldx #$ff
 txs
 stz $7ffd
 stz $7c90
 stz $7c91
 stz $7ff6
 ldx #0
@sprites_clear:
 stz $7b00,x
 inx
 bpl @sprites_clear
 lda #1
 sta $7ff4
 sta $7ff5
 stz col
 stz row
 ; map bases and font
 ldx #0
@ext:
 lda indices,x
 sta $7fff
 lda values,x
 sta $7ffe
 inx
 cpx #12
 bne @ext
 stz $7ff0
 lda #$50
 sta $7ff1
 stz $7ff2
 ldx #0
@font:
 lda $b800,x
 sta $7ff3
 inx
 bne @font
 ldx #0
@f1: lda $b900,x
 sta $7ff3
 inx
 bne @f1
@f2: lda $ba00,x
 sta $7ff3
 inx
 bne @f2
@f3: lda $bb00,x
 sta $7ff3
 inx
 bne @f3
@f4: lda $bc00,x
 sta $7ff3
 inx
 bne @f4
@f5: lda $bd00,x
 sta $7ff3
 inx
 bne @f5
@f6: lda $be00,x
 sta $7ff3
 inx
 bne @f6
@f7: lda $bf00,x
 sta $7ff3
 inx
 bne @f7
 lda #$fa
 sta $7ff0
 lda #$ff
 sta $7ff1
 lda #3
 sta $7ff2
 stz $7ff3
 stz $7ff3
 stz $7ff3
 lda #$ff
 sta $7ff3
 sta $7ff3
 sta $7ff3
 stz $7ff2
 stz $7ff0
 lda #$44
 sta $7ff1
 lda #$ff
 jsr fill
 lda #$fe
 jsr fill
 lda #$40
 sta $7ff1
 lda #$20
 jsr fill
 lda #2
 sta $7ffa
 lda #1
 sta $7ffd
 jmp $8000
indices: .byte 3,4,5,6,7,8,9,10,11,18,19,20
values: .byte 0,$40,0,0,$44,0,0,$48,0,0,$50,0
fill:
 ldy #4
 ldx #0
@loop: sta $7ff3
 inx
 bne @loop
 dey
 bne @loop
 rts
rdkey:
 phx
 phy
 lda col
 cmp #32
 bcc :+
 jsr advance_row
:
 jsr position
 lda #127
 sta $7ff3
@wait:
 lda $7ff9
 beq @wait
 jsr position
 lda #32
 sta $7ff3
 ply
 plx
 lda $7ff8
 cmp #27
 bne @notescape
 lda #3
@notescape:
 cmp #8
 bne @case
 lda #$5f
@case:
 cmp #'a'
 bcc @done
 cmp #'z'+1
 bcs @done
 and #$df
@done: rts
; Carry set requests BREAK. Leave ordinary keys queued.
stopcheck:
 pha
@poll:
 lda $7ff9
 and #2
 beq @none
 lda $7ff8
 cmp #3
 beq @break
 cmp #27
 bne @none
@break:
 pla
 sec
 rts
@none:
 pla
 clc
 rts
; preserve A X Y and flags
cout:
 php
 pha
 phx
 phy
 and #$7f
 cmp #13
 beq newline
 cmp #10
 beq done
 cmp #$5f
 beq back
 cmp #32
 bcc done
 sta ch
 lda col
 cmp #32
 bcc @write
 jsr advance_row
@write:
 jsr position
 lda ch
 sta $7ff3
 inc col
 bra done
newline:
 jsr advance_row
 bra done
advance_row:
 stz col
 inc row
 lda row
 cmp #30
 bcc @return
 dec row
 ; copy rows 1..29 upward using rectangular blitter
 ldx #0
@setup:
 lda blitvals,x
 sta $7fff
 inx
 lda blitvals,x
 sta $7ffe
 inx
 cpx #28
 bne @setup
 lda #$26
 sta $7fff
 lda #1
 sta $7ffe
@busy:
 lda $7ffe
 and #1
 bne @busy
 jsr position
 ldx #32
 lda #32
@clear: sta $7ff3
 dex
 bne @clear
@return:
 rts
back:
 lda col
 beq done
 dec col
 jsr position
 lda #32
 sta $7ff3
done:
 ply
 plx
 pla
 plp
 rts
position:
 lda row
 lsr
 lsr
 lsr
 clc
 adc #$40
 sta $7ff1
 lda row
 asl
 asl
 asl
 asl
 asl
 ora col
 sta $7ff0
 stz $7ff2
 rts
blitvals: .byte $27,32,$28,$40,$29,0,$2a,0,$2b,$40,$2c,0,$2d,32,$2e,0,$2f,29,$30,0,$31,32,$32,0,$33,32,$34,0

cls:
 stz col
 stz row
 lda #1
 sta $7ff4
 jsr position
 lda #32
 jmp fill
color:
 pha
 phx
 lda #1
 sta $7ff4
 stz $7ff0
 stz $7ff2
 lda #$44
 sta $7ff1
 pla
 tay
 pla
 phy
 jsr fill
 ply
 tya
 jmp fill
locate:
 sta col
 stx row
 rts
demo:
 stz $7ff6
 sei
 ldx #$ff
 txs
 stz $7ffd
 jmp $8000
.include "bankcall.s"

.export bpeek, bpoke
; A=bank selector ($80/$81), X=offset low, Y=offset high ($00-$3f).
; Fixed code, self-contained pointer in reserved RAM; preserve caller bank.
bpeek:
 php
 sei
 sta $020d
 stx $020e
 tya
 ora #$80
 sta $020f
 lda $7ffd
 pha
 lda $020d
 sta $7ffd
 ; use a saved zero-page pointer for indirect access
 lda $06
 pha
 lda $07
 pha
 lda $020e
 sta $06
 lda $020f
 sta $07
 lda ($06)
 tax
 pla
 sta $07
 pla
 sta $06
 pla
 sta $7ffd
 txa
 plp
 rts
; Write value in $0210; same bank/offset inputs.
bpoke:
 php
 sei
 sta $020d
 stx $020e
 tya
 ora #$80
 sta $020f
 lda $7ffd
 pha
 lda $020d
 sta $7ffd
 lda $06
 pha
 lda $07
 pha
 lda $020e
 sta $06
 lda $020f
 sta $07
 lda $0210
 sta ($06)
 pla
 sta $07
 pla
 sta $06
 pla
 sta $7ffd
 plp
 rts

.export sprite_arm, sprite_nmi
sp=$7b00
sprite_arm:
 lda $7ff6
 ora #1
 sta $7ff6
 rts
; Preserve foreground VRAM pointer and increment; no BASIC zero page.
sprite_nmi:
 pha
 phx
 phy
 cld
 lda $7ff0
 pha
 lda $7ff1
 pha
 lda $7ff2
 pha
 lda $7ff4
 pha
 lda #1
 sta $7ff4
 ldx #0
@slot:
 lda sp+15,x
 bne :+
 jmp @next
:
 lda sp+2,x
 beq @animation
 ; DDA: add absolute distance each frame, subtract duration
 ; repeatedly; move one pixel toward target per subtraction.
 lda sp+8,x
 clc
 adc sp+5,x
 ldy #0
 bcc @xcheck
 iny
@xcheck:
 cpy #0
 bne @xstep
 cmp sp+7,x
 bcc @xsave
@xstep:
 sec
 sbc sp+7,x
 bcs :+
 dey
:
 pha
 lda sp,x
 cmp sp+3,x
 beq @xdone
 bcc @xinc
 dec sp,x
 bra @xdone
@xinc:
 inc sp,x
@xdone:
 pla
 bra @xcheck
@xsave:
 sta sp+8,x
 lda sp+9,x
 clc
 adc sp+6,x
 ldy #0
 bcc @ycheck
 iny
@ycheck:
 cpy #0
 bne @ystep
 cmp sp+7,x
 bcc @ysave
@ystep:
 sec
 sbc sp+7,x
 bcs :+
 dey
:
 pha
 lda sp+1,x
 cmp sp+4,x
 beq @ydone
 bcc @yinc
 dec sp+1,x
 bra @ydone
@yinc:
 inc sp+1,x
@ydone:
 pla
 bra @ycheck
@ysave:
 sta sp+9,x
 dec sp+2,x
@animation:
 lda sp+10,x
 beq @position
 dec sp+14,x
 bne @position
 lda sp+10,x
 sta sp+14,x
 lda sp+13,x
 cmp sp+12,x
 bcc :+
 lda sp+11,x
 bra @frame
:
 inc a
@frame:
 sta sp+13,x
@position:
 stx $7ff0
 lda #$f9
 sta $7ff1
 lda #3
 sta $7ff2
 lda sp,x
 sta $7ff3
 lda sp+1,x
 sta $7ff3
 lda sp+10,x
 beq @next
 ; 1bpp frame glyphs at $06000, 8 bytes each.
 lda sp+13,x
 asl
 asl
 asl
 sta $7ff3
 lda sp+13,x
 lsr
 lsr
 lsr
 lsr
 lsr
 ora #$60
 sta $7ff3
 stz $7ff3
@next:
 txa
 clc
 adc #16
 tax
 bmi :+
 jmp @slot
:
 pla
 sta $7ff4
 pla
 sta $7ff2
 pla
 sta $7ff1
 pla
 sta $7ff0
 lda $7ff6
 ora #1
 sta $7ff6
 ply
 plx
 pla
 rti
