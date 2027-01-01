"""Build the original four-panel BASIC affine demo and a typed workload.

No new BASIC token, external assets, or persistent SD image required.
"""
from pathlib import Path
import struct
import sys

ROOT = Path(__file__).resolve().parents[1]
Q=65536
def record(x,y,w,h,u,v,ux,vx,uy,vy,flags=1):
    return b'\x07'+struct.pack('<BB3sHHH3sHHHhhHHiiiiii',
        flags,0,b'\x00\x00\x03',8,8,8,b'\x00\x00\x01',256,256,240,
        x,y,w,h,u,v,ux,vx,uy,vy)
# Fill dark background, then render same asymmetric original texture four ways.
data=bytes([6,0,0,0,0,6,0,0,1])+record(16,16,96,96,0,0,Q//12,0,0,Q//12)+record(144,16,96,96,8*Q-1,0,-Q//12,0,0,Q//12)+record(16,132,96,96,4*Q,-2*Q,3862,3862,-3862,3862)+record(144,132,96,96,-Q,0,Q//12,0,Q//32,Q//12)+b'\xff'
lines=[
    'REM AFFINE - KEY TO EXIT',
    'MODE 0',
    'FOR Y=0 TO 7:FOR X=0 TO 7',
    'C=0',
    'IF X=0 OR Y=0 THEN C=15',
    'IF X=Y THEN C=2',
    'IF X=3 OR Y=6 THEN C=5',
    'IF X=7 AND Y=1 THEN C=3',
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
