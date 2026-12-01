; Fixed ROM trampoline. A=bank, X=entry index (currently zero).
; Preserve callee A, X, Y and status, restore caller bank from stack.
bankcall:
        sta $020b
        lda $7ffd
        pha
        lda $020b
        sta $7ffd
        jsr $8000
        php
        pha
        phx
        tsx
        lda $0104,x
        sta $7ffd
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
; Return the input numeric argument unchanged; result at $7c70.
banktest:
        php
        pha
        phx
        phy
        lda #2
        ldx #0
        jsr bankcall
        sta $7c70
        bcc @status
        lda #$ff
        sta $7c70
@status:
        lda $7ffd
        sta $7c71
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
        lda $7ffd
        pha
        lda #2
        sta $7ffd
        jsr $8009
        bcs @mount_error
        jsr $8018
        bcs @read_error
        stz $7c72
@next:
        jsr $801b
        bcs @end
        lda #1
        sta $7c72
        ldx #0
@name:
        lda $7c30,x
        jsr cout
        inx
        cpx #8
        bne @name
        lda #'.'
        jsr cout
@ext:
        lda $7c30,x
        jsr cout
        inx
        cpx #11
        bne @ext
        lda $7c3b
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
        lda $7c72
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
        sta $7ffd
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
 sta $7c8c
 lda $06
 pha
 lda $07
 pha
 lda $7ffd
 pha
 lda #2
 sta $7ffd
 lda $7c8c
 bne @load
 jsr $8036
 bra @return
@load:
 jsr $8039
@return:
 sta $7c8d
 php
 pla
 tax
 pla
 sta $7ffd
 pla
 sta $07
 pla
 sta $06
 phx
 plp
 lda $7c8d
 rts

disk_fixed:
 pha
 lda $7ffd
 pha
 lda #2
 sta $7ffd
 tsx
 lda $0102,x
 jsr $803c
 sta $7c8d
 php
 pla
 tax
 pla
 sta $7ffd
 pla
 phx
 plp
 lda $7c8d
 rts
