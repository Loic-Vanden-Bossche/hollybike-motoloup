"""Audit du flux monté et des pistes, y compris les raccords et le repli mono."""
from package import *
import numpy as np, soundfile as sf
from analyze_audio import levels
from io import BytesIO

def colour():
 # Trois photogrammes du fichier de projection par chapitre, aux limites exactes.
 seq=read(OUT/'edit.json')
 mp4=FINAL/(prefix+'Client.mp4')
 for batch in range(6):
  canvas=Image.new('RGB',(3*448,4*272),BASE)
  draw=ImageDraw.Draw(canvas)
  for row in range(4):
   ch=batch*4+row+1
   sub=[s for s in seq if s['chapter']==ch]
   first=sub[0]['start'];last=sub[-1]['end']-1
   for col,f in enumerate([first,(first+last)//2,last]):
    cmd=['ffmpeg','-nostdin','-v','error','-threads','1','-filter_threads','1',
         '-ss',str(max(0,(f-.15)/30)),'-i',mp4,'-frames:v','1','-vf','scale=448:252',
         '-vcodec','png','-f','image2pipe','-']
    with Image.open(BytesIO(sp.check_output(cmd))) as shot:canvas.paste(shot,(448*col,272*row))
    text(draw,448*col+5,272*row+254,f'{ch:02} · {tc(f)}',12,600,MINT)
  canvas.save(OUT/'previews'/f'projection-{batch}.jpg',quality=92)

def video(path=silent):
 seq=read(OUT/'edit.json');n=seq[-1]['end']
 w,h=160,90
 stats=np.empty((n,4),dtype='float32')
 # Chaque lot complet est réutilisable si le décodage est interrompu.
 # Les plans commencent aux images clés, le décalage évite un arrondi à la suivante.
 cache=OUT/'qa'/'decodage'
 cache.mkdir(parents=True,exist_ok=True)
 key=hashlib.sha256((digest(__file__)+digest(OUT/'edit.json')+str(path.stat().st_mtime_ns)).encode()).hexdigest()[:16]
 previous=None;motion=[];screen=[];samples={};proc=None
 for start in range(0,len(seq),48):
  stop=min(start+48,len(seq));first=seq[start]['start'];last=seq[stop-1]['end']
  dest=cache/f'{key}-{start}.npz'
  if dest.exists():
   with np.load(dest,allow_pickle=False) as block:
    stats[first:last]=block['stats']
    previous=block['previous']
    screen+=json.loads(str(block['screen']))
    for j,images in enumerate(block['cuts'],start):
     samples[j]=[Image.fromarray(img).convert('RGB') for img in images]
    motion.extend((str(label),Image.fromarray(img).convert('RGB')) for label,img in zip(block['labels'],block['motion']))
   continue
  if proc is None:
   proc=sp.Popen(['ffmpeg','-nostdin','-v','error','-xerror','-threads','2','-filter_threads','1','-ss',str(max(0,(first-.15)/30)),'-i',path,'-map','0:v:0','-an','-vf',f'scale={w}:{h}:flags=fast_bilinear,format=gray','-fps_mode','passthrough','-pix_fmt','gray','-f','rawvideo','-'],stdout=sp.PIPE)
  cursor=len(motion)
  for j in range(start,stop):
   t=seq[j]
   s=t['start'];end=t['end']
   checkpoints={0,6,13,(end-s)//2,end-s-13,end-s-1}
   if t.get('video'):checkpoints.update(range(0,end-s,30))
   for pos in range(s,end,60):
    count=min(60,end-pos)
    buf=proc.stdout.read(count*w*h)
    if len(buf)!=count*w*h:raise EOFError((pos,len(buf)))
    a=np.frombuffer(buf,np.uint8).reshape((count,h,w)).astype(np.int16)
    stats[pos:pos+count,0]=a.mean((1,2))
    stats[pos:pos+count,1]=a.std((1,2))
    stats[pos:pos+count,2]=np.abs(np.diff(a,axis=0,prepend=previous if previous is not None else a[:1])).mean((1,2))
    stats[pos:pos+count,3]=np.abs(np.diff(a,axis=2)).mean((1,2))
    previous=a[-1:]
    for f in sorted(checkpoints):
     if pos<=s+f<pos+count:
      sample=Image.fromarray(a[s+f-pos].astype('uint8')).convert('RGB')
      if f in (0,6,13,end-s-13,end-s-1):samples.setdefault(j,[]).append(sample)
      if t.get('video') and f%30==0:motion.append((tc(s+f),sample))
   if j%50==0:print('Inspection',j,tc(s),flush=True)
   d=stats[s+1:end,2]
   indices=np.flatnonzero(np.r_[True,d>.013,True])
   screen.append({'plan':j+1,'file':t.get('file',t['title']),'chapter':t['chapter'],'start':tc(s),'end':tc(end),'continuous':bool(t.get('video')),'longestHoldFrames':int(np.max(np.diff(indices))),'maxChange':round(float(d.max()),2),'medianChange':round(float(np.median(d)),3),'cut':float(stats[s,2]),'contrastMin':float(stats[s:end,1].min())})
  tmp=dest.with_suffix('.tmp')
  with tmp.open('wb') as out:
   np.savez(out,stats=stats[first:last],previous=previous,screen=json.dumps(screen[start:stop]),
            cuts=np.array([[np.asarray(img.convert('L')) for img in samples[k]] for k in range(start,stop)]),
            motion=np.array([np.asarray(img.convert('L')) for _,img in motion[cursor:]]),
            labels=np.array([label for label,_ in motion[cursor:]]))
  tmp.replace(dest)
  print('Lot vérifié',stop,tc(last),flush=True)
 if proc is not None:assert not proc.stdout.read(1) and proc.wait()==0
 for start in range(0,len(samples),24):
  poster=Image.new('RGB',(w*5+100,24*(h+1)),BASE);d=ImageDraw.Draw(poster)
  for i in range(start,min(start+24,len(samples))):
   y=(i-start)*(h+1)
   text(d,4,y+12,tc(seq[i]['start'])[3:],15,620,MINT)
   text(d,4,y+42,'Plan '+str(i+1),14,540,INK)
   for k,img in enumerate(samples[i]):poster.paste(img,(100+k*w,y))
  poster.save(OUT/'previews'/f'raccords-{start//24:02}.jpg',quality=84)
 if motion:
  poster=Image.new('RGB',(w*10,math.ceil(len(motion)/10)*(h+20)),BASE);d=ImageDraw.Draw(poster)
  for k,(time,img) in enumerate(motion):
   x=k%10*w;y=k//10*(h+20);poster.paste(img,(x,y));text(d,x,y+h+2,time,13,580,MINT)
  poster.save(OUT/'previews'/'mouvement.jpg',quality=89)
 np.save(OUT/'frames.npy',stats)
 summary=dict(frames=n,black=int((stats[:,0]<6).sum()),white=int((stats[:,0]>247).sum()),flat=int((stats[:,1]<4).sum()),brightness=[float(stats[:,0].min()),float(stats[:,0].max())],edgeMin=float(stats[:,3].min()),stills=[x['file'] for x in screen if x['continuous'] and x['longestHoldFrames']>30],plans=screen)
 print({k:v for k,v in summary.items() if k!='plans'})
 dump(OUT/'video-qa.json',summary)

def audio(part="all"):
 from scipy import signal
 seq=read(OUT/'edit.json');stats={}
 if part=='encoded':stats=read(OUT/'audio-qa.json')
 for key in (() if part=='encoded' else ('soundtrack','soundtrack-client','sound-effects','music','navigation-audio')):
  f=FINAL/(key+'.wav')
  i=sf.info(f)
  assert i.samplerate==48000 and i.frames==seq[-1]['end']*1600 and i.subtype=='PCM_24' and i.channels==2
  total=mono=small=peak=0;gaps=[]
  sos=signal.butter(2,[280,6500],fs=48000,btype='bandpass',output='sos')
  for k,s in enumerate(sf.blocks(f,blocksize=48000,dtype='float32')):
   peak=max(peak,float(np.max(np.abs(s))));m=s.mean(axis=1)
   total+=np.sum(s*s,dtype='float64')*.5
   energy=float(np.sum(m*m));mono+=energy
   small+=np.sum(signal.sosfilt(sos,m)**2)
   if energy<.0001 and key.startswith('soundtrack'):gaps.append(k)
  assert peak<1
  stats[key]=dict(peak=peak,monoLossDB=round(float(10*np.log10(mono/total)),2) if total else None,smallSpeakerLossDB=round(float(10*np.log10(small/total)),2) if total else None,quietSeconds=gaps)
  if key.startswith('soundtrack'):stats[key].update(levels(f))
  dump(OUT/'audio-qa.json',stats)
  print(key,stats[key],flush=True)
 if part=='wav':return
 for name in ('Complete','Client','Sans-Musique'):
  f=FINAL/(prefix+name+'.mp4')
  stats[f.name]=levels(f);print(name,stats[f.name],flush=True);dump(OUT/'audio-qa.json',stats)
 for f in [*(FINAL/'chapitres').glob('*.mp4'),FINAL/'soundtrack.mp3',FINAL/(prefix+'Master.mov')]:
  ff('-xerror','-i',f,'-map','0:a:0','-vn','-f','null','-')
 dump(OUT/'audio-qa.json',stats)
if __name__=='__main__':
 if 'audio'in sys.argv:audio(sys.argv[2] if len(sys.argv)>2 else 'all')
 elif 'colour' in sys.argv:colour()
 else:video()
