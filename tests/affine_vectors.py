"""Independent integer inverse-map oracle shared by C++ and both RTL tests.

Rebuild/check: python3 tests/affine_vectors.py [--check].
Each case contains list length, expected GDC status, 54 list bytes, then
66 expected destination bytes (8x6, stride 11, including padding).
The source is 4x4, stride 7; texel (x,y) = 4*y+x, including zero.
"""
from pathlib import Path
import struct
import sys

Q = 65536
SRC, DST = 0x30000, 0x11000
# x,y,w,h, U0,V0,dUdx,dVdx,dUdy,dVdy, flags
cases = [
    (0, 0, 4, 4, 0, 0, Q, 0, 0, Q, 0),  # identity including index zero
    (0, 0, 8, 6, 0, 0, Q//2, 0, 0, Q//2, 1),  # enlarge, key zero
    (2, 1, 4, 4, 3*Q, 0, -Q, 0, 0, Q, 0),  # mirror
    (1, 0, 4, 4, 0, 3*Q, 0, -Q, Q, 0, 0),  # 90 degree rotation
    (0, 0, 8, 6, -Q//4, 0, Q//2, 0, Q//2, Q, 0),  # shear/discard
    (-2, -1, 8, 8, -Q, -Q, Q, 0, 0, Q, 0),  # left/top phases
    (5, 3, 8, 8, 0, 0, Q//2, 0, 0, Q//2, 0),  # right/bottom clip
    (0, 0, 8, 6, -Q//4, -Q//4, Q, 0, 0, Q, 10),  # clamp both
    (0, 0, 8, 6, -Q//4, -Q//4, -Q, 0, 0, Q, 20),  # wrap both
    (0, 0, 8, 6, -Q, -Q, Q, Q//4, Q//2, Q, 12),  # wrap U clamp V
    (-1000, -1000, 1024, 1024, -2000000000, 2100000000,
     2147483647, -2147483648, 2147483647, -2147483648, 20),  # >32-bit accumulators
    (-32768, 32767, 1, 1, 0, 0, Q, 0, 0, Q, 0),  # empty
    (0, 0, 8, 6, 2*Q, 2*Q, 0, 0, 0, 0, 1),  # constant key 10
    (0, 0, 8, 6, 2*Q, 2*Q, 0, 0, 0, 0, 0),  # constant opaque
]

def record(c, *, sw=4, sh=4, ss=7, db=DST, sb=SRC, ds=11, dw=8, dh=6, key=0):
    x,y,w,h,u,v,ux,vx,uy,vy,flags=c
    return b'\x07'+struct.pack('<BB3sHHH3sHHHhhHHiiiiii', flags,key,
        sb.to_bytes(3,'little'),sw,sh,ss,db.to_bytes(3,'little'),ds,dw,dh,
        x,y,w,h,u,v,ux,vx,uy,vy)+b'\xff'

def oracle(c,key):
    x,y,w,h,u,v,ux,vx,uy,vy,flags=c
    def axis(q,mode):
        n=q//Q  # exact floor, independent of the hardware recurrence
        if 0<=n<4:return n
        if mode==1:return max(0,min(3,n))
        if mode==2:return n%4
        return None
    out=bytearray([0xa5]*66)
    for sy in range(6):
        for sx in range(8):
            i,j=sx-x,sy-y
            if not (0<=i<w and 0<=j<h):continue
            a=axis(u+i*ux+j*uy,(flags>>1)&3)
            b=axis(v+i*vx+j*vy,(flags>>3)&3)
            if a is not None and b is not None:
                texel=b*4+a
                if not (flags&1 and texel==key):out[sy*11+sx]=texel
    return bytes(out)

vectors=[]
def add(buf,length,status,expected):
    assert len(buf)==54 and len(expected)==66
    vectors.append(bytes([length,status])+buf+expected)
for i,c in enumerate(cases):
    key=10 if i==12 else 0
    add(record(c,key=key),54,2,oracle(c,key))
c=cases[0]
for kwargs in [
    dict(sw=0),dict(sh=1025),dict(ss=3),dict(dw=257),dict(dh=241),
    dict(ds=7),dict(sb=DST),dict(sb=0x3f8ff),dict(db=0x40000),
    dict(sb=0xff0000),dict(ss=65535,sh=1024),
]:
    add(record(c,**kwargs),54,4,bytes([0xa5]*66))
for flags in [6,24,32]:
    add(record(c[:-1]+(flags,)),54,4,bytes([0xa5]*66))
add(record(c[:-1]+(4,),sw=3),54,4,bytes([0xa5]*66))
add(record(c[:-1]+(16,),sh=3),54,4,bytes([0xa5]*66))
add(record(c[:2]+(0,)+c[3:]),54,4,bytes([0xa5]*66))
add(record(c[:3]+(1025,)+c[4:]),54,4,bytes([0xa5]*66))
add(record(cases[11],sb=DST),54,4,bytes([0xa5]*66)) # invalid even when empty
add(record(c),20,4,bytes([0xa5]*66)) # truncated, no writes
add(record(c),53,4,oracle(c,0)) # missing terminator, retain completed writes
assert len(vectors)==35
out=''.join(' '.join(f'{b:02x}' for b in v)+'\n' for v in vectors)
path=Path(__file__).with_suffix('.hex')
if '--check' in sys.argv:
    assert path.read_text()==out,'Stale affine vector fixture'
else:
    path.write_text(out)
