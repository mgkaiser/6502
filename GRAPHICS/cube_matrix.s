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
 jsr geometry
 lda #<record
 sta $bfc2
 lda #>record
 sta $bfc3
 stz $bfc9
 stz $bfc4
 stz $bfc5
 stz $bfc6
 lda #128
 sta $bfc7
 stz $bfc8
 lda #$80
 sta $bfc1
 jsr $f018
 jcs exit
 stz $bf37
 stz $bf38
 stz $bf39
 lda #128
 sta $bf3a
 stz $bf3b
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
 lda quit
 jne exit
 lda page
 ora #$80
 sta $bfff
waitflip:
 lda $bfff
 bmi waitflip
 jmp advance
poll_key:
 lda $bff9
 and #1
 jeq input_done
 lda $bff8
 sta keycode
 cmp #27
 beq request_quit
 and #$df
 cmp #'Q'
 beq request_quit
 cmp #'R'
 jeq reset_speed
 cmp #'A'
 jeq move_left
 cmp #'D'
 jeq move_right
 cmp #'W'
 jeq move_up
 cmp #'S'
 jeq move_down
 cmp #'Z'
 jeq shrink
 cmp #'X'
 jeq grow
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
 stz position
 stz position+1
 stz position+2
 stz position+3
 lda #0
 sta scale
 lda #1
 sta scale+1
 jmp input_done
key_other:
 lda keycode
 cmp #'1'
 bcc rotation_key
 cmp #'5'
 bcs rotation_key
 sec
 sbc #'0'
 cmp $bf40
 beq input_done
 sta $bf40
 rts
rotation_key:
 cmp #'+'
 beq faster
 cmp #'='
 beq faster
 cmp #'-'
 beq slower
 cmp #'0'
 bne input_done
 lda paused
 eor #1
 sta paused
 bra input_done
faster:
 lda speed
 cmp #16
 bcs input_done
 inc speed
 bra input_done
slower:
 lda speed
 cmp #1
 beq input_done
 dec speed
input_done:
 rts
move_left:
 lda position+1
 cmp #$fe
 beq input_done
 dec position+1
 rts
move_right:
 lda position+1
 cmp #2
 beq input_done
 inc position+1
 rts
move_up:
 lda position+3
 cmp #$fe
 beq input_done
 dec position+3
 rts
move_down:
 lda position+3
 cmp #2
 beq input_done
 inc position+3
 rts
shrink:
 lda scale+1
 bne :+
 lda scale
 cmp #64
 beq input_done
:
 lda scale
 sec
 sbc #64
 sta scale
 lda scale+1
 sbc #0
 sta scale+1
 rts
grow:
 lda scale+1
 cmp #2
 beq input_done
 lda scale
 clc
 adc #64
 sta scale
 lda scale+1
 adc #0
 sta scale+1
 rts
advance:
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
record: .res 128,0
desc: .res 55,0
vertex: .byte 0
depthlo: .byte 0
position: .word 0,0,$0500
scale: .word $0100
component: .byte 0
; Uniform signed Q8.8 scale before rotation.
scale_vertex:
 stz component
@next:
 ldx component
 lda desc,x
 sta $bfb0
 lda desc+1,x
 sta $bfb1
 lda scale
 sta $bfb2
 lda scale+1
 sta $bfb3
 lda #1
 jsr $f02a
 bcs @bad
 lda $bfb6
 bmi @negative
 lda $bfb7
 bne @bad
 bra @store
@negative:
 lda $bfb7
 cmp #255
 bne @bad
@store:
 ldx component
 lda $bfb5
 sta desc,x
 lda $bfb6
 sta desc+1,x
 inc component
 inc component
 lda component
 cmp #6
 bne @next
 clc
 rts
@bad:
 sec
 rts
; Signed Q8.8 translation after rotation, reject signed overflow.
translate_vertex:
 ldx #0
@next:
 clc
 lda desc,x
 adc position,x
 sta desc,x
 lda desc+1,x
 adc position+1,x
 bvs @bad
 sta desc+1,x
 inx
 inx
 cpx #6
 bne @next
 clc
 rts
@bad:
 sec
 rts
geometry:
 lda angle
 sta desc+6
 asl a
 sta desc+7
 stz desc+8
 lda #100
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
 jsr scale_vertex
 jcs math_fail
 ldx #<desc
 ldy #>desc
 jsr $f039
 jcs math_fail
 jsr translate_vertex
 jcs math_fail
 ldx vertex
 lda offsets,x
 tax
 ldy #0
@save:
 lda desc,y
 sta camera,x
 inx
 iny
 cpy #6
 bne @save
 inc vertex
 lda vertex
 cmp #8
 jne @vertex
 ldx #8
@copy:
 lda clear_record,x
 sta record,x
 dex
 bpl @copy
 lda page
 sta record+8
 lda #9
 sta cursor
 jsr sort_faces
 stz order_index
@face:
 ldx order_index
 lda face_order,x
 sta face
 jsr clip_face
 jcs math_fail
 lda clipped_count
 cmp #3
 bcc @next
 jsr project_face
 jcs math_fail
 jsr winding
 bcs @next
 jsr emit_face
@next:
 inc order_index
 lda order_index
 cmp #6
 bne @face
 ldx cursor
 lda #255
 sta record,x
 rts
; Stable descending sum of four signed camera-space Z values.
; All cube faces have four vertices, so sum orders their mean depths.
sort_faces:
 stz face
@face:
 stz sum
 stz sum+1
 stz sum+2
 lda face
 asl a
 asl a
 sta facebase
 stz edge
@vertex:
 lda facebase
 clc
 adc edge
 tax
 lda faces,x
 tax
 lda offsets,x
 tax
 clc
 lda sum
 adc camera+4,x
 sta sum
 lda sum+1
 adc camera+5,x
 sta sum+1
 lda camera+5,x
 bmi @neg
 lda #0
 bra @extend
@neg:
 lda #255
@extend:
 adc sum+2
 sta sum+2
 inc edge
 lda edge
 cmp #4
 bne @vertex
 ldx face
 txa
 sta face_order,x
 lda sum
 sta sort_lo,x
 lda sum+1
 sta sort_mid,x
 lda sum+2
 eor #$80
 sta sort_hi,x
 inc face
 lda face
 cmp #6
 bne @face
 ; Stable bubble sort indices by signed 24-bit depth, farthest first.
 lda #5
 sta passes
@pass:
 stz edge
@pair:
 ldy edge
 ldx face_order,y
 stx left_face
 iny
 ldx face_order,y
 stx right_face
 ldy left_face
 lda sort_hi,y
 cmp sort_hi,x
 bne @compare
 lda sort_mid,y
 cmp sort_mid,x
 bne @compare
 lda sort_lo,y
 cmp sort_lo,x
@compare:
 bcs @keep
 ldy edge
 lda right_face
 sta face_order,y
 iny
 lda left_face
 sta face_order,y
@keep:
 inc edge
 lda edge
 cmp passes
 bcc @pair
 dec passes
 bne @pass
 rts
face_order: .res 6,0
sort_lo: .res 6,0
sort_mid: .res 6,0
sort_hi: .res 6,0
sum: .res 3,0
passes: .byte 0
left_face: .byte 0
right_face: .byte 0
order_index: .byte 0
; Convex quad Sutherland-Hodgman against z >= 1.0.
clip_face:
 stz clipped_count
 stz edge
 lda face
 asl a
 asl a
 sta facebase
@edge:
 lda edge
 clc
 adc facebase
 tax
 lda faces,x
 tax
 lda offsets,x
 tax
 ldy #0
@a:
 lda camera,x
 sta desc,y
 inx
 iny
 cpy #6
 bne @a
 lda edge
 inc a
 and #3
 clc
 adc facebase
 tax
 lda faces,x
 tax
 lda offsets,x
 tax
 ldy #42
@b:
 lda camera,x
 sta desc,y
 inx
 iny
 cpy #48
 bne @b
 stz desc+48
 lda #1
 sta desc+49
 ldx #<desc
 ldy #>desc
 jsr $f045
 bcs @error
 lda desc+50
 cmp #1
 beq @intersection
 cmp #2
 bne @endpoint
@intersection:
 ldy #14
 jsr append_vertex
@endpoint:
 lda desc+50
 and #2
 beq @advance
 ldy #42
 jsr append_vertex
@advance:
 inc edge
 lda edge
 cmp #4
 jne @edge
 clc
 rts
@error:
 sec
 rts
append_vertex:
 ldx clipped_count
 lda offsets,x
 tax
 lda #6
 sta remaining
@copy:
 lda desc,y
 sta clipped,x
 inx
 iny
 dec remaining
 bne @copy
 inc clipped_count
 rts
; Project clipped vertices. Reject offscreen faces rather than wrap.
project_face:
 stz pv
@vertex:
 ldx pv
 lda offsets,x
 tax
 ldy #0
@copy:
 lda clipped,x
 sta desc,y
 inx
 iny
 cpy #6
 bne @copy
 ldx #<desc
 ldy #>desc
 jsr $f033
 bcs @bad
 clc
 lda desc+10
 adc #128
 pha
 lda desc+11
 adc #0
 bne @off
 pla
 ldx pv
 sta px,x
 clc
 lda desc+12
 adc #120
 pha
 lda desc+13
 adc #0
 bne @off
 pla
 cmp #240
 jcs @reject
 sta py,x
 inc pv
 lda pv
 cmp clipped_count
 bne @vertex
 clc
 rts
@off:
 pla
@reject:
 stz clipped_count
 clc
 rts
@bad:
 sec
 rts
; Signed 24-bit shoelace area. Outward cube faces have negative
; screen winding when visible (camera looks along positive Z).
winding:
 stz area
 stz area+1
 stz area+2
 stz pv
 lda clipped_count
 cmp #3
 jcc @reject
@edge:
 ldx pv
 inx
 cpx clipped_count
 bcc :+
 ldx #0
:
 stx nextv
 ldy pv
 lda px,y
 sta $bfb0
 lda py,x
 sta $bfb2
 stz $bfb1
 stz $bfb3
 lda #0
 jsr $f02a
 jcs @reject
 clc
 lda area
 adc $bfb4
 sta area
 lda area+1
 adc $bfb5
 sta area+1
 lda area+2
 adc #0
 sta area+2
 ldx nextv
 ldy pv
 lda px,x
 sta $bfb0
 lda py,y
 sta $bfb2
 stz $bfb1
 stz $bfb3
 lda #0
 jsr $f02a
 jcs @reject
 sec
 lda area
 sbc $bfb4
 sta area
 lda area+1
 sbc $bfb5
 sta area+1
 lda area+2
 sbc #0
 sta area+2
 inc pv
 lda pv
 cmp clipped_count
 jne @edge
 lda area+2
 bmi @visible
@reject:
 sec
 rts
@visible:
 clc
 rts
emit_face:
 ldy cursor
 lda #5
 sta record,y
 iny
 lda clipped_count
 sta record,y
 iny
 lda #0
 sta record,y
 iny
 sta record,y
 iny
 sta record,y
 iny
 ldx face
 lda colors,x
 sta record,y
 iny
 lda #0
 sta record,y
 iny
 sta record,y
 iny
 lda page
 sta record,y
 iny
 ldx #0
@vertex:
 lda px,x
 sta record,y
 iny
 lda py,x
 sta record,y
 iny
 inx
 cpx clipped_count
 bne @vertex
 sty cursor
 rts
offsets: .byte 0,6,12,18,24,30,36,42
faces: .byte 0,2,3,1, 4,5,7,6, 0,1,5,4, 2,6,7,3, 0,4,6,2, 1,3,7,5
colors: .byte 40,70,100,130,160,190
camera: .res 48,0
clipped: .res 48,0
px: .res 8,0
py: .res 8,0
face: .byte 0
facebase: .byte 0
edge: .byte 0
clipped_count: .byte 0
remaining: .byte 0
cursor: .byte 0
pv: .byte 0
nextv: .byte 0
area: .res 3,0
clear_record: .byte 2,0,0,255,239,0,0,0,0
