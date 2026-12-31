#include "machine.hpp"
#include <algorithm>
#include <numeric>

namespace mgk {
namespace {
using Wide=std::int64_t;
using Vertex=std::array<int,3>;
using Polygon=std::vector<Vertex>;
struct Transform {
    std::array<int,9> matrix{};
    Vertex translation{};
};
struct Camera {
    Transform transform;
    int focal=0,near_z=0,cx=0,cy=0;
};
int signed_word(u16 v){return int(v)-(v&0x8000?65536:0);}
u16 word(const std::vector<u8>& m,u32 at){return u16(m[at]|(u16(m[at+1])<<8));}
u32 address(const std::vector<u8>& m,u32 at){return word(m,at)|(u32(m[at+2])<<16);}
Vertex vertex(const std::vector<u8>& m,u32 at){
    return {signed_word(word(m,at)),signed_word(word(m,at+2)),signed_word(word(m,at+4))};
}
Transform transform_at(const std::vector<u8>& m,u32 at){
    Transform t;
    for(unsigned i=0;i<9;++i)t.matrix[i]=signed_word(word(m,at+2*i));
    t.translation=vertex(m,at+18);return t;
}
void emit_word(std::vector<u8>& out,int value){
    auto v=u16(value);out.push_back(u8(v));out.push_back(u8(v>>8));
}
void emit_vertex(std::vector<u8>& out,const Vertex& v){
    for(int c:v)emit_word(out,c);
}
bool fits(Wide v){return v>=-32768&&v<=32767;}
Wide dot(const Transform& t,const Vertex& v,unsigned row){
    Wide sum=0;for(unsigned col=0;col<3;++col)sum+=Wide(t.matrix[3*col+row])*v[col];
    return sum;
}
bool transform(const Transform& t,const Vertex& v,Vertex& result){
    for(unsigned row=0;row<3;++row){
        Wide sum=dot(t,v,row);
        // Arithmetic right shift, including negative fractional products.
        Wide scaled=sum>=0?sum/256:-((-sum+255)/256);
        Wide value=scaled+t.translation[row];
        if(!fits(value))return false;
        result[row]=int(value);
    }
    return true;
}
bool project(const Camera& camera,const Vertex& v,Vertex& out,unsigned& clocks){
    // Bulk projection permits near_z=0, but never zero/negative depth.
    if(camera.near_z<0||v[2]<camera.near_z||v[2]==0||!camera.focal){++clocks;return false;}
    for(unsigned axis=0;axis<2;++axis){
        clocks+=33;
        Wide q=Wide(v[axis])*camera.focal/v[2];
        Wide value=q+(axis?camera.cy:camera.cx);
        if(!fits(q)||!fits(value))return false;
        out[axis]=int(value);
    }
    out[2]=v[2];return true;
}
// Sutherland-Hodgman clipping. RTL interpolation is always from the
// lower coordinate endpoint, even for the upper/right/bottom clip plane.
// Division truncates the delta toward zero; endpoints on-plane are
// emitted once, and each intersection takes two 32-clock divisions.
bool clip(Polygon& p,unsigned axis,int plane,bool less,unsigned limit,unsigned& clocks){
    if(p.empty())return true;
    Polygon out;out.reserve(limit);
    auto inside=[&](const Vertex& v){return less?v[axis]<=plane:v[axis]>=plane;};
    auto append=[&](const Vertex& v){if(out.size()==limit)return false;out.push_back(v);return true;};
    Vertex a=p.back();
    for(const Vertex& b:p){
        ++clocks;
        if(inside(a)!=inside(b)&&a[axis]!=plane&&b[axis]!=plane){
            const auto& lo=a[axis]<b[axis]?a:b;
            const auto& hi=a[axis]<b[axis]?b:a;
            Vertex intersection{};
            for(unsigned i=0;i<3;++i){
                intersection[i]=i==axis?plane:
                    lo[i]+int(Wide(hi[i]-lo[i])*(plane-lo[axis])/(hi[axis]-lo[axis]));
            }
            clocks+=65;
            if(!append(intersection))return false;
        }
        if(inside(b)&&!append(b))return false;
        a=b;
    }
    p.swap(out);return true;
}
bool polygon(const Camera& camera,Polygon& p,bool cull,bool viewport,unsigned& clocks){
    if(p.size()<3||p.size()>16||camera.near_z<=0||!camera.focal)return false;
    for(auto& v:p){
        Vertex result;clocks+=11;
        if(!transform(camera.transform,v,result))return false;
        v=result;
    }
    clocks+=3;
    if(!clip(p,2,camera.near_z,false,17,clocks))return false;
    if(p.size()<3){p.clear();return true;}
    for(auto& v:p){
        Vertex result;
        if(!project(camera,v,result,clocks))return false;
        v=result;
    }
    if(cull){
        Wide area=0;
        for(unsigned i=0;i<p.size();++i){
            auto& a=p[i];auto& b=p[(i+1)%p.size()];
            area+=Wide(a[0])*b[1]-Wide(a[1])*b[0];
        }
        clocks+=unsigned(p.size());
        if(area>=0){p.clear();return true;}
    }
    if(viewport){
        for(unsigned side=0;side<4;++side){
            clocks+=4;
            if(!clip(p,side/2,side==1?255:side==3?239:0,side&1,21,clocks))return false;
            if(p.size()<3){p.clear();break;}
        }
    }
    return true;
}
void surface(std::vector<u8>& out,u32 base){
    out.push_back(u8(base));out.push_back(u8(base>>8));out.push_back(u8(base>>16));
}
void emit_polygon(std::vector<u8>& out,const Polygon& p,u8 color,u32 base){
    if(p.size()<3)return;
    auto header=[&](unsigned n){
        out.insert(out.end(),{5,u8(n),0,0,0,color});surface(out,base);
    };
    auto xy=[&](const Vertex& v){out.push_back(u8(v[0]));out.push_back(u8(v[1]));};
    unsigned n=unsigned(p.size());
    header(std::min(16u,n));for(unsigned i=0;i<std::min(16u,n);++i)xy(p[i]);
    if(n>16){header(n-14);xy(p[0]);for(unsigned i=15;i<n;++i)xy(p[i]);}
}
u8 shade(const Polygon& p,u8 color){
    // World-space first three vertices, light towards -Z, L1 normalization.
    Vertex u{},v{};
    for(unsigned i=0;i<3;++i){u[i]=p[1][i]-p[0][i];v[i]=p[2][i]-p[0][i];}
    Wide nx=Wide(u[1])*v[2]-Wide(u[2])*v[1];
    Wide ny=Wide(u[2])*v[0]-Wide(u[0])*v[2];
    Wide nz=Wide(u[0])*v[1]-Wide(u[1])*v[0];
    auto mag=[](Wide a){return a<0?-a:a;};
    Wide norm=mag(nx)+mag(ny)+mag(nz),light=nz<0?-4*nz:0;
    unsigned level=norm&&nz<0?(light>=3*norm?3:light>=2*norm?2:light>=norm?1:0):0;
    return u8((color&0xfc)|level);
}
bool overlap(u32 src,u32 size,u32 dst,u32 extent){return src<dst+extent&&dst<src+size;}
}

void Machine::finish_geometry(bool error){
    geometry.stage=Geometry::Stage::Idle;
    geometry.writes.clear();geometry.data.clear();
    reu.done=!error;reu.error=error; // geometry does not assert DMA IRQ3
}
void Machine::start_geometry(u8 command){
    auto& g=geometry;
    auto& m=reu_memory;
    reu.done=reu.error=false;
    g.writes.clear();g.data.clear();g.elapsed=g.next=0;
    g.error=g.auto_raster=g.auto_present=false;g.list_length=0;
    bool poly=command&32,proj=(command&64)||poly,list=poly&&(command&4);
    bool scene=(command&64)&&list,sort=scene&&(command&8),cull=command&16;
    bool viewport=(command&8)||list;
    unsigned desc_len=list?44:proj?40:32;
    u32 d=reu.geometry_ptr;
    if(d+desc_len>reu_capacity){finish_geometry(true);return;}
    // Descriptor and all input are exclusively owned by geometry while busy.
    // Compute with wide host integer math, then charge RTL-style work units
    // and publish each completed vertex/face/list chunk on its deadline.
    g.stage=Geometry::Stage::Generate;g.duration=desc_len+3;
    u32 src=address(m,d),dst=address(m,d+3);
    unsigned n=word(m,d+6);
    Camera camera;camera.transform=transform_at(m,d+8);
    if(proj){
        camera.focal=word(m,d+32);camera.near_z=signed_word(word(m,d+34));
        camera.cx=signed_word(word(m,d+36));camera.cy=signed_word(word(m,d+38));
    }
    auto write=[&](u32 at,const std::vector<u8>& bytes,unsigned stride=1){
        unsigned offset=unsigned(g.data.size()),size=unsigned(bytes.size());
        g.duration+=size*stride;
        g.writes.push_back({at,offset,size,g.duration});
        g.data.insert(g.data.end(),bytes.begin(),bytes.end());
    };
    auto error=[&](){g.error=true;};
    if(!poly){
        u32 size=6*n;
        if(!n)return; // zero count succeeds even outside memory
        if(src+size>reu_capacity||dst+size>reu_capacity||
           (src!=dst&&overlap(src,size,dst,size))){error();return;}
        std::vector<u8> bytes;bytes.reserve(6);
        for(unsigned i=0;i<n;++i){
            Vertex v=vertex(m,src+6*i),result;
            g.duration+=23; // six read/gap phases and the nine MAC clocks
            if(!transform(camera.transform,v,result)){error();return;}
            if(proj){
                Vertex projected;
                if(!project(camera,result,projected,g.duration)){error();return;}
                result=projected;
            }
            bytes.clear();emit_vertex(bytes,result);write(dst+6*i,bytes,2);
        }
        return;
    }
    u32 base=list?address(m,d+41):0;
    if(!scene){
        unsigned reserve=viewport?127:103;
        if(n<3||n>16||src+6*n>reu_capacity||dst+reserve>reu_capacity||
           (list&&base+width*height>vram.size())){error();return;}
        Polygon p;for(unsigned i=0;i<n;++i)p.push_back(vertex(m,src+6*i));
        g.duration+=6*n+3;
        if(!polygon(camera,p,cull,viewport,g.duration)){error();return;}
        std::vector<u8> bytes;
        if(list){emit_polygon(bytes,p,m[d+40],base);bytes.push_back(255);}
        else {bytes.push_back(u8(p.size()));for(auto& v:p)emit_vertex(bytes,v);}
        write(dst,bytes);return;
    }
    // Scene flags in descriptor byte 43 do not belong to the VRAM address.
    bool light=base&0x800000,objects=base&0x400000;
    g.auto_raster=base&0x200000;g.auto_present=base&0x100000;base&=0xfffff;
    g.page=u8(base>>16);
    unsigned stride=objects?122:98;
    if((g.auto_present&&(!g.auto_raster||(base&65535)||g.page>2))||
       !n||n>256||src+n*stride>reu_capacity||dst+64*n+10>reu_capacity||
       base+width*height>vram.size()||overlap(src,n*stride,dst,64*n+10)){
        error();return;
    }
    auto face=[&](unsigned i,Polygon& p,u8& color){
        auto at=src+i*stride;unsigned count=m[at];color=m[at+1];g.duration+=2;
        if(count<3||count>16)return false;
        p.clear();p.reserve(21);
        for(unsigned j=0;j<count;++j)p.push_back(vertex(m,at+2+6*j));
        g.duration+=6*count;
        if(objects){
            auto t=transform_at(m,at+98);g.duration+=24;
            for(auto& v:p){Vertex result;g.duration+=11;if(!transform(t,v,result))return false;v=result;}
        }
        return true;
    };
    std::vector<unsigned> order(n);std::iota(order.begin(),order.end(),0);
    Polygon p;u8 color=0;
    if(sort){
        std::vector<Wide> depth(n);
        for(unsigned i=0;i<n;++i){
            if(!face(i,p,color)){error();return;}
            depth[i]=dot(camera.transform,p.front(),2);
            for(auto& v:p)depth[i]=std::max(depth[i],dot(camera.transform,v,2));
            g.duration+=unsigned(p.size())+1;
        }
        std::stable_sort(order.begin(),order.end(),[&](unsigned a,unsigned b){return depth[a]>depth[b];});
    }
    std::vector<u8> clear{2,0,0,255,239,m[d+40]};surface(clear,base);write(dst,clear);
    u32 at=dst+9;
    std::vector<u8> bytes;bytes.reserve(65);
    for(unsigned i:order){
        if(sort)g.duration+=n+1; // hardware selection pass
        if(!face(i,p,color)){error();return;}
        if(light)color=shade(p,color);
        g.duration+=3;
        if(!polygon(camera,p,cull,true,g.duration)){error();return;}
        bytes.clear();emit_polygon(bytes,p,color,base);
        unsigned len=unsigned(bytes.size());bytes.push_back(255);
        write(at,bytes);at+=len;
    }
    write(at,{255});
    g.list_address=dst;g.list_length=at-dst+1;
}
void Machine::advance_geometry(unsigned elapsed){
    auto& g=geometry;
    g.elapsed+=elapsed;
    while(g.next<g.writes.size()&&g.writes[g.next].due<=g.elapsed){
        auto& w=g.writes[g.next++];
        std::copy_n(g.data.begin()+w.offset,w.size,reu_memory.begin()+w.address);
    }
    if(g.elapsed<g.duration)return;
    if(g.error||!g.auto_raster){finish_geometry(g.error);return;}
    g.stage=Geometry::Stage::Submit;
}
void Machine::service_geometry(){
    using Stage=Geometry::Stage;
    auto& g=geometry;
    if(g.stage==Stage::Submit&&!gdc.busy&&!flip_pending){
        if(g.auto_present&&g.page==active_page){finish_geometry(true);return;}
        // Auto submission must not overwrite guest GDC configuration.
        gdc.busy=true;gdc.done=gdc.error=false;gdc.active_irq=gdc.irq_enable;
        gdc.op=3;gdc.starting=true;gdc.hold=0;gdc.field=0;
        gdc.list_mode=true;gdc.fetch_latched=false;gdc.stage=Gdc::Stage::Fetch;
        gdc.pc=g.list_address;gdc.remaining=g.list_length;
        g.stage=Stage::Raster;
    }else if(g.stage==Stage::Raster&&!gdc.busy){
        if(gdc.error||!gdc.done){finish_geometry(true);return;}
        if(!g.auto_present){finish_geometry(false);return;}
        target_page=g.page;flip_pending=true;flip_done=false;g.stage=Stage::Present;
    }else if(g.stage==Stage::Present&&!flip_pending&&flip_done){
        finish_geometry(false);
    }
}
}
