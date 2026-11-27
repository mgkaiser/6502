#!/usr/bin/env python3
"""Assemble program.asm into a 32 KB ROM image for ROM_sync ($8000-$FFFF).

Supported syntax: .org, .word, labels, and the 65C02 instruction modes
used by this sample. Output is a $readmemh file indexed from ROM offset 0.
"""
from pathlib import Path
import re

ROOT = Path(__file__).resolve().parent
SOURCE = ROOT / "program.asm"
OUTPUT = ROOT / "rom.hex"
ROM_BASE = 0x8000
ROM_SIZE = 0x8000
FILL = 0xEA

OPS = {
    ("LDA", "imm"): 0xA9,
    ("LDX", "imm"): 0xA2,
    ("STA", "abs"): 0x8D,
    ("TXA", "imp"): 0x8A,
    ("INX", "imp"): 0xE8,
    ("BNE", "rel"): 0xD0,
    ("BRA", "rel"): 0x80,
}
SIZES = {"imp": 1, "imm": 2, "abs": 3, "rel": 2}


def number(token, labels):
    token = token.strip()
    if token in labels:
        return labels[token]
    if token.startswith("$"):
        return int(token[1:], 16)
    if token.lower().startswith("0x"):
        return int(token, 16)
    return int(token, 10)


def parse_source():
    parsed = []
    labels = {}
    pc = ROM_BASE

    for line_no, raw in enumerate(SOURCE.read_text().splitlines(), 1):
        line = raw.split(";", 1)[0].strip()
        if not line:
            continue
        if line.endswith(":"):
            label = line[:-1].strip()
            if label in labels:
                raise ValueError("line {}: duplicate label {}".format(line_no, label))
            labels[label] = pc
            continue
        if line.lower().startswith(".org"):
            value = line[4:].strip()
            parsed.append((line_no, "org", value, pc))
            pc = number(value, labels)
            continue
        if line.lower().startswith(".word"):
            values = [part.strip() for part in line[5:].split(",")]
            parsed.append((line_no, "word", values, pc))
            pc += 2 * len(values)
            continue

        match = re.match(r"^([A-Za-z]+)(?:\\s+(.*))?$", line)
        if not match:
            raise ValueError("line {}: cannot parse {!r}".format(line_no, raw))
        mnemonic = match.group(1).upper()
        operand = (match.group(2) or "").strip()
        if not operand:
            mode = "imp"
        elif operand.startswith("#"):
            mode = "imm"
        elif mnemonic in ("BNE", "BRA"):
            mode = "rel"
        else:
            mode = "abs"
        if (mnemonic, mode) not in OPS:
            raise ValueError("line {}: unsupported instruction {}".format(line_no, line))
        parsed.append((line_no, "instruction", (mnemonic, mode, operand), pc))
        pc += SIZES[mode]

    return parsed, labels


def assemble():
    parsed, labels = parse_source()
    image = bytearray([FILL]) * ROM_SIZE
    for line_no, kind, payload, address in parsed:
        if kind == "org":
            continue
        offset = address - ROM_BASE
        if offset < 0 or offset >= ROM_SIZE:
            raise ValueError("line {}: address 0x{:04X} outside ROM".format(line_no, address))
        if kind == "word":
            for index, item in enumerate(payload):
                value = number(item, labels)
                if not 0 <= value <= 0xFFFF:
                    raise ValueError("line {}: word out of range".format(line_no))
                pos = offset + index * 2
                image[pos] = value & 0xFF
                image[pos + 1] = (value >> 8) & 0xFF
            continue

        mnemonic, mode, operand = payload
        image[offset] = OPS[(mnemonic, mode)]
        if mode == "imp":
            continue
        if mode == "imm":
            value = number(operand[1:], labels)
            if not 0 <= value <= 0xFF:
                raise ValueError("line {}: immediate out of range".format(line_no))
            image[offset + 1] = value
        elif mode == "abs":
            value = number(operand, labels)
            if not 0 <= value <= 0xFFFF:
                raise ValueError("line {}: address out of range".format(line_no))
            image[offset + 1] = value & 0xFF
            image[offset + 2] = (value >> 8) & 0xFF
        elif mode == "rel":
            target = number(operand, labels)
            displacement = target - (address + 2)
            if not -128 <= displacement <= 127:
                raise ValueError("line {}: branch target out of range".format(line_no))
            image[offset + 1] = displacement & 0xFF

    OUTPUT.write_text("\n".join("{:02X}".format(byte) for byte in image) + "\n")
    print("Wrote {} bytes to {}".format(len(image), OUTPUT.name))
    print("Entry point: $8000")
    print("Reset vector bytes: {:02X} {:02X}".format(
        image[0x7FFC - ROM_BASE], image[0x7FFD - ROM_BASE]))


if __name__ == "__main__":
    assemble()
