; Fixed ROM trampoline. A=bank, X=entry index (currently zero).
; Preserve callee A, X, Y and status, restore caller bank from stack.
bankcall:
        sta $020b
        lda $bffd
        pha
        lda $020b
        sta $bffd
        jsr $c000
        php
        pha
        phx
        tsx
        lda $0104,x
        sta $bffd
        plx
        pla
        plp
        ; Remove saved bank without changing returned registers or flags.
        ; Use a fixed scratch byte for A and preserve status.
        sta $020b
        php
        pla
        sta $020c
        pla
        lda $020c
        pha
        lda $020b
        plp
        rts

; USR diagnostic: preserve BASIC FAC and all caller registers/status.
; Return the input numeric argument unchanged; result at $bc70.
banktest:
        php
        pha
        phx
        phy
        lda #2
        ldx #0
        jsr bankcall
        sta $bc70
        bcc @status
        lda #$ff
        sta $bc70
@status:
        lda $bffd
        sta $bc71
        ply
        plx
        pla
        plp
        rts

; CATALOG fixed-ROM service. No interpreter zero page used.
catalog:
        php
        phx
        phy
        lda $bffd
        pha
        lda #2
        sta $bffd
        jsr $c009
        bcs @mount_error
        jsr $c018
        bcs @read_error
        stz $bc72
@next:
        jsr $c01b
        bcs @end
        lda #1
        sta $bc72
        ldx #0
@name:
        lda $bc30,x
        jsr cout
        inx
        cpx #8
        bne @name
        lda #'.'
        jsr cout
@ext:
        lda $bc30,x
        jsr cout
        inx
        cpx #11
        bne @ext
        lda $bc3b
        and #$10
        beq :+
        lda #'/'
        jsr cout
:
        lda #13
        jsr cout
        bra @next
@end:
        cmp #$e2
        bne @read_error
        lda $bc72
        bne @return
        ldx #0
@empty:
        lda catalog_empty,x
        beq @return
        jsr cout
        inx
        bra @empty
@mount_error:
        ldx #0
@mount_msg:
        lda catalog_mount_error,x
        beq @return
        jsr cout
        inx
        bra @mount_msg
@read_error:
        ldx #0
@read_msg:
        lda catalog_read_error,x
        beq @return
        jsr cout
        inx
        bra @read_msg
@return:
        pla
        sta $bffd
        ply
        plx
        plp
        rts
catalog_empty: .byte "EMPTY DIRECTORY",13,0
catalog_mount_error: .byte "SD/FAT16 MOUNT ERROR",13,0
catalog_read_error: .byte "DIRECTORY READ ERROR",13,0

file_save_fixed:
 lda #0
 bra file_fixed
file_load_fixed:
 lda #1
file_fixed:
 sta $bc8c
 lda $06
 pha
 lda $07
 pha
 lda $bffd
 pha
 lda #2
 sta $bffd
 lda $bc8c
 bne @load
 jsr $c036
 bra @return
@load:
 jsr $c039
@return:
 sta $bc8d
 php
 pla
 tax
 pla
 sta $bffd
 pla
 sta $07
 pla
 sta $06
 phx
 plp
 lda $bc8d
 rts

disk_fixed:
 pha
 lda $bffd
 pha
 lda #2
 sta $bffd
 tsx
 lda $0102,x
 jsr $c03c
 sta $bc8d
 php
 pla
 tax
 pla
 sta $bffd
 pla
 phx
 plp
 lda $bc8d
 rts
