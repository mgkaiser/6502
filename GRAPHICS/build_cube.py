"""Build native cube replay at $8000 with offline projected geometry."""
import math, pathlib, subprocess, tempfile, sys, struct
root=pathlib.Path(__file__).resolve().parent
out=pathlib.Path(sys.argv[1]).resolve()
faces=[tuple(map(int,s)) for s in ('0231','4576','0154','2673','0462','1375')]
verts=[(2*(i&1)-1,2*((i>>1)&1)-1,2*((i>>2)&1)-1) for i in range(8)]
data=bytearray()
for i in range(128):
    t=i*math.tau/128
    a,c,e,h=math.cos(t),math.sin(t),math.cos(2*t),math.sin(2*t)
    uv=[]; depths=[]
    for x,y,z in verts:
        j=x*a+z*c; k=z*a-x*c
        l=y*e-k*h; k=y*h+k*e+5
        uv.append((int(128+100*j/k),int(120+100*l/k)))
        depths.append(k)
    page=2-i%2
    record=bytearray([2,74,66,182,174,0,0,0,page])
    for n in sorted(range(6),key=lambda n:sum(depths[v] for v in faces[n]),reverse=True):
        p,q,r,s=[uv[v] for v in faces[n]]
        if (q[0]-p[0])*(r[1]-p[1])-(q[1]-p[1])*(r[0]-p[0])>=0:
            continue
        record.extend([5,4,0,0,0,40+30*n,0,0,page])
        for x,y in (p,q,r,s):
            assert 74<=x<=182 and 66<=y<=174
            record.extend([x,y])
    record.append(255)
    assert len(record)<=64
    data.extend(record.ljust(64,b'\0'))
with tempfile.TemporaryDirectory() as d:
    d=pathlib.Path(d)
    (d/'frames.bin').write_bytes(data)
    (d/'cube.s').write_text((root/'cube_native.s').read_text())
    (d/'cube.cfg').write_text('MEMORY { RAM: start=$8000, size=$3B00, file=%O; }\nSEGMENTS { CODE: load=RAM, type=rw; }\n')
    subprocess.run(['ca65','cube.s','-o','cube.o'],cwd=d,check=True)
    subprocess.run(['ld65','-C','cube.cfg','cube.o','-o',str(out)],cwd=d,check=True)
assert out.stat().st_size<=0x3b00

payload=out.read_bytes()
out.write_bytes(struct.pack('<4sHHHH',b'MGK1',0x8000,0x8000,len(payload),0)+payload)
