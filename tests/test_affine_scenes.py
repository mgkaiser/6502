"""Guest BASIC scene acceptance through the actual emulator, using no user SD."""
from collections import Counter
from pathlib import Path
import subprocess

ROOT=Path(__file__).resolve().parents[1]
def render(name,cycles):
    out=ROOT/'build/emulator'/f'{name}.ppm'
    cmd=[str(ROOT/'build/emulator/mgk1-emu-headless'),'--headless','--volatile-sd',
         '--cycles',str(cycles),'--script',f'emulator/{name}-workload.txt','--ppm',str(out)]
    result=subprocess.run(cmd,cwd=ROOT,text=True,capture_output=True,check=True)
    assert 'mode: 0' in result.stdout,result.stdout
    header,data=out.read_bytes().split(b'255\n',1)
    assert header==b'P6\n256 240\n' and len(data)==256*240*3
    return lambda x,y:tuple(data[3*(y*256+x):3*(y*256+x)+3])

road=render('road',200000000)
sky=(85,255,255);grass=(0,170,0);gray=(170,170,170)
assert all(road(x,y)==sky for y in range(84) for x in range(256))
assert road(0,239)==road(255,239)==grass
assert road(64,239)==road(192,239)==gray
assert road(64,100)==road(192,100)==grass
assert len(Counter(road(x,y) for y in range(84,240) for x in range(256)))==4
print('Saved ROAD.BAS scanline framebuffer: PASS (sky split, grass, widening road, edge and center stripes)')

quad=render('quad',80000000)
bg=(170,85,0)
vertices=((40,25),(216,65),(210,190),(40,215))
def covered(x,y):
    for a,b in zip(vertices,vertices[1:]+vertices[:1]):
        dx,dy=b[0]-a[0],b[1]-a[1]
        e=dx*(y-a[1])-dy*(x-a[0])
        if e<0 or (e==0 and not(dy<0 or (dy==0 and dx>0))):return False
    return True
assert all((quad(x,y)!=bg)==covered(x,y) for y in range(240) for x in range(256))
assert len(Counter(quad(x,y) for y in range(240) for x in range(256)))==7
print('Saved QUAD.BAS textured framebuffer: PASS (exact convex coverage, all six texture colors; no diagonal cracks)')
