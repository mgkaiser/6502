#!/usr/bin/env python3
"""Verify the BASIC language manual against the token ABI and audited sources."""
import argparse
import hashlib
from pathlib import Path
import re
import sys

ROOT = Path(__file__).resolve().parents[1]
DOC = ROOT / "docs/BASIC.md"
SOURCES = (
    "build_basic.py",
    "firmware/basic/extensions.s",
    "firmware/console.s",
    "firmware/sd.s",
)


def section(doc, name):
    start, end = f"<!-- {name}:start -->", f"<!-- {name}:end -->"
    if doc.count(start) != 1 or doc.count(end) != 1:
        raise ValueError(f"Expected exactly one {name} section")
    return doc.split(start, 1)[1].split(end, 1)[0]


def token_class(value):
    if value in (0xD0, 0xD1):
        return "Reserved"
    if value in (0x93, 0x94, 0xC6, 0xCF) or 0x9C <= value <= 0xA5 or value >= 0xD2:
        return "MGK"
    return "Standard"


def fingerprint(path):
    data = (ROOT / path).read_bytes()
    return hashlib.sha1(b"blob " + str(len(data)).encode() + b"\0" + data).hexdigest()


def check_tokens(doc):
    lock = (ROOT / "firmware/basic/tokens.lock").read_text(encoding="utf-8")
    tokens = [(int(number, 16), keyword) for number, keyword in
              (line.split(maxsplit=1) for line in lock.splitlines() if line.strip())]
    if not tokens or [n for n, _ in tokens] != list(range(0x80, tokens[-1][0] + 1)):
        raise ValueError("Token lock must have a contiguous, ordered ABI from $80")
    if len({key for _, key in tokens}) != len(tokens):
        raise ValueError("Duplicate keyword in token lock")
    expected = [(f"{number:02X}", keyword, token_class(number))
                for number, keyword in tokens]
    rows = re.findall(r"^\| \$([0-9A-F]{2}) \| `([^`]+)` \| (Standard|MGK|Reserved) \|$",
                      section(doc, "basic-tokens"), re.M)
    if rows != expected:
        raise ValueError("Token ABI table differs from firmware/basic/tokens.lock (order, keyword or class)")
    extension_rows = re.findall(r"^\| `([^`]+)` \| `([^`]+)` \| ([^|\n]+) \|$",
                                section(doc, "basic-extensions"), re.M)
    expected_ext = {keyword for number, keyword in tokens if token_class(number) == "MGK"}
    actual_ext = [keyword for keyword, syntax, meaning in extension_rows
                  if syntax.strip() and meaning.strip() and
                  re.match(re.escape(keyword) + r"(?:\s|\(|$)", syntax)]
    if set(actual_ext) != expected_ext or len(actual_ext) != len(extension_rows) or len(actual_ext) != len(expected_ext):
        missing = sorted(expected_ext - set(actual_ext))
        extra = sorted(set(actual_ext) - expected_ext)
        raise ValueError(f"MGK syntax table missing/extra/duplicate/invalid rows: missing={missing}, extra={extra}")
    return len(tokens), len(expected_ext)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--refresh-fingerprints", action="store_true",
                        help="record source hashes AFTER auditing and updating the language reference")
    args = parser.parse_args()
    try:
        doc = DOC.read_text(encoding="utf-8")
        tokens, extensions = check_tokens(doc)
        hashes = {path: fingerprint(path) for path in SOURCES}
        audited = re.findall(r"^\| `([^`]+)` \| `([0-9a-f]{40})` \|$",
                             section(doc, "basic-sources"), re.M)
        if args.refresh_fingerprints:
            start = "<!-- basic-sources:start -->"
            end = "<!-- basic-sources:end -->"
            before, tail = doc.split(start, 1)
            _, after = tail.split(end, 1)
            lines = ["", "| Source | Audited blob |", "|---|---|"]
            lines += [f"| `{p}` | `{h}` |" for p, h in hashes.items()]
            DOC.write_text(before + start + "\n".join(lines) + "\n" + end + after,
                           encoding="utf-8")
            print("Refreshed BASIC source audit; commit docs/BASIC.md with the audited changes.")
        elif dict(audited) != hashes or len(audited) != len(hashes):
            changed = sorted(p for p in set(dict(audited)) | set(hashes)
                             if dict(audited).get(p) != hashes.get(p))
            raise ValueError("BASIC language audit required: " + ", ".join(changed)
                             + "\nReview docs/BASIC.md and relevant tests, then run "
                               "python3 scripts/check_basic_reference.py --refresh-fingerprints.")
        print(f"BASIC reference PASS: {tokens} token assignments, {extensions} MGK syntax entries, "
              f"{len(hashes)} audited BASIC sources")
        return 0
    except (ValueError, IndexError, OSError) as exc:
        print(f"BASIC reference FAIL: {exc}", file=sys.stderr)
        return 1


if __name__ == "__main__":
    sys.exit(main())
