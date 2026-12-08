.setcpu "65C02"
.macpack longbranch
.segment "CODE"
start:
 lda #$40
 sta $bfff
 stz $bf00
 stz $bf01
 lda #1
 sta $bf02
 stz $bf15
 stz $bf16
 stz $bf17
 stz $bf18
 stz $bff5
 lda #1
 sta $bf3e
 jsr clear
 lda #2
 sta $bf3e
 jsr clear
 lda #2
 sta page
 lda #2
 sta $bf40
loop:
 tsx
 stx frame_sp
 lda count
 sta sample_count
 lda cached
 sta sample_mode
 stz $bfe8
 jsr scene
 ldx #0
 jsr profile_stamp
 lda #<scene_list
 sta $bfc2
 lda #>scene_list
 sta $bfc3
 stz $bfc9
 stz $bfc4
 stz $bfc5
 stz $bfc6
 lda list_len
 sta $bfc7
 lda list_len+1
 sta $bfc8
 lda #$80
 sta $bfc1
 jsr $f018
 jcs exit
 ldx #4
 jsr profile_stamp
 stz $bf37
 stz $bf38
 stz $bf39
 lda list_len
 sta $bf3a
 lda list_len+1
 sta $bf3b
 stz $bf3f
 lda #25
 sta $bf36
 ; GDC now runs concurrently with CPU input processing.
 stz quit
 jsr poll_key
render_poll:
 jsr poll_key
 jsr $f024
 jcs exit
 and #1
 bne render_poll
render_ready:
 ldx #8
 jsr profile_stamp
 lda quit
 jne exit
 lda page
 ora #$80
 sta $bfff
waitflip:
 lda $bfff
 bmi waitflip
 ldx #12
 jsr profile_stamp
 ldx #17
@save_profile:
 lda profile_work,x
 sta profile_last,x
 dex
 bpl @save_profile
 lda #1
 sta profile_valid
 jmp advance
poll_key:
 lda $bff9
 and #1
 jeq input_done
 lda $bff8
 sta keycode
 cmp #27
 jeq request_quit
 and #$df
 cmp #'Q'
 jeq request_quit
 cmp #'R'
 jeq reset_speed
 cmp #'B'
 jeq toggle_bench
 cmp #'G'
 jeq toggle_cached
 ; Recover original punctuation key.
 bra key_other
request_quit:
 lda #1
 sta quit
 rts
reset_speed:
 lda #2
 sta speed
 stz paused
 jmp input_done
key_other:
 lda keycode
 cmp #'1'
 jcc rotation_key
 cmp #'5'
 jcs rotation_key
 sec
 sbc #'0'
 cmp $bf40
 jeq input_done
 sta $bf40
 rts
rotation_key:
 cmp #'['
 jeq fewer
 cmp #']'
 jeq more
 cmp #'+'
 jeq faster
 cmp #'='
 jeq faster
 cmp #'-'
 jeq slower
 cmp #'0'
 jne input_done
 lda paused
 eor #1
 sta paused
 jmp input_done
faster:
 lda speed
 cmp #16
 jcs input_done
 inc speed
 jmp input_done
slower:
 lda speed
 cmp #1
 jeq input_done
 dec speed
input_done:
 rts
advance:
 inc presented
 bne :+
 inc presented+1
:
 jsr benchmark_step
 lda page
 eor #3
 sta page
 lda paused
 bne next_frame
 clc
 lda angle
 adc speed
 sta angle
next_frame:
 jmp loop
exit:
 lda #1
 sta $bf41
 jsr exit_display
 jmp report
exit_display:
 lda #1
 sta $bf40
 lda #$40
 sta $bfff
 lda #1
 sta $bff5
 rts
clear:
 stz $bf3b
 stz $bf3c
 stz $bf3d
 stz $bf3f
 lda #49
 sta $bf36
 jmp $f021
math_fail:
 ldx frame_sp
 txs
 jsr exit_display
 lda #'!'
 jsr $ffee
 lda #13
 jmp $ffee
frame_sp: .byte 0
page: .byte 0
angle: .byte 0
speed: .byte 2
paused: .byte 0
keycode: .byte 0
quit: .byte 0
vx: .res 8,0
vy: .res 8,0
vz: .res 8,0
record: .res 64,0
desc: .res 55,0
vertex: .byte 0
depthlo: .byte 0
geometry:
 lda object_angle
 sta desc+6
 asl a
 sta desc+7
 stz desc+8
 lda #24
 sta desc+9
 ldx #<desc
 ldy #>desc
 jsr $f036
 jcs math_fail
 stz vertex
@vertex:
 stz desc
 stz desc+2
 stz desc+4
 ldx vertex
 txa
 and #1
 beq :+
 lda #1
 bra :++
:
 lda #$ff
:
 sta desc+1
 txa
 and #2
 beq :+
 lda #1
 bra :++
:
 lda #$ff
:
 sta desc+3
 txa
 and #4
 beq :+
 lda #1
 bra :++
:
 lda #$ff
:
 sta desc+5
 ldx #<desc
 ldy #>desc
 jsr $f039
 jcs math_fail
 ; Depth for existing face culling: signed Q5 from Q8.8.
 lda desc+4
 sta depthlo
 lda desc+5
 ldy #3
@shift:
 cmp #$80
 ror a
 ror depthlo
 dey
 bne @shift
 ldx vertex
 lda depthlo
 sta vz,x
 clc
 lda desc+5
 adc #5
 sta desc+5
 ldx #<desc
 ldy #>desc
 jsr $f033
 jcs math_fail
 ldx vertex
 lda desc+10
 clc
 adc center_x
 sta vx,x
 lda desc+12
 clc
 adc center_y
 sta vy,x
 inc vertex
 lda vertex
 cmp #8
 jeq geometry_done
 jmp @vertex
geometry_done:
 ldx #8
@copy:
 lda clear_record,x
 sta record,x
 dex
 bpl @copy
 lda page
 sta record+8
 ldy #9
 ; Face 0: outward normal depth from opposite vertex difference.
 lda vz+0
 sec
 sbc vz+4
 cmp #$80
 bcc skip0
 cmp #244
 bcs skip0
 lda #5
 sta record,y
 iny
 lda #4
 sta record,y
 iny
 lda #0
 sta record,y
 iny
 lda #0
 sta record,y
 iny
 lda #0
 sta record,y
 iny
 lda #40
 sta record,y
 iny
 lda #0
 sta record,y
 iny
 lda #0
 sta record,y
 iny
 lda page
 sta record,y
 iny
 lda vx+0
 sta record,y
 iny
 lda vy+0
 sta record,y
 iny
 lda vx+2
 sta record,y
 iny
 lda vy+2
 sta record,y
 iny
 lda vx+3
 sta record,y
 iny
 lda vy+3
 sta record,y
 iny
 lda vx+1
 sta record,y
 iny
 lda vy+1
 sta record,y
 iny
skip0:
 ; Face 1: outward normal depth from opposite vertex difference.
 lda vz+4
 sec
 sbc vz+0
 cmp #$80
 bcc skip1
 cmp #244
 bcs skip1
 lda #5
 sta record,y
 iny
 lda #4
 sta record,y
 iny
 lda #0
 sta record,y
 iny
 lda #0
 sta record,y
 iny
 lda #0
 sta record,y
 iny
 lda #70
 sta record,y
 iny
 lda #0
 sta record,y
 iny
 lda #0
 sta record,y
 iny
 lda page
 sta record,y
 iny
 lda vx+4
 sta record,y
 iny
 lda vy+4
 sta record,y
 iny
 lda vx+5
 sta record,y
 iny
 lda vy+5
 sta record,y
 iny
 lda vx+7
 sta record,y
 iny
 lda vy+7
 sta record,y
 iny
 lda vx+6
 sta record,y
 iny
 lda vy+6
 sta record,y
 iny
skip1:
 ; Face 2: outward normal depth from opposite vertex difference.
 lda vz+0
 sec
 sbc vz+2
 cmp #$80
 bcc skip2
 cmp #244
 bcs skip2
 lda #5
 sta record,y
 iny
 lda #4
 sta record,y
 iny
 lda #0
 sta record,y
 iny
 lda #0
 sta record,y
 iny
 lda #0
 sta record,y
 iny
 lda #100
 sta record,y
 iny
 lda #0
 sta record,y
 iny
 lda #0
 sta record,y
 iny
 lda page
 sta record,y
 iny
 lda vx+0
 sta record,y
 iny
 lda vy+0
 sta record,y
 iny
 lda vx+1
 sta record,y
 iny
 lda vy+1
 sta record,y
 iny
 lda vx+5
 sta record,y
 iny
 lda vy+5
 sta record,y
 iny
 lda vx+4
 sta record,y
 iny
 lda vy+4
 sta record,y
 iny
skip2:
 ; Face 3: outward normal depth from opposite vertex difference.
 lda vz+2
 sec
 sbc vz+0
 cmp #$80
 bcc skip3
 cmp #244
 bcs skip3
 lda #5
 sta record,y
 iny
 lda #4
 sta record,y
 iny
 lda #0
 sta record,y
 iny
 lda #0
 sta record,y
 iny
 lda #0
 sta record,y
 iny
 lda #130
 sta record,y
 iny
 lda #0
 sta record,y
 iny
 lda #0
 sta record,y
 iny
 lda page
 sta record,y
 iny
 lda vx+2
 sta record,y
 iny
 lda vy+2
 sta record,y
 iny
 lda vx+6
 sta record,y
 iny
 lda vy+6
 sta record,y
 iny
 lda vx+7
 sta record,y
 iny
 lda vy+7
 sta record,y
 iny
 lda vx+3
 sta record,y
 iny
 lda vy+3
 sta record,y
 iny
skip3:
 ; Face 4: outward normal depth from opposite vertex difference.
 lda vz+0
 sec
 sbc vz+1
 cmp #$80
 bcc skip4
 cmp #244
 bcs skip4
 lda #5
 sta record,y
 iny
 lda #4
 sta record,y
 iny
 lda #0
 sta record,y
 iny
 lda #0
 sta record,y
 iny
 lda #0
 sta record,y
 iny
 lda #160
 sta record,y
 iny
 lda #0
 sta record,y
 iny
 lda #0
 sta record,y
 iny
 lda page
 sta record,y
 iny
 lda vx+0
 sta record,y
 iny
 lda vy+0
 sta record,y
 iny
 lda vx+4
 sta record,y
 iny
 lda vy+4
 sta record,y
 iny
 lda vx+6
 sta record,y
 iny
 lda vy+6
 sta record,y
 iny
 lda vx+2
 sta record,y
 iny
 lda vy+2
 sta record,y
 iny
skip4:
 ; Face 5: outward normal depth from opposite vertex difference.
 lda vz+1
 sec
 sbc vz+0
 cmp #$80
 bcc skip5
 cmp #244
 bcs skip5
 lda #5
 sta record,y
 iny
 lda #4
 sta record,y
 iny
 lda #0
 sta record,y
 iny
 lda #0
 sta record,y
 iny
 lda #0
 sta record,y
 iny
 lda #190
 sta record,y
 iny
 lda #0
 sta record,y
 iny
 lda #0
 sta record,y
 iny
 lda page
 sta record,y
 iny
 lda vx+1
 sta record,y
 iny
 lda vy+1
 sta record,y
 iny
 lda vx+3
 sta record,y
 iny
 lda vy+3
 sta record,y
 iny
 lda vx+7
 sta record,y
 iny
 lda vy+7
 sta record,y
 iny
 lda vx+5
 sta record,y
 iny
 lda vy+5
 sta record,y
 iny
skip5:
 lda #255
 sta record,y
 rts
clear_record: .byte 2,70,62,186,178,0,0,0,0

; Scene list: one full-screen clear, followed by independent cube faces.
scene:
 lda #<scene_list
 sta append+1
 lda #>scene_list
 sta append+2
 stz list_len
 stz list_len+1
 ldx #0
@clear:
 lda scene_clear,x
 jsr emit
 inx
 cpx #8
 bne @clear
 lda page
 jsr emit
 stz object
@object:
 ldx object
 lda centers_x,x
 sta center_x
 lda centers_y,x
 sta center_y
 lda object
 asl a
 asl a
 asl a
 clc
 adc angle
 sta object_angle
 lda cached
 beq @live
 ; Cached mode uses a fixed, offline-projected three-face cube.
 jsr cached_geometry
 bra @copy
@live:
 jsr geometry
@copy:
 ldx #9
@byte:
 lda record,x
 cmp #255
 bne @emit
 ; FF is a terminator only at record boundaries.
 txa
 sec
 sbc #9
@mod:
 cmp #17
 bcc @check
 sbc #17
 bra @mod
@check:
 cmp #0
 beq @next
 lda record,x
@emit:
 jsr emit
 inx
 cpx #64
 bcc @byte
@next:
 inc object
 lda object
 cmp count
 bcc @object
 lda #255
 jmp emit
emit:
append:
 sta scene_list
 inc append+1
 bne :+
 inc append+2
:
 inc list_len
 bne :+
 inc list_len+1
:
 rts
cached_geometry:
 ldx #0
@vertex:
 lda cached_x,x
 clc
 adc center_x
 sta vx,x
 lda cached_y,x
 clc
 adc center_y
 sta vy,x
 inx
 cpx #8
 bne @vertex
 ldx #0
@depth:
 lda cached_z,x
 sta vz,x
 inx
 cpx #8
 bne @depth
 jmp geometry_done
fewer:
 lda count
 cmp #1
 beq :+
 dec count
:
 rts
more:
 lda count
 cmp #32
 bcs :+
 inc count
:
 rts
toggle_cached:
 lda cached
 eor #1
 sta cached
 rts
toggle_bench:
 lda automatic
 eor #1
 sta automatic
 stz sample
 stz presented
 stz presented+1
 lda #1
 sta count
 sta $bf40
 lda #2
 sta $bf40
 rts
benchmark_step:
 lda automatic
 beq @done
 inc sample
 lda sample
 cmp #30
 bne @done
 stz sample
 sta $bf41
 lda $bf46
 ora $bf47
 ora $bf48
 ora $bf49
 bne @stop
 lda count
 cmp #32
 bcs @stop
 inc count
 lda #2
 sta $bf40
 rts
@stop:
 stz automatic
@done:
 rts
report:
 lda #'N'
 jsr $ffee
 lda count
 jsr hexbyte
 lda #' '
 jsr $ffee
 lda #'F'
 jsr $ffee
 lda presented+1
 jsr hexbyte
 lda presented
 jsr hexbyte
 lda #' '
 jsr $ffee
 lda #'M'
 jsr $ffee
 ldx #3
@miss:
 lda $bf46,x
 jsr hexbyte
 dex
 bpl @miss
 lda #13
 jsr $ffee
 jmp profile_report
hexbyte:
 pha
 lsr a
 lsr a
 lsr a
 lsr a
 jsr nibble
 pla
 and #15
nibble:
 cmp #10
 bcc :+
 adc #6
:
 clc
 adc #'0'
 jmp $ffee
 ; Capture elapsed system cycles since frame start; subtract prior
 ; boundary in report to obtain each stage duration.
profile_stamp:
 lda #1
 sta $bfe8
 ldy #0
@copy:
 lda $bfe8,y
 sta profile_work,x
 inx
 iny
 cpy #4
 bne @copy
 rts
profile_report:
 lda profile_valid
 beq @done
 lda #'P'
 jsr $ffee
 lda profile_last+16
 jsr hexbyte
 lda profile_last+17
 jsr hexbyte
 lda #13
 jsr $ffee
 stz profile_index
@stage:
 ldx profile_index
 lda profile_labels,x
 jsr $ffee
 lda profile_index
 asl a
 asl a
 tax
 ldy #0
 sec
@subtract:
 lda profile_last,x
 sbc profile_prev,y
 sta profile_delta,y
 lda profile_last,x
 sta profile_prev,y
 inx
 iny
 php
 cpy #4
 beq @last
 plp
 bra @subtract
@last:
 plp
@print:
 ldx #3
@hex:
 lda profile_delta,x
 jsr hexbyte
 dex
 bpl @hex
 lda #13
 jsr $ffee
 inc profile_index
 lda profile_index
 cmp #4
 bne @stage
@done:
 rts
profile_labels: .byte "GDRW"
profile_index: .byte 0
profile_prev: .res 4,0
profile_delta: .res 4,0
profile_valid: .byte 0
profile_last: .res 18,0
profile_work: .res 16,0
sample_count: .byte 0
sample_mode: .byte 0
count: .byte 1
object: .byte 0
object_angle: .byte 0
center_x: .byte 0
center_y: .byte 0
cached: .byte 0
automatic: .byte 0
sample: .byte 0
presented: .word 0
list_len: .word 0
scene_clear: .byte 2,0,0,255,239,0,0,0
centers_x: .byte 16,48,80,112,144,176,208,240,16,48,80,112,144,176,208,240,16,48,80,112,144,176,208,240,16,48,80,112,144,176,208,240
centers_y: .byte 30,30,30,30,30,30,30,30,90,90,90,90,90,90,90,90,150,150,150,150,150,150,150,150,210,210,210,210,210,210,210,210
cached_x: .byte 251,5,251,5,248,2,248,2
cached_y: .byte 251,251,5,5,248,248,2,2
cached_z: .byte 224,240,240,0,0,16,16,32
scene_list: .res 1642,0
