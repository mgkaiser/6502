"""Build the original four-panel BASIC affine demo and a typed workload.

No new BASIC token, external assets, or persistent SD image required.
"""
from pathlib import Path
import struct
import sys
from fractions import Fraction
from math import floor, ceil

ROOT = Path(__file__).resolve().parents[1]
Q=65536
def record(x,y,w,h,u,v,ux,vx,uy,vy,flags=1):
    return b'\x07'+struct.pack('<BB3sHHH3sHHHhhHHiiiiii',
        flags,0,b'\x00\x00\x03',8,8,8,b'\x00\x00\x01',256,256,240,
        x,y,w,h,u,v,ux,vx,uy,vy)
# Forward matrices map source coordinates around (4,4) to the
# destination panel center. Invert once and bound all four corners;
# sampling outside the source is discarded (not clipped to the old square).
def transformed(cx,cy,a,b,c,d):
    det=a*d-b*c
    assert det
    corners=[(cx+a*u+b*v,cy+c*u+d*v) for u in (-4,4) for v in (-4,4)]
    x=floor(min(p[0] for p in corners))-1
    y=floor(min(p[1] for p in corners))-1
    r=ceil(max(p[0] for p in corners))+1
    z=ceil(max(p[1] for p in corners))+1
    assert 0<=x<r<=256 and 0<=y<z<=240
    ux,vx,uy,vy=(round(Fraction(n*Q,det)) for n in (d,-c,-b,a))
    u=4*Q+(x-cx)*ux+(y-cy)*uy
    v=4*Q+(x-cx)*vx+(y-cy)*vy
    return record(x,y,r-x,z-y,u,v,ux,vx,uy,vy)

# Full square, mirrored square, 45-degree diamond, and parallelogram.
# Each has room for the complete transformed texture. The distinctive
# four corner colors allow the guest differential to verify no clipping.
data=bytes([6,0,0,0,0,6,0,0,1])+b''.join(
    transformed(*p) for p in ((64,60,9,0,0,9), (192,60,-9,0,0,9),
                             (64,180,7,-7,7,7), (192,180,9,5,0,9)))+b'\xff'
lines=[
    'REM AFFINE - KEY TO EXIT',
    'MODE 0',
    'FOR Y=0 TO 7:FOR X=0 TO 7',
    'C=0',
    'IF X=0 OR Y=0 OR X=7 OR Y=7 THEN C=15',
    'IF X=Y THEN C=2',
    'IF X=3 OR Y=6 THEN C=5',
    'IF X=0 AND Y=0 THEN C=2',
    'IF X=7 AND Y=0 THEN C=3',
    'IF X=0 AND Y=7 THEN C=5',
    'IF X=7 AND Y=7 THEN C=7',
    'VPOKE 196608+8*Y+X,C',
    'NEXT X:NEXT Y',
    'B=36864',
    f'FOR I=0 TO {len(data)-1}',
    'POKE B+I,0:NEXT I',
]
lines += [f'POKE B+{i},{v}' for i,v in enumerate(data) if v]
lines += [
    f'REUSAVE B,0,{len(data)}',
    'POKE 48951,0:POKE 48952,0',
    'POKE 48953,0',
    f'POKE 48954,{len(data)}:POKE 48955,0',
    'POKE 48950,25',
]
n=(len(lines)+1)*10
lines += [f'IF PEEK(48950) AND 1 THEN {n}',f'IF PEEK(48950)<>2 THEN {n+40}',
          f'IF GET$="" THEN {n+20}', 'MODE 1:END','MODE 1:PRINT "AFFINE ERROR"']
program=''.join(f'{(i+1)*10} {line}\n' for i,line in enumerate(lines))
# Direct input works even with an older persistent card / seed image.
script=['# Type the original demo from source; no SD writes.','1000000 CHDIR "GRAPHICS"','4000000 NEW']
t=4500000
for line in program.splitlines()+['RUN']:
    script.append(f'{t} {line}')
    t+=100000+len(line)*10000
for path,content in [(ROOT/'GRAPHICS/affine.bas',program),(ROOT/'emulator/affine-workload.txt','\n'.join(script)+'\n')]:
    if '--check' in sys.argv:
        assert path.read_text()==content,f'{path.name} is stale'
    else:path.write_text(content)
