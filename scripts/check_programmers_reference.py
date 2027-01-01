#!/usr/bin/env python3
"""Check coverage of the current MGK-1 reference and detect source drift.

Run --refresh-fingerprints only after auditing the source changes and updating
the guest contract. The fingerprint check is deliberately conservative; ROM
build IDs are not fingerprinted, but exported jump stubs and vectors are checked.
"""
import argparse
import hashlib
from pathlib import Path
import re
import sys

ROOT = Path(__file__).resolve().parents[1]
DOC = ROOT / "docs" / "PROGRAMMERS_REFERENCE.md"
SOURCES = (
    "6502_fpga.v",
    "6502_simulator.v",
    "ALU.v",
    "affine_blitter.v",
    "affine_scanout.v",
    "build_basic.py",
    "build_rom.py",
    "bus_arbiter.v",
    "common/sd_image.hpp",
    "cpu_65c02.v",
    "cpu_speed.v",
    "emulator/cpu.cpp",
    "emulator/cpu.hpp",
    "emulator/geometry.cpp",
    "emulator/machine.cpp",
    "emulator/machine.hpp",
    "emulator/main.cpp",
    "emulator/sd.cpp",
    "emulator/sd.hpp",
    "emulator/sdl.cpp",
    "emulator/status.hpp",
    "firmware/bankcall.s",
    "firmware/basic/extensions.s",
    "firmware/console.cfg",
    "firmware/console.s",
    "firmware/geometry.inc",
    "firmware/kernal.inc",
    "firmware/sd.s",
    "gdc.v",
    "geometry_accel.v",
    "geometry_bulk.v",
    "geometry_clip.v",
    "geometry_polygon.v",
    "geometry_project.v",
    "hvsync_generator.v",
    "irq_controller.v",
    "keyboard.v",
    "math_accel.v",
    "native/main.cpp",
    "native/sd_backing.hpp",
    "native/sdl.cpp",
    "ram.v",
    "reu.v",
    "rom.v",
    "sd_card_sim.v",
    "spi_controller.v",
    "timers.v",
    "video_chip.v",
    "video_chip_fpga.v",
    "viewport_clip.v",
    "viewport_edge.v",
    "vram.v",
    "vram_fpga.v",
)
TABLE_RANGE = re.compile(r"^\|\s*\$([0-9A-Fa-f]{2,4})(?:[–-]\$([0-9A-Fa-f]{2,4}))?\s*\|")
START = "<!-- audited-sources:start -->"
END = "<!-- audited-sources:end -->"


def section(doc, marker):
    return doc.split(f"<!-- {marker}:start -->", 1)[1].split(
        f"<!-- {marker}:end -->", 1)[0]


def check_map(body, first, last, check_size=False):
    expected = first
    rows = 0
    for line in body.splitlines():
        match = TABLE_RANGE.match(line)
        if not match:
            continue
        lo = int(match[1], 16)
        hi = int(match[2] or match[1], 16)
        if lo != expected or hi < lo or hi > last:
            raise ValueError(f"Map missing/overlapping address ${expected:04X}: {line}")
        if check_size:
            size = int(line.split("|")[2].strip().replace(",", ""))
            if size != hi - lo + 1:
                raise ValueError(f"Incorrect byte count: {line}")
        expected = hi + 1
        rows += 1
    if expected != last + 1:
        raise ValueError(f"Map ends at ${expected-1:04X}, expected ${last:04X}")
    return rows


def check_kernal(doc):
    # Only actual jump-table symbols, not the RAM/IO constants in kernal.inc.
    addresses = set(range(0xF000, 0xF046, 3)) | set(range(0xFFD0, 0xFFF5, 3))
    inc = (ROOT / "firmware/kernal.inc").read_text()
    symbols = {name: int(value, 16) for name, value in
               re.findall(r"^\s*(K_\w+)\s*=\s*\$([0-9a-fA-F]{4})\b", inc, re.M)
               if int(value, 16) in addresses}
    entries = re.findall(r"^\|\s*\$([0-9A-Fa-f]{4})\s*\|\s*(K_\w+)\s*\|",
                         section(doc, "kernal-map"), re.M)
    observed = {name: int(value, 16) for value, name in entries}
    if observed != symbols or set(observed.values()) != addresses or len(entries) != len(addresses):
        raise ValueError("KERNAL table differs from firmware/kernal.inc or has duplicate/missing entries")
    rom = {int(addr, 16) + 0xC000: int(value, 16) for addr, value in
           re.findall(r"rom\[14'h([0-9A-Fa-f]+)\]\s*=\s*8'h([0-9A-Fa-f]+);",
                      (ROOT / "rom_init.vh").read_text())}
    for addr in sorted(addresses):
        if rom.get(addr) != 0x4C or addr+1 not in rom or addr+2 not in rom:
            raise ValueError(f"No complete absolute JMP at ${addr:04X} in committed ROM")
        target = rom[addr+1] | rom[addr+2] << 8
        if not 0xE000 <= target < 0xFFFA or target not in rom:
            raise ValueError(f"KERNAL entry ${addr:04X} targets invalid fixed ROM ${target:04X}")
    for addr in (0xFFFA, 0xFFFC, 0xFFFE):
        if addr not in rom or addr+1 not in rom:
            raise ValueError(f"Missing hardware vector at ${addr:04X}")
        target = rom[addr] | rom[addr+1] << 8
        if not 0xE000 <= target < 0xFFFA or target not in rom:
            raise ValueError(f"Hardware vector ${addr:04X} targets invalid fixed ROM ${target:04X}")
    return len(entries)



def check_basic_zp():
    # Verify the source-derived CHRGET/TXTPTR/RNDSEED layout against the
    # committed BASIC bank, including the actual startup copy destination.
    bank = bytearray([0xEA]) * 0x2000
    for offset, value in re.findall(r"extra_rom\[17'h([0-9A-Fa-f]+)\]\s*=\s*8'h([0-9A-Fa-f]+);",
                                    (ROOT / "rom_banks_init.vh").read_text()):
        pos = int(offset, 16)
        if pos < len(bank):
            bank[pos] = int(value, 16)
    chrget_seed = bytes.fromhex("E6 C3 D0 02 E6 C4 AD 60 EA C9 3A B0 0A C9 20 F0 EF 38 E9 30 38 E9 D0 60 80 4F C7 52")
    pos = bank.find(chrget_seed)
    if pos < 0:
        raise ValueError("BASIC CHRGET/TXTPTR/RNDSEED binary anchor changed; audit zero-page map")
    # LDX #28; LDA source-1,X; STA $BB,X; DEX; BNE loop
    source = pos + 0xC000 - 1
    copy = bytes([0xA2, 0x1C, 0xBD, source & 255, source >> 8,
                  0x95, 0xBB, 0xCA, 0xD0, 0xF8])
    if copy not in bank or bytes.fromhex("A9 00 85 11 A9 BB 85 12") not in bank:
        raise ValueError("BASIC startup zero-page copy or LINNUM anchor changed; audit zero-page map")


def fingerprint(path):
    data = (ROOT / path).read_bytes()
    # Git blob SHA-1, independent of Git executable or repository metadata.
    return hashlib.sha1(b"blob " + str(len(data)).encode() + b"\0" + data).hexdigest()


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--refresh-fingerprints", action="store_true",
                        help="record current source hashes AFTER reviewing and updating the reference")
    args = parser.parse_args()
    doc = DOC.read_text(encoding="utf-8")
    try:
        cpu = check_map(section(doc, "cpu-map"), 0, 0xFFFF, True)
        io = check_map(section(doc, "io-map"), 0xBF00, 0xBFFF)
        zp = check_map(section(doc, "zp-map"), 0, 0xFF)
        abi = check_kernal(doc)
        check_basic_zp()
        hashes = {path: fingerprint(path) for path in SOURCES}
        if args.refresh_fingerprints:
            lines = ["", "Audited implementation files (Git blob SHA-1; maintained by the checker):", "",
                     "| Source | Audited blob |", "|---|---|"]
            lines += [f"| `{p}` | `{h}` |" for p, h in hashes.items()]
            a, tail = doc.split(START, 1)
            _, b = tail.split(END, 1)
            DOC.write_text(a + START + "\n".join(lines) + "\n" + END + b, encoding="utf-8")
            print("Refreshed audited source fingerprints; commit the reference with the source changes.")
        else:
            audited = dict(re.findall(r"^\| `([^\x60]+)` \| `([0-9a-f]{40})` \|$",
                                      section(doc, "audited-sources"), re.M))
            changed = sorted(p for p in set(hashes) | set(audited) if hashes.get(p) != audited.get(p))
            if changed:
                raise ValueError("Reference audit required for: " + ", ".join(changed)
                                 + "\nReview guest-visible changes and update docs/PROGRAMMERS_REFERENCE.md; "
                                   "then run python3 scripts/check_programmers_reference.py --refresh-fingerprints.")
        print(f"Programmer reference PASS: 64 KiB CPU map ({cpu} rows), 256 I/O bytes ({io} rows), "
              f"256 zero-page bytes ({zp} rows), {abi} KERNAL stubs, 3 vectors, BASIC ZP binary anchors, {len(hashes)} audited sources")
        return 0
    except (ValueError, IndexError, OSError) as exc:
        print(f"Programmer reference FAIL: {exc}", file=sys.stderr)
        return 1


if __name__ == "__main__":
    sys.exit(main())
