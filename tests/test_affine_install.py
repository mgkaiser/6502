"""Exercise the persistent demo installer on isolated cards, never build/sdcard.img."""
from pathlib import Path
import fcntl
import subprocess
import sys
import tempfile

ROOT = Path(__file__).resolve().parents[1]
EMU = ROOT / "build/emulator/mgk1-emu-headless"
INSTALL = ROOT / "scripts/install_affine_demo.py"


def run(cmd, ok=True):
    p = subprocess.run(cmd, cwd=ROOT, capture_output=True, text=True)
    assert (p.returncode == 0) == ok, p.stdout + p.stderr
    return p.stdout + p.stderr


def guest(card, script, text):
    script.write_text(text)
    return run([str(EMU), "--headless", "--sd-image", str(card),
                "--script", str(script), "--cycles", "20000000"])


def install(card, ok=True, demo="affine"):
    return run([sys.executable, str(INSTALL), "--sd-image", str(card), "--demo", demo], ok)


with tempfile.TemporaryDirectory(prefix="mgk-affine-inst-test-") as tmp:
    path = Path(tmp)
    card, script = path / "card.img", path / "guest.txt"
    # This is a user-created file, not one of the stock seed files.
    output = guest(card, script, '1000000 CHDIR "GRAPHICS"\n4000000 NEW\n'
                   '4500000 10 PRINT "KEEP MY FILE"\n5500000 SAVE "MINE.BAS"\n')
    assert 'SAVE "MINE.BAS"\n\nOK' in output, output
    original = card.read_bytes()
    with open(str(card) + ".lock", "a+b") as lock:
        fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
        assert "SD image in use" in install(card, ok=False)
    assert card.read_bytes() == original
    # On an older seed we create AFFINE.BAS; on a new seed it already exists.
    install(card)
    new = card.read_bytes()
    backups = list(path.glob("card.img.before-affine-*.bak"))
    if new != original:
        assert len(backups) == 1 and backups[0].read_bytes() == original
    else:
        assert not backups
    assert "card unchanged" in install(card)
    assert card.read_bytes() == new
    output = guest(card, script, '1000000 CHDIR "GRAPHICS"\n4000000 LOAD "MINE.BAS"\n12000000 RUN\n')
    assert "RUN\nKEEP MY FILE" in output, output
    # A different program at the same name must never be overwritten.
    conflict = path / "conflict.img"
    result = guest(conflict, script, '1000000 CHDIR "GRAPHICS"\n4000000 DELETE "AFFINE.BAS"\n'
                   '6500000 NEW\n7000000 10 PRINT "MY OWN DEMO"\n'
                   '8000000 SAVE "AFFINE.BAS"\n')
    assert 'SAVE "AFFINE.BAS"\n\nOK' in result, result
    before = conflict.read_bytes()
    assert "Original card unchanged" in install(conflict, ok=False)
    assert conflict.read_bytes() == before
    # Also exercise first-time seeding from missing card.
    fresh = path / "new.img"
    install(fresh)
    assert fresh.stat().st_size == 4194304
    print("Affine persistent install, backup, user file, reload/render, collision and lock: PASS")
    for name in ("quad", "road"):
        output=install(fresh, demo=name)
        assert "Installed and verified" in output or "card unchanged" in output
        data = fresh.read_bytes()
        assert "card unchanged" in install(fresh, demo=name)
        assert fresh.read_bytes() == data
    print("QUAD.BAS and ROAD.BAS persistent SAVE/LOAD/RUN and idempotence: PASS")
