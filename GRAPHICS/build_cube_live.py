"""Build real-time fixed-point native cube at $8000."""
import math, pathlib, subprocess, tempfile, sys, struct
root=pathlib.Path(__file__).resolve().parent
out=pathlib.Path(sys.argv[1]).resolve()
with tempfile.TemporaryDirectory() as d:
    d=pathlib.Path(d)
    (d/'cube.s').write_text((root/'cube_live.s').read_text())
    (d/'cube.cfg').write_text('MEMORY { RAM: start=$8000, size=$3B00, file=%O; }\nSEGMENTS { CODE: load=RAM, type=rw; }\n')
    subprocess.run(['ca65','cube.s','-o','cube.o'],cwd=d,check=True)
    subprocess.run(['ld65','-C','cube.cfg','cube.o','-o',str(out)],cwd=d,check=True)
payload=out.read_bytes()
assert len(payload)<=0x3b00
out.write_bytes(struct.pack('<4sHHHH',b'MGK1',0x8000,0x8000,len(payload),0)+payload)
