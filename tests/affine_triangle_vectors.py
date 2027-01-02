"""Independent per-pixel edge and inverse-mapping oracle for record $08."""
import struct
from pathlib import Path
import sys
Q=65536
A=((0,0),(8,0),(8,6))
B=((0,0),(8,6),(0,6))
C=((-2,-1),(7,1),(1,8))
D=((-32768,-32768),(32767,0),(0,32767))
def cross(a,b,p):
    return (b[0]-a[0])*(p[1]-a[1])-(b[1]-a[1])*(p[0]-a[0])
def inside(t,p):
    if cross(*t)<0:t=t[::-1]
    return all(cross(a,b,p)>0 or (cross(a,b,p)==0 and
        (b[1]<a[1] or (a[1]==b[1] and b[0]>a[0])))
        for a,b in zip(t,t[1:]+t[:1]))
def rec(t,flags=10,key=0,uv=(0,0,Q//2,0,0,Q//2),src=0x30000):
    return bytes([8])+struct.pack('<BB3sHHH3sHHHhhHHiiiiii6h',flags,key,
        src.to_bytes(3,'little'),4,4,7,b'\0\x10\x01',11,8,6,0,0,8,6,
        *uv,*(z for p in t for z in p))
def paint(out,t,flags=10,key=0,uv=(0,0,Q//2,0,0,Q//2)):
    def axis(n,mode):
        n=n//Q
        if 0<=n<4:return n
        return min(3,max(0,n)) if mode==1 else n%4 if mode==2 else None
    for y in range(6):
        for x in range(8):
            if not inside(t,(x,y)):continue
            u,v,ux,vx,uy,vy=uv
            a=axis(u+x*ux+y*uy,(flags>>1)&3)
            b=axis(v+x*vx+y*vy,(flags>>3)&3)
            if a is not None and b is not None and not(flags&1 and 4*b+a==key):
                out[y*11+x]=4*b+a
cases=[]
def add(records,status=2,length=None,paints=None):
    out=bytearray([0xa5]*66)
    for t,kw in (paints or []):paint(out,t,**kw)
    assert len(records)<=131
    cases.append(bytes([len(records) if length is None else length,status])+records.ljust(131,b'\0')+out)
def good(t,**kw):add(rec(t,**kw)+b'\xff',paints=[(t,kw)])
good(A);good(B);good(A[::-1]);good(C,flags=21,key=5,uv=(-Q//4,Q,-Q//2,Q//4,Q//2,Q//2))
good(D);good(C,flags=0,uv=(-Q,-Q,Q,0,0,Q))
good(A,flags=11,key=0)
assert all(sum(inside(t,(x,y)) for t in (A,B))==1 for x in range(8) for y in range(6))
add(rec(A)+rec(B)+b'\xff',paints=[(A,{}),(B,{})])
add(rec(((1,1),(2,2),(3,3)))+b'\xff',4)
add(rec(A)+b'\xff',4,length=64)
add(rec(A),4,paints=[(A,{})])
add(rec(A,src=0x11000)+b'\xff',4)
assert len(cases)==12
out=''.join(' '.join(f'{b:02x}' for b in v)+'\n' for v in cases)
path=Path(__file__).with_suffix('.hex')
if '--check' in sys.argv:assert path.read_text()==out
else:path.write_text(out)
