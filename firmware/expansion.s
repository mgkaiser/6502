.setcpu "65C02"
.segment "CODE"
; Reserved bank entry: carry set means not implemented.
sec
rts
.byte "MGK RESERVED BANK ", BANK_ID
