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
 ; Restore maximum CPU speed on every KERNAL boot.
 lda #8
 sta $bfed
 stz $bffd
 stz $bc90
 stz $bc91
 stz $bff6
 stz $bf8d
 stz $bb84
 ldx #0
@irq_init:
 lda #<irq_noop
 sta $bbc0,x
 lda #>irq_noop
 sta $bbc1,x
 inx
 inx
 cpx #64
 bne @irq_init
 lda #<sprite_service
 sta $bbc0
 lda #>sprite_service
 sta $bbc1
 ldx #0
@sprites_clear:
 stz $bb00,x
 inx
 bpl @sprites_clear
 lda #1
 sta $bff4
 sta $bff5
 stz col
 stz row
 ; map bases and font
 ldx #0
@ext:
 ldy indices,x
 lda values,x
 sta $bf00,y
 inx
 cpx #12
 bne @ext
 stz $bff0
 lda #$50
 sta $bff1
 stz $bff2
 ldx #0
@font:
 lda $d800,x
 sta $bff3
 inx
 bne @font
 ldx #0
@f1: lda $d900,x
 sta $bff3
 inx
 bne @f1
@f2: lda $da00,x
 sta $bff3
 inx
 bne @f2
@f3: lda $db00,x
 sta $bff3
 inx
 bne @f3
@f4: lda $dc00,x
 sta $bff3
 inx
 bne @f4
@f5: lda $dd00,x
 sta $bff3
 inx
 bne @f5
@f6: lda $de00,x
 sta $bff3
 inx
 bne @f6
@f7: lda $df00,x
 sta $bff3
 inx
 bne @f7
 ; Initialize RGBI and fifteen intensity ramps at $3FD00.
 stz $bff0
 lda #$fd
 sta $bff1
 lda #3
 sta $bff2
 ldx #0
@rgbi:
 lda default_rgbi,x
 sta $bff3
 inx
 cpx #48
 bne @rgbi
 ; Each ramp has 16 levels, from black to its full hue.
 ldx #0
@ramp:
 ldy #0
@level:
 tya
 jsr palette_scale
 sta $bff3
 inx
 tya
 jsr palette_scale
 sta $bff3
 inx
 tya
 jsr palette_scale
 sta $bff3
 dex
 dex
 iny
 cpy #16
 bne @level
 inx
 inx
 inx
 cpx #45
 bne @ramp
 lda #$fa
 sta $bff0
 lda #$ff
 sta $bff1
 lda #3
 sta $bff2
 stz $bff3
 stz $bff3
 stz $bff3
 lda #$ff
 sta $bff3
 sta $bff3
 sta $bff3
 stz $bff2
 stz $bff0
 lda #$44
 sta $bff1
 lda #$ff
 jsr fill
 lda #$fe
 jsr fill
 lda #$40
 sta $bff1
 lda #$20
 jsr fill
 lda #2
 sta $bffa
 lda #1
 sta $bffd
 jmp $c000
; A=level, X=component index; preserve X/Y.
palette_scale:
 phy
 tay
 lda #0
 cpy #0
 beq @done
 clc
@add:
 adc default_steps,x
 dey
 bne @add
@done:
 ply
 rts
default_rgbi:
 .byte $00,$00,$00,$00,$00,$aa,$00,$aa,$00,$00,$aa,$aa,$aa,$00,$00,$aa,$00,$aa,$aa,$55,$00,$aa,$aa,$aa
 .byte $55,$55,$55,$55,$55,$ff,$55,$ff,$55,$55,$ff,$ff,$ff,$55,$55,$ff,$55,$ff,$ff,$ff,$55,$ff,$ff,$ff
default_steps:
 .byte $11,$11,$11,$11,$00,$00,$11,$06,$00,$11,$0b,$00,$11,$11,$00,$0b,$11,$00,$00,$11,$00,$00,$11,$0b
 .byte $00,$11,$11,$00,$0b,$11,$00,$00,$11,$0b,$00,$11,$11,$00,$11,$11,$00,$06,$11,$0b,$06
indices: .byte 3,4,5,6,7,8,9,10,11,18,19,20
values: .byte 0,$40,0,0,$44,0,0,$48,0,0,$50,0
fill:
 ldy #4
 ldx #0
@loop: sta $bff3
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
 sta $bff3
@wait:
 lda $bb84
 beq :+
 stz $bb84
 jsr position
 lda #32
 sta $bff3
 ply
 plx
 lda #3
 rts
:
 lda $bff9
 beq @wait
 jsr position
 lda #32
 sta $bff3
 ply
 plx
 lda $bff8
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
 lda $bb84
 beq @poll
 stz $bb84
 bra @break
@poll:
 lda $bff9
 and #2
 beq @none
 lda $bff8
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
 sta $bff3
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
 ldy blitvals,x
 inx
 lda blitvals,x
 sta $bf00,y
 inx
 cpx #28
 bne @setup
 lda #1
 sta $bf26
@busy:
 lda $bf26
 and #1
 bne @busy
 jsr position
 ldx #32
 lda #32
@clear: sta $bff3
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
 sta $bff3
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
 sta $bff1
 lda row
 asl
 asl
 asl
 asl
 asl
 ora col
 sta $bff0
 stz $bff2
 rts
blitvals: .byte $27,32,$28,$40,$29,0,$2a,0,$2b,$40,$2c,0,$2d,32,$2e,0,$2f,29,$30,0,$31,32,$32,0,$33,32,$34,0

cls:
 stz col
 stz row
 lda #1
 sta $bff4
 jsr position
 lda #32
 jmp fill
color:
 pha
 phx
 lda #1
 sta $bff4
 stz $bff0
 stz $bff2
 lda #$44
 sta $bff1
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
 stz $bff6
 sei
 ldx #$ff
 txs
 ; Load three consecutive diagnostic banks into RAM at $4000-$9fff.
 lda #3
 sta $bffd
 stz $06
 stz $08
 lda #$c0
 sta $07
 lda #$40
 sta $09
 ldy #0
@copy:
 lda ($06),y
 sta ($08),y
 iny
 bne @copy
 inc $07
 inc $09
 lda $07
 cmp #$e0
 bne @copy
 inc $bffd
 lda #$c0
 sta $07
 lda $09
 cmp #$a0
 bne @copy
 stz $bffd
 jmp $4000
.include "bankcall.s"

.export bpeek, bpoke
; A=bank selector ($80/$81), X=offset low, Y=offset high ($00-$3f).
; Fixed code, self-contained pointer in reserved RAM; preserve caller bank.
bpeek:
bpoke:
 sec
 rts

.export sprite_arm, sprite_nmi, irq_dispatch
sp=$bb00
sprite_arm:
 lda #1
 sta $bf88
 lda $bf84
 ora #1
 sta $bf84
 lda #1
 sta $bf8d
 cli
 rts
; RESTORE requests a safe BASIC STOP at the next polling point.
; Never abandon an in-progress disk operation or interpreter mutation.
sprite_nmi:
 pha
 lda $bffd
 cmp #1
 bne :+
 lda #1
 sta $bb84
:
 pla
 rti
.export irq_install, irq_enable_source, irq_disable_source
; A=source, X/Y=handler address. Preserve caller interrupt mask.
irq_install:
 cmp #32
 bcs irq_bad
 php
 sei
 asl
 phx
 tax
 pla
 sta $bbc0,x
 tya
 sta $bbc1,x
 plp
 clc
 rts
irq_bad:
 sec
 rts
irq_enable_source:
 cmp #32
 bcs irq_bad
 php
 sei
 jsr irq_mask
 ora $bf84,x
 sta $bf84,x
 lda #1
 sta $bf8d
 plp
 clc
 rts
irq_disable_source:
 cmp #32
 bcs irq_bad
 php
 sei
 jsr irq_mask
 eor #$ff
 and $bf84,x
 sta $bf84,x
 plp
 clc
 rts
irq_mask:
 pha
 and #7
 tax
 lda irq_bits,x
 tay
 pla
 lsr
 lsr
 lsr
 tax
 tya
 rts
; Handler table $BBC0-$BBFF, fixed-ROM or current-bank RTS handlers.
irq_dispatch:
 pha
 phx
 phy
 cld
 tsx
 lda $0104,x
 and #$10
 bne irq_exit
 lda $bffd
 pha
 lda $bf8c
 cmp #32
 bcs irq_restore
 pha
 and #7
 tax
 lda irq_bits,x
 pha
 tsx
 lda $0102,x
 lsr
 lsr
 lsr
 tax
 pla
 sta $bf88,x
 pla
 asl
 tax
 jsr irq_call
irq_restore:
 pla
 sta $bffd
irq_exit:
 ply
 plx
 pla
 rti
irq_call:
 jmp ($bbc0,x)
irq_noop:
 rts
irq_bits: .byte 1,2,4,8,16,32,64,128
sprite_service:
 pha
 phx
 phy
 cld
 lda $bff0
 pha
 lda $bff1
 pha
 lda $bff2
 pha
 lda $bff4
 pha
 lda #1
 sta $bff4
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
 stx $bff0
 lda #$f9
 sta $bff1
 lda #3
 sta $bff2
 lda sp,x
 sta $bff3
 lda sp+1,x
 sta $bff3
 lda sp+10,x
 beq @next
 ; 1bpp frame glyphs at $06000, 8 bytes each.
 lda sp+13,x
 asl
 asl
 asl
 sta $bff3
 lda sp+13,x
 lsr
 lsr
 lsr
 lsr
 lsr
 ora #$60
 sta $bff3
 stz $bff3
@next:
 txa
 clc
 adc #16
 tax
 bmi :+
 jmp @slot
:
 pla
 sta $bff4
 pla
 sta $bff2
 pla
 sta $bff1
 pla
 sta $bff0
 ply
 plx
 pla
 rts

; Public DMA API: A=operation 0..4, X/Y=10-byte descriptor pointer.
; Descriptor: host LMH, REU LMH, length LM, fill, IRQ enable.
; Use stack-local pointer via saved zero page; no persistent workspace.
.export dma_start, dma_status, dma_wait, dma_size
dma_start:
 php
 sei
 cmp #5
 bcs @invalid
 pha
 lda $bfc0
 and #1
 bne @busy
 lda $06
 pha
 lda $07
 pha
 stx $06
 sty $07
 ldy #2
 lda ($06),y
 cmp #4
 bcs @bad_desc
 sta $bfc9
 ldy #0
 lda ($06),y
 sta $bfc2
 iny
 lda ($06),y
 sta $bfc3
 ldy #3
 ldx #0
@copy:
 lda ($06),y
 sta $bfc4,x
 iny
 inx
 cpx #5
 bne @copy
 lda ($06),y
 sta $bfcb
 iny
 lda ($06),y
 and #1
 sta $bfca
 pla
 sta $07
 pla
 sta $06
 pla
 cmp #2
 bcs @launch
 ldx $bfc9
 bne @invalid
@launch:
 ora #$80
 sta $bfc1
 plp
 jmp dma_status
@bad_desc:
 pla
 sta $07
 pla
 sta $06
 pla
@invalid:
 plp
 lda #$80
 sec
 rts
@busy:
 pla
 plp
 lda #1
 sec
 rts
dma_wait:
 lda $bfc0
 and #1
 bne dma_wait
dma_status:
 lda $bfc0
 and #7
 pha
 and #4
 beq :+
 pla
 sec
 rts
:
 pla
 clc
 rts
dma_size:
 lda $bfcc
 rts

.export gdc_start,gdc_wait,gdc_status,gdc_submit
; X/Y descriptor: x1,y1,x2,y2,color,base LMH,IRQ enable.
gdc_start:
 lda #0
gdc_submit:
 php
 sei
 cmp #7
 bcs @invalid
 cmp #4
 beq @invalid
 cmp #5
 beq @invalid
 asl
 asl
 asl
 ora #1
 pha
 lda $bf36
 and #1
 bne @busy
 lda $06
 pha
 lda $07
 pha
 stx $06
 sty $07
 ldy #0
@copy:
 lda ($06),y
 sta $bf37,y
 iny
 cpy #9
 bne @copy
 pla
 sta $07
 pla
 sta $06
 pla
 sta $bf36
 plp
 jmp gdc_status
@invalid:
 plp
 lda #$80
 sec
 rts
@busy:
 pla
 plp
 lda #1
 sec
 rts
gdc_wait:
 lda $bf36
 and #1
 bne gdc_wait
gdc_status:
 lda $bf36
 and #7
 pha
 and #4
 beq :+
 pla
 sec
 rts
:
 pla
 clc
 rts

; Math API: operands/results in MPU registers, synchronous command.
; A=opcode 0..7, returns A=status, C=error; X/Y preserved.
.export math_exec, math_trig
math_exec:
 cmp #8
 bcs @invalid
 pha
 lda $bfbe
 and #1
 bne @busy
 pla
 sta $bfbe
@wait:
 lda $bfbe
 lsr a
 bcs @wait
 asl a
 cmp #2
 rts
@busy:
 pla
 lda #1
 sec
 rts
@invalid:
 lda #$80
 sec
 rts
; A=phase 0..255, returns sine in A/X (low/high), cosine in registers.
math_trig:
 pha
 lda $bfbe
 and #1
 bne @busy
 pla
 stz $bfb8
 sta $bfb9
 lda #2
 jsr math_exec
 bcs @done
 lda $bfba
 ldx $bfbb
 clc
@done:
 rts
@busy:
 pla
 lda #1
 sec
 rts

.export geo_rotate,geo_project3
; XY descriptor pointer. Preserve ZP06/07; caller owns descriptor and MPU.
geo_rotate:
 lda #0
 bra geo_enter
geo_project3:
 lda #1
geo_enter:
 pha
 lda $bfbe
 and #1
 beq :+
 pla
 sec
 rts
:
 pla
 pha
 lda $06
 pha
 lda $07
 pha
 stx $06
 sty $07
 tsx
 lda $0103,x
 beq :+
 jmp @project
:
 ldx #0
@axis:
 phx
 txa
 clc
 adc #6
 tay
 lda ($06),y
 bne :+
 jmp @skip
:
 jsr math_trig
 bcc :+
 jmp @axisbad
:
 ldy #14
 lda $bfba
 sta ($06),y
 iny
 lda $bfbb
 sta ($06),y
 iny
 lda $bfbc
 sta ($06),y
 iny
 lda $bfbd
 sta ($06),y
 plx
 phx
 lda geo_u,x
 ldy #18
 sta ($06),y
 lda geo_v,x
 iny
 sta ($06),y
 ; u'=u*cos-v*sin, v'=u*sin+v*cos
 ldy #18
 lda ($06),y
 ldx #16
 jsr geo_term
 ldy #20
 sta ($06),y
 iny
 txa
 sta ($06),y
 ldy #19
 lda ($06),y
 ldx #14
 jsr geo_term
 ldy #20
 eor #$ff
 sec
 adc ($06),y
 sta ($06),y
 iny
 txa
 eor #$ff
 adc ($06),y
 sta ($06),y
 ldy #18
 lda ($06),y
 ldx #14
 jsr geo_term
 ldy #22
 sta ($06),y
 iny
 txa
 sta ($06),y
 ldy #19
 lda ($06),y
 ldx #16
 jsr geo_term
 ldy #22
 clc
 adc ($06),y
 sta ($06),y
 iny
 txa
 adc ($06),y
 sta ($06),y
 ldy #18
 lda ($06),y
 tax
 ldy #20
 jsr geo_copyword
 ldy #19
 lda ($06),y
 tax
 ldy #22
 jsr geo_copyword
@skip:
 plx
 inx
 cpx #3
 bne :+
 jmp @ok
:
 jmp @axis
@axisbad:
 plx
 jmp @bad
@project:
 ldy #5
 lda ($06),y
 bpl :+
 jmp @bad
:
 dey
 ora ($06),y
 bne :+
 jmp @bad
:
 ldx #0
@component:
 phx
 txa
 tay
 lda ($06),y
 sta $bfb0
 iny
 lda ($06),y
 sta $bfb1
 ldy #9
 lda ($06),y
 sta $bfb2
 stz $bfb3
 lda #1
 jsr math_exec
 lda $bfb4
 sta $bfb0
 lda $bfb5
 sta $bfb1
 lda $bfb6
 sta $bfb8
 lda $bfb7
 sta $bfb9
 ldy #4
 lda ($06),y
 sta $bfb2
 iny
 lda ($06),y
 sta $bfb3
 lda #7
 jsr math_exec
 bcs @projbad
 ; Verify signed 32-bit quotient fits signed 16-bit output.
 lda $bfb5
 bmi @projneg
 lda $bfb6
 ora $bfb7
 bne @projbad
 bra @projfit
@projneg:
 lda $bfb6
 and $bfb7
 cmp #$ff
 bne @projbad
@projfit:
 plx
 txa
 clc
 adc #10
 tay
 lda $bfb4
 sta ($06),y
 iny
 lda $bfb5
 sta ($06),y
 inx
 inx
 cpx #4
 beq :+
 jmp @component
:
@ok:
 clc
 bra @leave
@projbad:
 plx
@bad:
 sec
@leave:
 pla
 sta $07
 pla
 sta $06
 pla
 rts
; A=coordinate offset, X=coefficient offset. Q8.8 product wraps.
geo_term:
 tay
 lda ($06),y
 sta $bfb0
 iny
 lda ($06),y
 sta $bfb1
 txa
 tay
 lda ($06),y
 sta $bfb2
 iny
 lda ($06),y
 sta $bfb3
 lda #1
 jsr math_exec
 lda $bfb5
 ldx $bfb6
 rts
geo_copyword:
 lda ($06),y
 pha
 iny
 lda ($06),y
 phx
 phy
 pha
 txa
 tay
 pla
 iny
 sta ($06),y
 ply
 plx
 pla
 phx
 phy
 pha
 txa
 tay
 pla
 sta ($06),y
 ply
 plx
 rts
geo_u: .byte 4,2,0
geo_v: .byte 0,4,2

.export geo_matrix,geo_transform,geo_dot,geo_cross,geo_bulk,geo_clip
; Fixed descriptor extension; all arithmetic wraps to signed Q8.8.
; Shared entry saves pointer and dispatches through a fixed jump table.
geo_matrix:
 lda #0
 bra geo_ext
geo_transform:
 lda #1
 bra geo_ext
geo_dot:
 lda #2
 bra geo_ext
geo_cross:
 lda #3
 bra geo_ext
geo_bulk:
 lda #4
 bra geo_ext
geo_clip:
 lda #5
geo_ext:
 pha
 lda $bfbe
 and #1
 beq :+
 pla
 sec
 rts
:
 pla
 pha
 lda $06
 pha
 lda $07
 pha
 stx $06
 sty $07
 tsx
 lda $0103,x
 asl a
 tax
 jsr geo_dispatch
 pla
 sta $07
 pla
 sta $06
 pla
 rts
geo_dispatch:
 jmp (geo_entries,x)
geo_entries: .word gm_build,gm_apply,gm_dot,gm_cross,gm_bulk,gm_clip
gm_build:
 ldy #5
@save:
 lda ($06),y
 pha
 dey
 bpl @save
 ldx #0
@column:
 phx
 ldy #5
 lda #0
@zero:
 sta ($06),y
 dey
 bpl @zero
 txa
 asl a
 inc a
 tay
 lda #1
 sta ($06),y
 ldx $06
 ldy $07
 jsr geo_rotate
 plx
 bcs @error
 phx
 txa
 asl a
 sta $bfb0
 asl a
 clc
 adc $bfb0
 adc #24
 tax
 ldy #0
@copy:
 jsr geo_copyword
 inx
 inx
 iny
 cpy #6
 bne @copy
 plx
 inx
 cpx #3
 bne @column
 clc
 bra @restore
@error:
 sec
@restore:
 ldy #0
@pop:
 pla
 sta ($06),y
 iny
 ; CPY changes carry; preserve status across loop comparison.
 php
 cpy #6
 beq @restored
 plp
 bra @pop
@restored:
 plp
 rts
; A/X term from geo_term, accumulate into scratch word 20.
gm_acc:
 ldy #20
 clc
 lda ($06),y
 adc $bfb4
 sta ($06),y
 iny
 lda ($06),y
 adc $bfb5
 sta ($06),y
 iny
 lda ($06),y
 adc $bfb6
 sta ($06),y
 iny
 lda ($06),y
 adc $bfb7
 sta ($06),y
 ; 40-bit signed accumulator: sign extension of product.
 lda $bfb7
 bmi @negative
 lda #0
 bra @extend
@negative:
 lda #255
@extend:
 ldy #19
 adc ($06),y
 sta ($06),y
 rts
gm_zero:
 ldy #19
 lda #0
@loop:
 sta ($06),y
 iny
 cpy #24
 bne @loop
 rts
gm_apply:
 ldx #0
@row:
 phx
 jsr gm_zero
 plx
 phx
 txa
 clc
 adc #24
 tax
 lda #0
 jsr geo_term
 jsr gm_acc
 plx
 phx
 txa
 clc
 adc #30
 tax
 lda #2
 jsr geo_term
 jsr gm_acc
 plx
 phx
 txa
 clc
 adc #36
 tax
 lda #4
 jsr geo_term
 jsr gm_acc
 jsr gm_check
 bcc :+
 plx
 sec
 rts
:
 plx
 phx
 txa
 clc
 adc #48
 tax
 ldy #21
 jsr geo_copyword
 plx
 inx
 inx
 cpx #6
 bne @row
 ldx #0
 ldy #48
@copy:
 jsr geo_copyword
 inx
 inx
 iny
 cpx #6
 bne @copy
 clc
 rts
gm_dot:
 jsr gm_zero
 lda #0
 ldx #42
 jsr geo_term
 jsr gm_acc
 lda #2
 ldx #44
 jsr geo_term
 jsr gm_acc
 lda #4
 ldx #46
 jsr geo_term
 jsr gm_acc
 jsr gm_check
 bcc :+
 rts
:
 ldx #48
 ldy #21
 jsr geo_copyword
 clc
 rts
gm_cross:
 jsr gm_zero
 lda #2
 ldx #46
 jsr geo_term
 jsr gm_acc
 lda #4
 ldx #44
 jsr geo_term
 jsr gm_sub
 jsr gm_check
 bcc :+
 rts
:
 ldx #48
 ldy #21
 jsr geo_copyword
 jsr gm_zero
 lda #4
 ldx #42
 jsr geo_term
 jsr gm_acc
 lda #0
 ldx #46
 jsr geo_term
 jsr gm_sub
 jsr gm_check
 bcc :+
 rts
:
 ldx #50
 ldy #21
 jsr geo_copyword
 jsr gm_zero
 lda #0
 ldx #44
 jsr geo_term
 jsr gm_acc
 lda #2
 ldx #42
 jsr geo_term
 jsr gm_sub
 jsr gm_check
 bcc :+
 rts
:
 ldx #52
 ldy #21
 jsr geo_copyword
 clc
 rts
; Carry set if shifted 40-bit accumulator exceeds signed Q8.8.
gm_check:
 ldy #22
 lda ($06),y
 bmi @negative
 iny
 lda ($06),y
 ldy #19
 ora ($06),y
 beq @fit
 sec
 rts
@negative:
 iny
 lda ($06),y
 ldy #19
 and ($06),y
 cmp #255
 beq @fit
 sec
 rts
@fit:
 clc
 rts
; Subtract full signed product from 40-bit accumulator.
gm_sub:
 ldy #20
 sec
 lda ($06),y
 sbc $bfb4
 sta ($06),y
 iny
 lda ($06),y
 sbc $bfb5
 sta ($06),y
 iny
 lda ($06),y
 sbc $bfb6
 sta ($06),y
 iny
 lda ($06),y
 sbc $bfb7
 sta ($06),y
 lda $bfb7
 bmi @negative
 lda #0
 bra @extend
@negative:
 lda #255
@extend:
 sta $bfb0
 ldy #19
 lda ($06),y
 sbc $bfb0
 sta ($06),y
 rts
; count 0..33, packed XYZ words at 55, transformed in place.
gm_bulk:
 ldy #54
 lda ($06),y
 cmp #34
 bcs @bad
 tax
 beq @done
 ldy #55
@next:
 phx
 phy
 ldx #0
@load:
 jsr geo_copyword
 inx
 inx
 iny
 cpx #6
 bne @load
 jsr gm_apply
 bcc :+
 ply
 plx
 sec
 rts
:
 ply
 tya
 tax
 ldy #0
@store:
 jsr geo_copyword
 inx
 inx
 iny
 cpy #6
 bne @store
 txa
 tay
 plx
 dex
 bne @next
@done:
 clc
 rts
@bad:
 sec
 rts
; Near-plane classification for segment endpoints XYZ and second XYZ.
; near depth word at 48, result mask at 50: bit0 first inside, bit1 second.
; For crossing segments, intersection XYZ at scratch 14..19.
gm_clip:
 ldy #49
 lda ($06),y
 bpl :+
 jmp @bad
:
 dey
 ora ($06),y
 bne :+
 jmp @bad
:
 lda #0
 ldy #50
 sta ($06),y
 ldx #4
 jsr gm_inside
 bcc :+
 ldy #50
 lda #1
 sta ($06),y
:
 ldx #46
 jsr gm_inside
 bcc :+
 ldy #50
 lda ($06),y
 ora #2
 sta ($06),y
:
 ldy #50
 lda ($06),y
 cmp #1
 beq @cross
 cmp #2
 beq @cross
 clc
 rts
@cross:
 ; Normalize endpoint order in scratch offsets 20/21: outside, inside.
 ldx #0
 ldy #42
 cmp #2
 beq :+
 ldx #42
 ldy #0
:
 txa
 pha
 tya
 ldy #21
 sta ($06),y
 pla
 dey
 sta ($06),y
 ; numerator = near - outside.z, denominator = inside.z - outside.z.
 clc
 adc #4
 tay
 lda ($06),y
 sta $bfb0
 iny
 lda ($06),y
 sta $bfb1
 ldy #48
 lda ($06),y
 sec
 sbc $bfb0
 pha
 iny
 lda ($06),y
 sbc $bfb1
 ldy #23
 sta ($06),y
 pla
 dey
 sta ($06),y
 ldy #21
 lda ($06),y
 clc
 adc #4
 tay
 lda ($06),y
 sec
 sbc $bfb0
 pha
 iny
 lda ($06),y
 sbc $bfb1
 pha
 ; denominator stored at descriptor scratch 52/53.
 pla
 ldy #53
 sta ($06),y
 pla
 dey
 sta ($06),y
 ldx #0
 jsr gm_interpolate
 bcs @bad
 ldx #2
 jsr gm_interpolate
 bcs @bad
 ldx #18
 ldy #48
 jsr geo_copyword
 clc
 rts
@bad:
 sec
 rts
gm_inside:
 txa
 tay
 iny
 lda ($06),y
 bmi @out
 ldy #49
 cmp ($06),y
 bne @return
 txa
 tay
 lda ($06),y
 ldy #48
 cmp ($06),y
@return:
 rts
@out:
 clc
 rts

; X = component offset. Unsigned magnitude interpolation avoids signed
; 16-bit delta overflow even for endpoints at opposite coordinate limits.
gm_interpolate:
 phx
 txa
 ldy #20
 clc
 adc ($06),y
 tay
 lda ($06),y
 sta $bfb0
 iny
 lda ($06),y
 sta $bfb1
 txa
 ldy #21
 clc
 adc ($06),y
 tay
 lda ($06),y
 sec
 sbc $bfb0
 sta $bfb2
 iny
 lda ($06),y
 sbc $bfb1
 sta $bfb3
 ; Signed comparison uses overflow-corrected subtraction sign.
 bvc :+
 eor #$80
:
 bmi @negative
 lda #0
 bra @sign
@negative:
 lda #0
 sec
 sbc $bfb2
 sta $bfb2
 lda #0
 sbc $bfb3
 sta $bfb3
 lda #1
@sign:
 pha
 ldy #22
 lda ($06),y
 sta $bfb0
 iny
 lda ($06),y
 sta $bfb1
 lda #0
 jsr math_exec
 bcs @error
 lda $bfb4
 sta $bfb0
 lda $bfb5
 sta $bfb1
 lda $bfb6
 sta $bfb8
 lda $bfb7
 sta $bfb9
 ldy #52
 lda ($06),y
 sta $bfb2
 iny
 lda ($06),y
 sta $bfb3
 lda #6
 jsr math_exec
 bcs @error
 pla
 plx
 pha
 txa
 ldy #20
 clc
 adc ($06),y
 tay
 lda ($06),y
 sta $bfb0
 iny
 lda ($06),y
 sta $bfb1
 txa
 clc
 adc #14
 tay
 pla
 bne @subtract
 lda $bfb0
 clc
 adc $bfb4
 sta ($06),y
 iny
 lda $bfb1
 adc $bfb5
 sta ($06),y
 clc
 rts
@subtract:
 lda $bfb0
 sec
 sbc $bfb4
 sta ($06),y
 iny
 lda $bfb1
 sbc $bfb5
 sta ($06),y
 clc
 rts
@error:
 pla
 plx
 sec
 rts
