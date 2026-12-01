# MGK BASIC BUILD 77.1

Checkpoint: f69f77af3382a667f0763e8122909acc07efac03
Source rollback: 986885989ecab6953903f0795600fdfc3c30f6bc
BASIC and RTL CI passed; user confirmed ordinary BASIC execution after rollback (exact interactive build number not reported).

All three ROM files are preserved byte-for-byte. Restore them together to the repository root. rom.hex alone does not contain the extra ROM banks.

32 KiB RAM, pre-disk-command BASIC, SD/FAT16 primitives present but not runtime verified.
