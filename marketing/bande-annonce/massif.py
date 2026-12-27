"""Plan de transition du Galibier. Relief Mapzen Terrarium et trajet du studio HollyBike."""

import os

for env in ("OMP_NUM_THREADS", "OPENBLAS_NUM_THREADS"):
    os.environ[env] = "1"
import ctypes
import json
import subprocess
import sys
from pathlib import Path

import numpy as np
from PIL import Image
from scipy import ndimage as ndi

ROOT = Path(__file__).resolve().parents[2]
WORK = ROOT / "marketing/output/bande-annonce/work"
OUT = WORK / "relief"
DEM = ROOT / "marketing/.cache/film-tiles/dem"
FF = ROOT / "marketing/.cache/bin/ffmpeg"
OUT.mkdir(exist_ok=True, parents=True)
W, H = 1920, 1080
X0, Y0 = 2116, 1469
N, M = 1536, 1536


def read_ground():
    z = np.zeros((M, N), np.float32)
    for level in (10, 11, 12):
        step = 2 ** (12 - level)
        for f in (DEM / str(level)).glob("*/*.png"):
            a = (int(f.parent.name) * step - X0) * 256
            b = (int(f.stem) * step - Y0) * 256
            w = step * 256
            if a >= N or b >= M or a + w <= 0 or b + w <= 0:
                continue
            img = np.asarray(Image.open(f), dtype=np.float32)
            alt = img[:, :, 0] * 256 + img[:, :, 1] - 32768 + img[:, :, 2] / 256
            if step > 1:
                alt = np.asarray(Image.fromarray(alt).resize((w, w), Image.Resampling.BICUBIC))
            x0 = max(0, a)
            x1 = min(N, a + w)
            y0 = max(0, b)
            y1 = min(M, b + w)
            z[y0:y1, x0:x1] = alt[y0 - b : y1 - b, x0 - a : x1 - a]
    if z.min() <= 0:
        raise ValueError("Des tuiles d’altitude du Galibier manquent dans le cache du studio.")
    return ndi.gaussian_filter(z, 0.65)


def illuminate(z):
    # Le soleil rasant vient du nord-est. Ombres portées sur les versants en contrebas.
    blur = ndi.gaussian_filter
    v, u = np.gradient(z, 27.0)
    horizon = z.copy()
    for i in range(1, 270):
        top = 5.8 * i
        horizon[i:, :-i] = np.maximum(horizon[i:, :-i], z[:-i, i:] - top)
    visibility = blur(np.clip(1.0 - (horizon - z) / 90.0, 0, 1), 2)
    lit = np.maximum(0, (v - u + 0.26) / np.sqrt((2 + 0.26**2) * (u * u + v * v + 1)))
    ridges = z - blur(z, 7)
    ambient = np.clip(0.3 + ridges * 0.012 + (z - blur(z, 36)) * 0.002, 0, 1)
    light = np.clip(lit * (0.22 + 0.78 * visibility) * 1.25, 0, 1)
    return np.ascontiguousarray(np.stack([z, ambient, light, visibility], axis=2), dtype=np.float32)


def ride(alt):
    x, y, _ = np.asarray(
        json.loads((ROOT / "packages/app/tool/studio/data/galibier.json").read_text())
    ).T
    u = ((x + 180) / 360 * 4096 - X0) * 256 - 0.5
    v = ((1 - np.arcsinh(np.tan(np.radians(y))) / np.pi) * 2048 - Y0) * 256 - 0.5
    s = np.r_[0, np.cumsum(np.hypot(np.diff(u), np.diff(v)))] * 0.027
    a = np.linspace(20, 65, 4501)
    ux, vy = [ndi.gaussian_filter(np.interp(a, s, p), 0.85) for p in (u, v)]
    h = ndi.map_coordinates(alt, [vy, ux], order=1)
    course = np.ascontiguousarray(np.stack([ux, vy, h, a], axis=1), dtype=np.float32)
    follow = ndi.gaussian_filter1d(course[:, :3], 105, axis=0)
    return course, follow


CPP = r"""
#include <cmath>
#include <algorithm>
#include <vector>
#include <cstdint>
using namespace std;
constexpr int W=1920,H=1080,M=1536,N=1536;
struct point{float x,y,d;};
struct Datum{float z,a,l,v;};
struct pixel{float d=1e6,u=0,v=0;};
struct col{float r,g,b;};
inline float sat(float x){return min(1.f,max(0.f,x));}
inline float sq(float x){return x*x;}
inline float lerp(float a,float b,float t){return a+(b-a)*t;}
inline col mix(col a,col b,float t){return {lerp(a.r,b.r,t),lerp(a.g,b.g,t),lerp(a.b,b.b,t)};}
inline col scale(col a,float t){return {a.r*t,a.g*t,a.b*t};}
inline col operator+(col a,col b){return {a.r+b.r,a.g+b.g,a.b+b.b};}
struct Cam {
 float x,y,z,D,co,si,cp,sp,f;
 point operator()(float X,float Y,float Z){
  X-=x; Y-=y; Z=(Z-z)*.046;
  float horiz=X*co+Y*si;
  float ahead=X*si-Y*co;
  float dist=D+ahead*cp-Z*sp;
  float k=f/max(dist,1.f);
  return {W*.50f+k*horiz,H*.495f-k*(ahead*sp+Z*cp),dist};
 }
};
void tri(vector<pixel>& pix,point A,point B,point C,int x,int y,int sign){
 float low=min({A.y,B.y,C.y}),high=max({A.y,B.y,C.y});
 if(low>=H||high<0)return;
 float left=min({A.x,B.x,C.x}),right=max({A.x,B.x,C.x});
 if(left>=W||right<0)return;
 float ax=B.x-A.x,ay=B.y-A.y,bx=C.x-A.x,by=C.y-A.y,area=ax*by-ay*bx;
 if(fabs(area)<1e-6f)return;
 float u=by/area,v=-bx/area,r=-ay/area,s=ax/area;
 int i0=max(0,(int)left),i1=min(W-1,(int)right);
 for(int j=max(0,(int)low);j<=min(H-1,(int)high);j++){
  auto p=&pix[j*W+i0];
  for(int i=i0;i<=i1;i++,p++){
   float b=(i-A.x)*u+(j-A.y)*v,c=(i-A.x)*r+(j-A.y)*s;
   if(b<-.0002f||c<-.0002f||b+c>1.0002f)continue;
   float d=A.d+(B.d-A.d)*b+(C.d-A.d)*c;
   if(d<p->d)*p={d,x+b*sign,y+c*sign};
  }
 }
}
inline Datum interpolate(Datum a,Datum b,float f){
 return {lerp(a.z,b.z,f),lerp(a.a,b.a,f),lerp(a.l,b.l,f),lerp(a.v,b.v,f)};
}
inline float noise(int x,int y){
 unsigned int h=(unsigned)x*0x918fa23U^(unsigned)y*0x735aab1U;
 h^=h>>16;h*=0x7feb352dU;h^=h>>15;
 return (h&65535)*.000015259f-.5f;
}
inline float grain(float x,float y){
 int i=x,j=y;float a=x-i,b=y-j;
 return lerp(lerp(noise(i,j),noise(i+1,j),a),lerp(noise(i,j+1),noise(i+1,j+1),a),b);
}
extern "C" int render(Datum *dem,Datum *ride,int n,float *params,unsigned char *out){
 float X=params[0],Y=params[1],Z=params[2],dist=params[3],heading=params[4],pitch=params[5],km=params[6],t=params[7];
 Cam c={X,Y,Z,dist,cosf(heading),sinf(heading),cosf(pitch),sinf(pitch),1600};
 vector<pixel> pix(W*H);
 vector<point> p(N),q(N);
 for(int j=0;j<M;j++){
  for(int i=0;i<N;i++)p[i]=c(i,j,dem[j*N+i].z);
  if(j)for(int i=1;i<N;i++){
   point A=q[i-1],B=q[i],C=p[i-1],D=p[i];
   if(A.d<6||((A.x<0&&B.x<0&&C.x<0&&D.x<0)||(A.x>W&&B.x>W&&C.x>W&&D.x>W)||(A.y<0&&B.y<0&&C.y<0&&D.y<0)||(A.y>H&&B.y>H&&C.y>H&&D.y>H)))continue;
   tri(pix,A,B,C,i-1,j-1,1);
   tri(pix,D,C,B,i,j,-1);
  }
  p.swap(q);
 }
 // Une seule distance par pixel conserve un halo régulier dans les épingles.
 vector<float> path(W*H,1e8);
 point prev={},head={};
 for(int h=0;h<n;h++){
  Datum a=ride[h];
  auto cur=c(a.z,a.a,a.l+20);
  if(h&&ride[h-1].v<=km&&km<=a.v){
   float ratio=(km-ride[h-1].v)/(a.v-ride[h-1].v);
   head={lerp(prev.x,cur.x,ratio),lerp(prev.y,cur.y,ratio),lerp(prev.d,cur.d,ratio)};
  }
  auto A=prev,B=cur;prev=cur;
  if(!h||A.d<5||B.d<5||min(A.x,B.x)>W+32||min(A.y,B.y)>H+32||max(A.x,B.x)<-32||max(A.y,B.y)<-32)continue;
  float dx=B.x-A.x,dy=B.y-A.y,k=1.f/(dx*dx+dy*dy+.00001f);
  for(int j=max(0,int(min(A.y,B.y))-32);j<=min(H-1,int(max(A.y,B.y))+32);j++)
  for(int i=max(0,int(min(A.x,B.x))-32);i<=min(W-1,int(max(A.x,B.x))+32);i++){
   int key=j*W+i;
   float u=sat(((i-A.x)*dx+(j-A.y)*dy)*k);
   if(pix[key].d+5<lerp(A.d,B.d,u))continue;
   path[key]=min(path[key],sq(A.x+dx*u-i)+sq(A.y+dy*u-j));
  }
 }
 int bad=0;
 for(int y=0;y<H;y++)for(int x=0;x<W;x++){
  int b=y*W+x;
  auto pt=pix[b];
  bad+=pt.d>=1e5;
  float u=max(0.f,min(N-1.01f,pt.u)),v=max(0.f,min(M-1.01f,pt.v));
  int i=u,j=v;
  Datum *r=dem+j*N+i;
  auto m=interpolate(interpolate(r[0],r[1],u-i),interpolate(r[N],r[N+1],u-i),v-j);
  float relief=grain(2*u,2*v)+.55f*grain(4*u,4*v);
  float sh=sat(m.l+.15f*relief);
  float snow=sat((m.z-2650)*.0035f+relief*.26f);
  col base=mix({4,19,32},{26,74,85},sat(m.a*.72f+snow*.2f+m.v*.12f));
  col glow=mix({51,141,143},{197,214,208},sat(sh*.87f+snow*.5f));
  col clr=mix(base,glow,sh*(.64f+.36f*m.a));
  float line=fabsf(m.z/80.f-roundf(m.z/80.f))*80.f;
  float step=max(1.f,fabsf(r[1].z-r[0].z)+fabsf(r[N].z-r[0].z))*pt.d/1950.f;
  float contour=sat(1.f-line/(.32f+step));
  clr=clr+scale({28,48,42},sq(contour)*sat(2.f-pt.d/300.f));
  float haze=sat((pt.d-dist*.91f)/580.f);
  clr=mix(clr,{64,114,129},haze*(.7f-.35f*haze));
  clr=scale(clr,1.f-.21f*(sq(x/960.f-1.f)+sq(y/540.f-1.f)));
  if(path[b]<1024){
   float d=sqrtf(path[b]),w=2.2f+1.6f*sat(2.f-pt.d/dist);
   clr=clr+scale({16,126,97},1.f/(1.f+sq(d/10.f))-.088f);
   clr=mix(clr,{7,45,48},sat((w+2.6f-d)*.75f)*.92f);
   clr=mix(clr,{85,225,195},sat((w+.7f-d)*.85f));
   clr=mix(clr,{163,255,228},sat(w-.8f-d)*.73f);
  }
  float d2=sq(x-head.x)+sq(y-head.y);
  if(d2<18000){
   float d=sqrtf(d2),pulse=t*4.f-floorf(t*4.f);
   clr=clr+scale({238,110,38},max(0.f,1.f/(1.f+d2/710.f)-.038f));
   clr=mix(clr,{255,182,115},sat(2-fabsf(d-23.f-pulse*48.f))*(1-pulse)*.6f);
   clr=mix(clr,{20,25,26},sat(20.8f-d));
   clr=mix(clr,{255,252,239},sat(17.6f-d));
   clr=mix(clr,{255,130,54},sat(13.9f-d));
  }
  out[3*b]=clamp(clr.r,0.f,255.f);out[3*b+1]=clamp(clr.g,0.f,255.f);out[3*b+2]=clamp(clr.b,0.f,255.f);
 }
 return bad;
}
"""


def main():
    cpp = OUT / "massif.cpp"
    lib = OUT / "relief.so"
    cpp.write_text(CPP)
    subprocess.run(
        ["g++", "-std=c++17", "-O3", "-ffast-math", "-fPIC", "-shared", cpp, "-o", lib], check=True
    )
    raster = ctypes.CDLL(str(lib)).render
    raster.argtypes = [
        ctypes.c_void_p,
        ctypes.c_void_p,
        ctypes.c_int,
        ctypes.c_void_p,
        ctypes.c_void_p,
    ]
    z = read_ground()
    dem = illuminate(z)
    course, follow = ride(z)
    out = np.empty((H, W, 3), np.uint8)
    preview = "--preview" in sys.argv
    if not preview:
        enc = subprocess.Popen(
            [
                FF,
                "-v",
                "error",
                "-y",
                "-threads",
                "1",
                "-filter_threads",
                "1",
                "-f",
                "rawvideo",
                "-pix_fmt",
                "rgb24",
                "-s",
                "1920x1080",
                "-r",
                "30",
                "-i",
                "-",
                "-an",
                "-c:v",
                "libx264",
                "-preset",
                "veryfast",
                "-threads",
                "1",
                "-crf",
                "13",
                "-pix_fmt",
                "yuv420p",
                "-movflags",
                "+faststart",
                OUT / "rendu.mp4",
            ],
            stdin=subprocess.PIPE,
        )
    for f in [0, 30, 60, 90, 119] if preview else range(120):
        t = f / 119.0
        k = t * 0.55 + 0.45 * t * t * (3 - 2 * t)
        km = 43.0 + 9.5 * k
        pos = np.interp(km, course[:, 3], np.arange(len(course)))
        center = np.array([np.interp(pos, np.arange(len(course)), line) for line in follow.T])
        params = np.array(
            [*center, 275 - 89 * k, np.radians(-18 - k * 47), np.radians(47 - 12 * k), km, t],
            np.float32,
        )
        bad = raster(
            dem.ctypes.data, course.ctypes.data, len(course), params.ctypes.data, out.ctypes.data
        )
        if preview or f % 30 == 0:
            print(f, bad, flush=True)
        if preview:
            Image.fromarray(out).resize((960, 540)).save(OUT / f"frame-{f}.jpg", quality=95)
        else:
            assert not bad, (f, bad)
            enc.stdin.write(out.tobytes())
    if not preview:
        enc.stdin.close()
        assert enc.wait() == 0
        (OUT / "rendu.mp4").replace(WORK / "massif.mp4")


if __name__ == "__main__":
    main()
