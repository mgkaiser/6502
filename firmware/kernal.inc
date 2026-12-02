; MGK KERNAL ABI v1 -- ca65 / 65C02
; Fixed ROM entry points. See KERNAL.md for contracts and limitations.
K_CLS       = $FFD0
K_COLOR     = $FFD3
K_LOCATE    = $FFD6
K_DEMO      = $FFD9
K_BANKCALL  = $FFDC
K_BANKTEST  = $FFDF
K_CATALOG   = $FFE2
K_SAVE      = $FFE5
K_LOAD      = $FFE8
K_RDKEY     = $FFEB
K_COUT      = $FFEE
K_STOPCHECK = $FFF1
K_DISKCMD   = $FFF4
K_NAME83    = $bC20
K_BUFFER    = $bC80
K_LENGTH    = $bC82
K_CWD       = $bC90
K_DELETE    = 0
K_MKDIR     = 1
K_CHDIR     = 2
K_RMDIR     = 3
K_ERR_FAT   = $E1
K_ERR_END   = $E2

K_BPEEK = $F000
K_BPOKE = $F003
K_BANK_VALUE = $0210
