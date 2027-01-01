#!/usr/bin/env python3
"""Install GRAPHICS/AFFINE.BAS via guest BASIC, preserving the shared card.

The real image is locked and only atomically replaced after a staged SAVE,
independent LOAD/RUN and framebuffer comparison. No arbitrary FAT editing.
"""
import argparse
import fcntl
import os
from pathlib import Path
import re
import shutil
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[1]
EMU = ROOT / "build/emulator/mgk1-emu-headless"
WORKLOAD = ROOT / "emulator/affine-workload.txt"
SIZE = 4194304


def guest(script, cycles, image=None, ppm=None):
    cmd = [str(EMU), "--headless", "--cycles", str(cycles), "--script", str(script)]
    cmd += ["--volatile-sd"] if image is None else ["--sd-image", str(image)]
    if ppm is not None:
        cmd += ["--ppm", str(ppm)]
    run = subprocess.run(cmd, cwd=ROOT, text=True, capture_output=True, check=True)
    return run.stdout


def install(card):
    card = card.resolve()
    card.parent.mkdir(parents=True, exist_ok=True)
    if not EMU.is_file():
        raise RuntimeError("Build first: make -C emulator headless")
    with open(str(card) + ".lock", "a+b") as lock:
        try:
            fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
        except BlockingIOError:
            raise RuntimeError("SD image in use: close the emulator/simulator first") from None
        existed = card.exists()
        if existed and card.stat().st_size != SIZE:
            raise RuntimeError("SD image must be exactly 4 MiB; unchanged")
        with tempfile.TemporaryDirectory(prefix=".affine-install-", dir=card.parent) as tmp:
            tmp = Path(tmp)
            staged = tmp / "card.img"
            if existed:
                shutil.copy2(card, staged)
            # Type the canonical source and SAVE it in the guest, not on host FAT.
            lines = WORKLOAD.read_text().splitlines()
            last, command = lines[-1].split(" ", 1)
            if command != "RUN":
                raise RuntimeError("Unexpected affine workload format")
            end = int(last) + 20000000
            save = tmp / "save.txt"
            save.write_text("\n".join(lines[:-1] + [last + ' SAVE "AFFINE.BAS"']) + "\n")
            output = guest(save, end, staged)
            saved = bool(re.search(r'SAVE "AFFINE\.BAS"\n\s*OK\n', output))
            # If SAVE refused an existing filename, never delete or replace it.
            # Reopen and run it anyway; an already installed matching demo is OK.
            load = tmp / "load.txt"
            load.write_text('1000000 CHDIR "GRAPHICS"\n4000000 LOAD "AFFINE.BAS"\n12000000 RUN\n')
            expected, actual = tmp / "expected.ppm", tmp / "actual.ppm"
            reference = guest(WORKLOAD, end, ppm=expected)
            reloaded = guest(load, 40000000, staged, actual)
            if ("mode: 0" not in reference or "mode: 0" not in reloaded
                    or expected.read_bytes() != actual.read_bytes()):
                raise RuntimeError("SAVE/LOAD/RUN verification failed (possibly an existing "
                                   "different AFFINE.BAS). Original card unchanged.\n" + output)
            if not saved and existed:
                print("Existing GRAPHICS/AFFINE.BAS renders the expected demo; card unchanged.")
                return
            if saved and "SD sectors written: 0\n" in output:
                raise RuntimeError("Reported SAVE success without a disk write; original unchanged")
            if existed:
                # A unique backup of the original, under the same exclusive lock.
                fd, backup = tempfile.mkstemp(prefix=card.name + ".before-affine-", suffix=".bak",
                                              dir=card.parent)
                os.close(fd)
                shutil.copy2(card, backup)
                print("Original card backup:", backup)
            os.replace(staged, card)
            print("Installed and verified GRAPHICS/AFFINE.BAS on", card)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--sd-image", type=Path, default=ROOT / "build/sdcard.img")
    args = parser.parse_args()
    try:
        install(args.sd_image)
    except (OSError, RuntimeError, subprocess.CalledProcessError) as exc:
        parser.exit(1, f"Affine install: {exc}\n")


if __name__ == "__main__":
    main()
