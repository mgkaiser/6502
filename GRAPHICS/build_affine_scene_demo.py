"""Generate original BASIC road and convex quad workloads; no external assets."""
from pathlib import Path
from fractions import Fraction
import struct
import sys
ROOT=Path(__file__).resolve().parents[1]
Q=65536

def quad_records(corners, w=8, h=8):
    """Ordered convex XY corners paired with UV (0,0),(w,0),(w,h),(0,h).
    Two $08 triangles, integer XY, rounded Q16.16 inverse planes.
    """
    def cross(a,b,c):
        return (b[0]-a[0])*(c[1]-a[1])-(b[1]-a[1])*(c[0]-a[0])
    signs=[cross(corners[i],corners[(i+1)%4],corners[(i+2)%4]) for i in range(4)]
    if not(all(z>0 for z in signs) or all(z<0 for z in signs)):
        raise ValueError("Expected an ordered strictly convex quad")
    uv=((0,0),(w,0),(w,h),(0,h))
    records=[]
    for ids in ((0,1,2),(0,2,3)):
        a,b,c=[corners[i] for i in ids]; ar=cross(a,b,c)
        x,y=min(p[0] for p in (a,b,c)),min(p[1] for p in (a,b,c))
        rw,rh=max(p[0] for p in (a,b,c))-x+1,max(p[1] for p in (a,b,c))-y+1
        coeff=[]
        for axis in (0,1):
            s,t,k=[uv[i][axis] for i in ids]
            dx=Fraction((t-s)*(c[1]-a[1])-(k-s)*(b[1]-a[1]),ar)
            dy=Fraction((b[0]-a[0])*(k-s)-(c[0]-a[0])*(t-s),ar)
            coeff.append(tuple(round(q*Q) for q in (s+(x-a[0])*dx+(y-a[1])*dy,dx,dy)))
        (u,ux,uy),(v,vx,vy)=coeff
        records.append(bytes([8])+struct.pack('<BB3sHHH3sHHHhhHHiiiiii6h',10,0,
            b'\0\0\x03',w,h,w,b'\0\0\x01',256,256,240,x,y,rw,rh,u,v,ux,vx,uy,vy,
            *(n for p in (a,b,c) for n in p)))
    return b''.join(records)

def emit(name,lines):
    source=''.join(f'{(i+1)*10} {line}\n' for i,line in enumerate(lines))
    script=['# Original demonstration, typed via guest BASIC.','1000000 CHDIR "GRAPHICS"','4000000 NEW']
    t=4500000
    for line in source.splitlines()+['RUN']:
        script.append(f'{t} {line}');t+=100000+10000*len(line)
    for p,s in [(ROOT/'GRAPHICS'/f'{name}.bas',source),(ROOT/'emulator'/f'{name}-workload.txt','\n'.join(script)+'\n')]:
        if '--check' in sys.argv:assert p.read_text()==s,f'{p} stale'
        else:p.write_text(s)

data=bytes([6,0,0,0,0,6,0,0,1])+quad_records(((40,25),(216,65),(210,190),(40,215)))+b'\xff'
quad=['REM TEXTURED QUAD - KEY TO EXIT','MODE 0','FOR Y=0 TO 7:FOR X=0 TO 7',
      'C=3+4*((X+Y)-2*INT((X+Y)/2))',
      'IF X=0 THEN C=2','IF X=7 THEN C=5','IF Y=0 THEN C=14','IF Y=7 THEN C=15',
      'VPOKE 196608+8*Y+X,C','NEXT X:NEXT Y','B=36864',
      f'FOR I=0 TO {len(data)-1}:POKE B+I,0:NEXT I']
quad += [f'POKE B+{i},{v}' for i,v in enumerate(data) if v]
quad += [f'REUSAVE B,0,{len(data)}','POKE 48951,0:POKE 48952,0:POKE 48953,0',
         f'POKE 48954,{len(data)}:POKE 48955,0','POKE 48950,25']
n=(len(quad)+1)*10
quad += [f'IF PEEK(48950) AND 1 THEN {n}',f'IF PEEK(48950)<>2 THEN {n+40}',
         f'IF GET$="" THEN {n+20}','MODE 1:END','MODE 1:PRINT "QUAD ERROR"']
emit('quad',quad)

road=['REM AFFINE SCANLINE ROAD - KEY TO EXIT','MODE 0',
      'POKE 48955,11:POKE 48956,0:POKE 48957,0:POKE 48958,1',
      'POKE 48950,49','IF PEEK(48950) AND 1 THEN 50',
      'FOR Y=0 TO 31:FOR X=0 TO 31','C=2',
      'IF X>=8 AND X<=23 THEN C=7',
      'IF X=8 OR X=23 THEN C=15',
      'IF X=15 OR X=16 THEN IF Y-8*INT(Y/8)<4 THEN C=14',
      'VPOKE 196608+32*Y+X,C','NEXT X:NEXT Y',
      'FOR Y=84 TO 239','B=131072+16*Y','D=16/(Y-82)',
      'Q=16-128*D:GOSUB 400','Q=1200/(Y-82):GOSUB 400',
      'Q=D:GOSUB 400','Q=0:GOSUB 400','NEXT Y',
      # Configure 32x32 texture, clamp U/wrap V, fallback green.
      'POKE 48971,18:POKE 48972,0:POKE 48973,2',
      'POKE 48974,0:POKE 48975,0:POKE 48976,3',
      'POKE 48977,32:POKE 48978,0:POKE 48979,32:POKE 48980,0',
      'POKE 48981,32:POKE 48982,0',
      'POKE 48983,0:POKE 48984,0:POKE 48985,2',
      'POKE 48970,1','IF PEEK(48970) AND 2 THEN 270',
      'IF PEEK(48970) AND 4 THEN 350',
      'POKE 48923,84:POKE 48924,131',
      'IF GET$="" THEN 300',
      'POKE 48924,0:POKE 48970,2',
      'MODE 1:END','REM RESERVED','REM RESERVED','MODE 1:PRINT "ROAD ERROR"','END',
      'REM RESERVED','REM RESERVED','REM RESERVED',
      'N=INT(Q*65536):FOR I=0 TO 3',
      'M=INT(N/256):VPOKE B,N-256*M:B=B+1:N=M',
      'NEXT I:RETURN']
emit('road',road)
