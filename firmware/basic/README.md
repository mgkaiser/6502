# MGK BASIC extensions
CLS clears character map and homes cursor. COLOR fg,bg sets the entire text screen's palette indices (0–255). LOCATE x,y uses zero-based columns 0–31 and rows 0–29. VPOKE address,value and VPEEK(address) access 18-bit VRAM (0–262143). DEMO exits BASIC to the standalone demo; reset returns to BASIC and the RAM program is not preserved. No graphics mode changes are implicit.
Bank 0 demo/font, bank 1 BASIC, bank 2 storage, bank 3 graphics, bank 4 monitor, bank 5 sound, bank 6 expansion. Reserved banks contain a carry-set RTS stub at $8000. Fixed ROM contains console and a preliminary non-reentrant bank-call routine; future libraries must define their ABI before use.

## Disk commands

`CATALOG`, `SAVE "TEST.BAS"`, `LOAD "TEST.BAS"`, `DELETE "TEST.BAS"`, `MKDIR "GAMES"`, `CHDIR "GAMES"`, `CHDIR ".."`, `RMDIR "GAMES"` operate on the current FAT16 directory. Names are single 8.3 components (letters and digits); SAVE refuses overwrite, RMDIR refuses nonempty directories. FORMAT is not implemented. Tokenized files are not yet guaranteed compatible across firmware revisions.

See [KERNAL API](../KERNAL.md) and [assembler include](../kernal.inc) for the fixed ROM interface used by BASIC and assembly programs.

`GET$` returns one raw queued character or an empty string without waiting. No parentheses. BREAK checks the FIFO head without discarding ordinary keys; a queued ordinary key ahead of Escape or Ctrl-C must be consumed first. New expression tokens append to the locked table and dispatch before legacy unary functions.

## Preloaded tests
The volatile simulator SD card starts with TESTS containing seven tokenized BASIC programs. CHDIR "TESTS", CATALOG, LOAD "KEYBOARD.BAS", RUN. Sources are in tests/basic; build_sd_tests.py regenerates sd_tests_init.vh from tokens.lock. DISK.BAS creates and removes TEMP; use a fresh card or remove a leftover TEMP before rerunning. The FPGA uses a physical SD card and is not preloaded.

Banked RAM: `BPOKE 0,123,42` writes offset 123 of RAM bank 0; `PRINT BPEEK(0,123)` reads it. Bank 0 or 1, offset 0–16383. BASIC program memory is unchanged. Do not POKE the bank selector from BASIC. BANK.BAS tests both banks.
