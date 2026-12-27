"""Montage par plan. La clé de cache inclut prise, composition et cadence."""
from art import *
from documents import add_documents,card
from edits import polish,prologue,select,sequence,refine,roadbook,references,pickups
from film.galibier import markers
import subprocess as sp, tempfile, shutil, os, sys
from PIL import ImageChops
FPS=30
CACHE=OUT/'masters'
PROOF=OUT/'qa'
FRAME=(1920,1080)
for p in (CACHE,PROOF,FINAL,RAW/'film'): p.mkdir(exist_ok=True,parents=True)
def run(*a,**kw):
 return sp.run([str(x) for x in a],check=True,**kw)
def probe(path):
 return json.loads(sp.check_output(['ffprobe','-v','error','-show_entries','stream=codec_type,r_frame_rate,nb_frames,duration,width,height,codec_name,sample_rate,channels,pix_fmt','-of','json',path]))['streams']
def digest(f):
 with open(f,'rb') as r:return hashlib.file_digest(r,'sha256').hexdigest()
def ff(*args):
 run('ffmpeg','-nostdin','-v','error','-y','-threads','2','-filter_threads','1','-filter_complex_threads','1',*args)
def source(t):return ROOT/t['source'] if t.get('source') else photo(covers[t['chapter']-1])
@lru_cache(maxsize=600)
def gray(f):
 with Image.open(f) as im:return im.convert('L').resize((60,180))
def focus(f,previous=None):
 a=gray(f)
 if not previous:return .43
 b=gray(previous)
 delta=ImageChops.difference(a,b)
 d=[sum(1 for v in delta.crop((0,i,60,i+1)).get_flattened_data() if v>24) for i in range(180)]
 return round(max(range(22,158),key=lambda j:sum(d[j-19:j+20])-.12*abs(87-j))/180,3)
def build():
 catalog=inventory(); ids={r['id'] for r in catalog}
 memo=OUT/'focus.json'
 focus_map=read(memo) if memo.exists() else {}
 shots=[]; galibier='docs/medias/galibier.mp4'
 film=dict(file='galibier.mp4',chapter=19,kind='film',source=galibier,title='Du Bourg-d’Oisans à Valloire',caption='Les six participants retrouvent leur traversée dans le film de la sortie.',role='Participant',seconds=60,ids=list(markers))
 dump(RAW/'film/index.json',[film])
 for group in ('web','mobile','maps','film','complement'):
  path=RAW/group/'index.json'
  if not path.exists():continue
  prev=None
  series=read(path)+(roadbook() if group=="maps" else [])
  extras=path.with_name('extras.json')
  if extras.exists():
   last={}
   for item in read(extras):
    after=Path(item.pop('after')).stem
    i=next(i for i,s in enumerate(series) if Path(s['file']).stem==last.get(after,after))
    last[after]=Path(item['file']).stem
    series.insert(i+1,item)
  if group=='web':
   i=next(i for i,s in enumerate(series) if s['file']=='1907-export.jpg')
   series.insert(i+1,dict(file='studio.webm',chapter=19,role='Administratrice',ids=['web.webm'],title='Le fichier exporté',caption='Extrait du film enregistré depuis le studio web. Les photos suivent le passage des six participants.',seconds=7,excerpt=19))
  for s in series:
   f=path.parent/s['file'] if group!='film' else ROOT/galibier
   if not f.exists():raise FileNotFoundError(f)
   assert set(s['ids'])<=ids,(f,set(s['ids'])-ids)
   t=dict(s,kind=group,source=str(f.relative_to(ROOT)))
   video=f.suffix.lower() in ('.mp4','.mov','.webm','.mkv')
   if video:
    v=probe(f)[0];t['size']=[v['width'],v['height']]
    if 'excerpt' not in t:t['seconds']=float(v.get('duration',t['seconds']))
   else:
    with Image.open(f) as im:t['size']=list(im.size)
    if group=='mobile' and t['size'][1]>t['size'][0] and len(t['title'])<52 and len(t['caption'])<110:
     if (prev and prev[0]==t['chapter']) or t.get('focus')!=None:
      prior=prev[1] if prev else None
      pair=digest(f)+(digest(prior) if prior else '')
      if pair not in focus_map:focus_map[pair]=focus(f,prior)
      t.setdefault('focus',focus_map[pair])
   t['video']=video
   prev=t['chapter'],f
   if select(t):shots.append(refine(polish(t)))
 dump(memo,focus_map)
 pickups(shots)
 seq=[]
 for i,(name,desc,topic) in enumerate(chapters,1):
  group=[x for x in shots if x['chapter']==i]
  if not group and i not in (1,24):continue
  seq.append(dict(kind='title',chapter=i,ids=[],title=name,caption=desc,seconds=6 if i in (1,24) else 4.5,role='Club'))
  if i==1:seq.extend(prologue(shots))
  seq.extend(sequence(group))
 add_documents(seq)
 start=0
 for t in seq:
  t['frames']=round(t['seconds']*FPS); t['start']=start;start+=t['frames'];t['end']=start
 return references(seq)
def preview(t):
 if t['kind']=='document':return card(t),[]
 if t['kind']=='title':return titlecard(t['chapter']),[]
 if t['video']:return layout(t)
 with Image.open(source(t)) as screen:return layout(t,screen.convert('RGB'))
def encode(t,path):
 n=t['frames'];art,boxes=preview(t)
 with tempfile.TemporaryDirectory(dir=CACHE) as tmp:
  img=Path(tmp)/'plate.bmp'; art.save(img)
  args=['-framerate',30,'-i',img]
  if t.get('video'):
   x,y,w,h=boxes[0]
   args+=['-threads',2,'-ss',t.get('excerpt',0),'-i',source(t)]
   filters=f'[0:v]format=yuv420p,tpad=stop_mode=clone:stop={n}[plate];[1:v]fps=30,setsar=1,format=yuv420p,tpad=stop_mode=clone:stop=3'
   if t.get('zoom'):
    bx,by,bw,bh=boxes[1];ow,oh=t['size']
    ch=round(ow*bh/bw/2)*2;cy=min(oh-ch,max(0,int(oh*t['zoom']-ch/2)))
    filters+=f',split[all][area];[area]crop={ow}:{ch}:0:{cy},scale={bw}:{bh}:flags=lanczos[detail];[all]scale={w}:{h}:flags=lanczos[v];[plate][v]overlay={x}:{y}:shortest=1[full];[full][detail]overlay={bx}:{by}:shortest=1'
   else:filters+=f',scale={w}:{h}:flags=lanczos[v];[plate][v]overlay={x}:{y}:shortest=1'
   args+=['-filter_complex',filters]
  elif t['kind'] in ('title','document'):
   dx='(1-cos(PI*n/'+str(n)+'))*27'
   args+=['-vf',f'format=yuv420p,tpad=stop_mode=clone:stop={n},crop=1920:1080:{dx}:26:exact=1']
  else:
   # La légende glisse brièvement, la capture reste fixe et parfaitement lisible.
   web=t['size'][0]/t['size'][1]>=1.15 and not t.get('detail')
   x,y,w,h=boxes[0]
   bw=1920 if web else (1000 if x>955 else 1056)
   bx=0 if web or x>955 else 864
   bh=132 if web else 1080
   args+=['-filter_complex',f'[0:v]format=yuv420p,tpad=stop_mode=clone:stop=13,split[bg][a];[a]crop={bw}:{bh}:{bx}:0[c];[bg]drawbox=x={bx}:y=0:w={bw}:h={bh}:color=0x0a151c:t=fill[b];[b][c]overlay=x={bx}:y=16*pow(max(0\\,1-n/11)\\,3):shortest=1,tpad=stop_mode=clone:stop={n}']
   if t.get('tap'):
    a,b=t.get('tap');x0,y0,x1,y1=t.get('detail',[0,0,*t['size']])
    if x0<=a<x1 and y0<=b<y1:
     cx=x+round((a-x0)*w/(x1-x0));cy=y+round((b-y0)*h/(y1-y0))
     ring=Image.new('RGBA',(92,92));pen=ImageDraw.Draw(ring)
     pen.ellipse((6,6,86,86),fill=(255,148,86,55),outline=(255,148,86,240),width=4)
     pen.ellipse((33,33,59,59),fill='#ffffffee',outline='#13252e',width=2)
     dot=Path(tmp)/'tap.png';ring.save(dot)
     primary=args.pop();args.pop()
     args+=['-i',dot,'-filter_complex',primary+f'[frame];[1:v]format=rgba,tpad=stop_mode=clone:stop=24,fade=t=in:d=0.16:alpha=1,fade=t=out:st=0.48:d=0.18:alpha=1,setpts=PTS+{n-23}/30/TB[cursor];[frame][cursor]overlay={cx-46}:{cy-46}:eof_action=pass']
  out=Path(tmp)/'out.mp4'
  ff(*args,'-frames:v',n,'-an','-c:v','libx264','-preset',os.getenv('HB_PRESET','veryfast'),'-crf',os.getenv('HB_CRF','15'),'-threads',2,'-g',60,'-r',FPS,'-pix_fmt','yuv420p','-video_track_timescale',30000,'-movflags','+faststart',out)
  v=probe(out)[0]
  assert int(v['nb_frames'])==n and (v['width'],v['height'])==FRAME and v['r_frame_rate']=='30/1',v
  out.replace(path)
def render(seq,only=None):
 if shutil.disk_usage(OUT).free<5*1024**3:raise IOError('Espace libre insuffisant')
 quality=os.getenv('HB_CRF','15')+os.getenv('HB_PRESET','veryfast')
 for t in seq:
  if only and t['chapter'] not in only:continue
  h=hashlib.sha256((json.dumps({k:v for k,v in t.items() if k not in ('start','end','clip','proof','ids')},sort_keys=True)+digest(source(t))+quality+'-r2').encode()).hexdigest()[:16]
  clip=CACHE/f"{t['chapter']:02}-{h}.mp4"; proof=PROOF/(clip.stem+'.jpg')
  if not clip.exists():
   print('▶',clip.name,t['title'],t['frames'],flush=True)
   encode(t,clip)
  if not proof.exists():ff('-ss',t['frames']/60,'-i',clip,'-frames:v',1,'-q:v',2,proof)
  t['clip']=str(clip.relative_to(OUT));t['proof']=str(proof.relative_to(OUT))
 dump(OUT/('edit-partial.json' if only else 'edit.json'),seq)
def tc(n):
 s,f=divmod(n,30);m,s=divmod(s,60);h,m=divmod(m,60)
 return f'{h:02}:{m:02}:{s:02}.{f:02}'
def concat(seq):
 assert all(t.get('clip') for t in seq)
 playlist=OUT/'reel.ffconcat'; playlist.write_text('ffconcat version 1.0\n'+''.join("file '"+t['clip']+"'\n" for t in seq))
 meta=OUT/'chapters.ffmeta'; txt=';FFMETADATA1\ntitle=HollyBike · La route du Galibier\nartist=HollyBike\n'
 for i,(name,*_) in enumerate(chapters,1):
  shots=[t for t in seq if t['chapter']==i]
  if shots:txt+=f"[CHAPTER]\nTIMEBASE=1/30\nSTART={shots[0]['start']}\nEND={shots[-1]['end']}\ntitle={i:02} · {name}\n"
 meta.write_text(txt)
 ff('-f','concat','-safe',0,'-i',playlist,'-i',meta,'-map','0:v','-map_metadata',1,'-map_chapters',1,'-c:v','copy','-movflags','+faststart',FINAL/'HollyBike-Presentation-Silencieuse.mp4')
if __name__=='__main__':
 seq=build(); print(len(seq),'plans',tc(seq[-1]['end']))
 if 'plan' in sys.argv: dump(OUT/'plan.json',seq)
 else:
  select={int(v) for v in sys.argv[1:] if v.isdigit()}
  render(seq,select)
  if not select and 'concat' in sys.argv:concat(seq)
