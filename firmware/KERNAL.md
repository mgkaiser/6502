# MGK KERNAL API (ABI v1)

The fixed ROM jump table is the public assembly-language interface. Include
`firmware/kernal.inc` in ca65 programs. Existing entry addresses and parameter
meanings are reserved for compatibility; new services must not renumber them.
This is the current implementation, not a claim of Commodore binary compatibility.

## Calling conventions

Call with JSR unless noted. A, X, Y and flags are volatile unless explicitly
preserved below. Disk services restore the caller's ROM bank. Services are
synchronous and non-reentrant; do not call from an interrupt handler. Initialize
the console through normal firmware boot before using it. Use writable ordinary
RAM for file buffers, avoiding stack, firmware workspace, I/O and active code.
The banked window is switched to bank 2 during file transfers.

| Entry | Inputs | Outputs / preservation |
|---|---|---|
| FFD0 CLS | none | clears text map, homes cursor |
| FFD3 COLOR | A foreground, X background | fills text color maps |
| FFD6 LOCATE | A column 0–31, X row 0–29 | sets cursor; no bounds check |
| FFD9 DEMO | none | resets stack and jumps to bank 0; does not return |
| FFDC BANKCALL | A bank 0–6 | calls $8000 in selected bank, restores caller bank; callee A/X/Y/P returned; X is not an entry selector |
| FFDF BANKTEST | none | preserves A/X/Y/P; diagnostic results at $7C70–71 |
| FFE2 CATALOG | none | prints current directory; preserves X/Y/P, not A; errors printed, no machine-readable status |
| FFE5 SAVE | filename, buffer, length | disk result; preserves ZP $06–07 |
| FFE8 LOAD | filename, buffer, capacity | disk result; preserves ZP $06–07 |
| FFEB RDKEY | none | blocks, returns key in A; preserves X/Y; lowercase converted to uppercase, ESC to 3, backspace to $5F |
| FFEE COUT | A character | preserves A/X/Y/P; masks bit 7, CR advances row, LF ignored, $5F backspaces |
| FFF1 STOPCHECK | none | preserves A/X/Y; C set for Ctrl-C/ESC; consumes ordinary queued keys |
| FFF4 DISKCMD | A operation, filename | disk result; operations below |

## Disk parameter block

All multi-byte values are little-endian.

| Address | Meaning |
|---|---|
| $7C20–$7C2A | 11-byte uppercase space-padded name: 8 base + 3 extension, no dot separator |
| $7C80–$7C81 | buffer pointer, advanced by bytes transferred |
| $7C82–$7C83 | SAVE byte count or LOAD maximum capacity; remaining count on return (zero on success) |
| $7C90–$7C91 | current directory cluster, zero for root; firmware-owned, reset on boot |

SAVE creates a new file, never overwrites. LOAD rejects directories, zero-length
files and files exceeding capacity or 65535 bytes. Neither service checks that
the supplied buffer is safe. SAVE/LOAD transfer raw bytes, not necessarily BASIC.
On failure a partial transfer or allocated orphan cluster is possible; no
transactional guarantees. BASIC uses these same services for tokenized programs.

DISKCMD A=0 DELETE file; 1 MKDIR; 2 CHDIR; 3 RMDIR empty directory.
For CHDIR, use padded "." or ".." names for current/parent; root parent is root.
Single path component only. RMDIR rejects nonempty directories. DELETE rejects
directories. CATALOG, SAVE and LOAD use current directory. FORMAT is not provided.

SAVE, LOAD and DISKCMD return carry clear/A=0 on success, carry set/A error on
failure. $E1 is generic invalid FAT/operation; $E2 is directory end/not found.
Other values can be SD response/token errors. Error codes are not yet exhaustive.
Known issue: BASIC RMDIR rejection may be silent even though contents are protected.

## Example (ca65)

```asm
.include "kernal.inc"
    jsr K_CLS
    lda #'H'
    jsr K_COUT
    lda #13
    jsr K_COUT
    jsr K_RDKEY

    ldx #10
copyname:
    lda filename,x
    sta K_NAME83,x
    dex
    bpl copyname
    lda #<$1000
    sta K_BUFFER
    lda #>$1000
    sta K_BUFFER+1
    lda #<$0200
    sta K_LENGTH
    lda #>$0200
    sta K_LENGTH+1
    jsr K_SAVE
    bcs failed
    rts
failed:
    rts
filename: .byte "TEST    BIN"
```

## Reserved memory and future work

$0200–$020C contains console/bank scratch; $7C00–$7CFF is storage workspace;
$7D00–$7EFF is sector buffer; $7FF0–$7FFF is I/O. BASIC additionally owns its
zero page and program/variable memory. Do not overwrite active BASIC state when
calling from USR. The SD bank's $8000 jump table is internal, not a bank-independent
public ABI. FAT16 currently supports unpartitioned 512-byte sectors, one sector
per cluster, up to 65535 sectors. The browser card is volatile simulated RAM.

Planned but not implemented: OPEN/CLOSE/READ/WRITE streams, nonblocking key input,
public raw-sector wrappers, richer error codes, permanent BASIC token assignments
and saved-program format versioning. The double-newline wrap issue remains open:
BASIC and console track columns separately; deferred console wrap alone did not
resolve all cases. Do not infer that these planned features are available.

## Planned sprite animation API

SPRMOVE sprite,x1,y1,x2,y2,frames schedules autonomous linear motion at vertical blank; SPRBUSY(sprite) reports active movement; SPRSTOP sprite cancels. Duration is in video frames, not interpreter iterations. Design requires interrupt-safe VRAM register preservation and per-sprite state. Not implemented yet.

## Banked RAM
$7FFD is now an eight-bit selector. $80/$81 map two independent 16 KiB RAM banks at $8000–$BFFF. Fixed ROM remains mapped. $F000 BPEEK and $F003 BPOKE accept A=$80/$81, X=offset low, Y=offset high (0–63); BPEEK returns A and clobbers X, BPOKE takes value at $0210. Both restore the caller bank and preserve $06/$07 and interrupt flags. Call only with valid inputs; NMI handlers must not use these scratch locations. BASIC stays in bank 1 and uses these fixed-ROM services.
