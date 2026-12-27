"""Montage multipiste à 1 600 échantillons par image, sans boucle musicale."""
from inventory import *
from analyze_audio import levels,sources
import os,math,shutil,subprocess
os.environ['OPENBLAS_NUM_THREADS']='1'
import numpy as np,soundfile as sf
from scipy import signal
from contextlib import ExitStack
R=48000; N=1600
RAW_AUDIO=OUT/'audio/raw'
CUE=FINAL/'pistes'
AMBIENCE=FINAL/'ambiances'
FX=FINAL/'effets'
# Les longues fins silencieuses et les interruptions de prise sont coupées.
cuts={'11b-alpes':[(0,59)],'08b-viree':[(1,57),(63,149)],'06c-vallees':[(0,58),(61,164)],'03-bureau':[(0,59),(93,148)],'08-depart':[(0,58),(65,146)],'09b-groupe':[(0,94)],'10b-solo':[(0,57),(91,131)],'11-album':[(0,29),(34,55),(61,81),(99,120)],'13b-entretien':[(0,119)],'14-retour':[(1,56),(71,119)],'15-signature':[(0,10)]}
def envelope(length,seconds):
 return np.sin(np.linspace(0,np.pi/2,min(length,int(seconds*R)),dtype=np.float32))[:,None]
def trim(name,parts):
 with sf.SoundFile(RAW_AUDIO/(name+'.wav')) as src:
  dest=None
  for a,b in parts:
   src.seek(int(a*R));buf=src.read(round((b-a)*R),dtype='float32')
   if dest is None:dest=buf;continue
   ramp=envelope(len(buf),2.5)
   dest[-len(ramp):]*=ramp[::-1];dest[-len(ramp):]+=ramp*buf[:len(ramp)]
   dest=np.concatenate([dest,buf[len(ramp):]])
  return dest
def plan(seq,stats):
 dur=seq[-1]['end'];music=[]
 for key in sorted(k for k in stats if k[0].isdigit()):
  parts=cuts.get(key,[(0,stats[key]['seconds'])])
  n=round((sum(b-a for a,b in parts)-(len(parts)-1)*2.5)*30)
  music.append(dict(track=key,parts=parts,length=n))
 # Caler les fondus sur des coupes du montage, en favorisant les chapitres.
 last=music.pop();last.update(start=dur-last['length'],end=dur)
 overlap=min(83,(sum(m['length'] for m in music)-last['start'])//len(music))
 if overlap<33:raise ValueError('Compléter la bande originale avant montage')
 stretch=(last['start']+len(music)*overlap)/sum(m['length'] for m in music)
 if not .65<stretch<=1:raise ValueError(('Durée du programme musical',stretch))
 start=0; ideal=0
 for j,m in enumerate(music):
  ideal+=stretch*m['length']-overlap
  earliest=last['start']-sum(x['length']-overlap for x in music[j+1:])
  latest=start+m['length']-overlap
  boundaries=[s for s in seq if max(start+.65*m['length'],earliest)<=s['start']<=latest]
  if j==len(music)-1:end=last['start']
  elif boundaries:end=min(boundaries,key=lambda s:abs(s['start']-ideal)-(220 if s['kind']=='title' else 26 if s.get('video') else 0))['start']
  else:end=int(max(earliest,min(latest,ideal)))
  m.update(start=round(start),end=round(end+overlap))
  assert 0<m['end']-m['start']<=m['length'],m
  start=end
 music.append(last)
 for m in music:
  m['name']=m['track'];m['fadeIn']=.14 if m==music[0] else overlap/30;m['fadeOut']=.45 if m==last else overlap/30
  m['gain']=(-15.45 if m!=last else -16)-stats[m['track']]['LUFS']
  m['chapter']=next(s['chapter'] for s in seq if s['start']<=m['start']<s['end'])
 return music
def stereo_effects():
 # Texture de pression, souffle de déplacement et ponctuation de validation.
 rng=np.random.default_rng(745)
 for name,dur,hz,speed in [('contact',.14,520,45),('glisse',.46,1900,10),('validation',.41,805,11),('repere',.52,590,9),('page',.64,950,7)]:
  t=np.arange(round(R*dur))/R
  noise=signal.sosfilt(signal.butter(2,[max(140,hz-350),hz+840],fs=R,btype='bandpass',output='sos'),rng.normal(size=t.size))
  if name in ('glisse','page'):
   raw=noise*np.sin(np.pi*t/dur)**2
  else:
   raw=(np.sin(2*np.pi*t*hz*(1+.04*np.exp(-30*t)))+.35*noise+.23*np.sin(2.01*2*np.pi*t*hz))*(1-np.exp(-420*t))*np.exp(-speed*t)
  y=np.column_stack([raw,np.roll(raw,8)])
  sf.write(FX/(name+'.wav'),y*(.74/np.max(np.abs(y))),R,subtype='PCM_24')
def make_effects(seq,stats):
 events=[]
 def place(name,frame,db,why,pan=0,duration=None,offset=0):
  if name in stats:
   length=stats[name]['seconds']-offset; norm=stats[name]['dBTP']
  else:length=sf.info(FX/(name+'.wav')).duration;norm=-2.6
  if duration: length=min(length,duration)
  frame=max(0,round(frame))
  events.append(dict(name=name,start=frame,end=min(seq[-1]['end'],frame+int(length*30)),gain=db-norm,pan=pan,offset=offset,why=why))
 def at(ch):return next(s['start'] for s in seq if s['chapter']==ch)
 place('engine',0,-15,'Départ des motos sur la route de montagne')
 place('altitude',0,-26,'Ouverture sur le massif',duration=14)
 for ch,offset in [(3,3),(9,20),(17,7),(21,30)]:
  place('village',at(ch),-25,'Rencontre au village',duration=16,offset=offset)
 for ch,offset in [(8,19),(10,32),(18,1),(24,49)]:
  place('altitude',at(ch),-26,'Ouverture sur le paysage',duration=19,offset=offset)
 place('motorcycle',at(13)-20,-16,'Approche des lacets',duration=17)
 place('motorcycle',at(14),-20,'Reprise du groupe',duration=10,offset=13)
 for j,s in enumerate(seq):
  info=s['title'];f=s['start']
  if s['kind']=='title' and s['chapter'] in (2,4,8,11,15,20,22):place('page',f,-27,info,(-1)**j*.48)
  if s.get('tap') and j%2==0:place('contact',s['end']-16,-23,info,.22)
  if s['kind']=='film':
   place('altitude',f+250,-25,'Vue sur le relief',duration=37,offset=8)
   for t in (18.7,23.8,33.4):place('shutter',f+30*t-27,-21,'Photo sur le parcours',-.12,1.4)
  elif s['chapter']==17 and ('photo' in info.lower() or 'souvenir' in info.lower()) and j%3==0:place('shutter',f-24,-21,info,duration=1.5)
  elif s['kind']=='maps' and s.get('video'):place('glisse',f,-22,info,.38)
  elif any(term in info.lower() for term in ('est enregistr','confirmée','à jour','enregistrée','est publiée','son club,','le trajet rejoint')):place('validation',f+4,-22,info)
  elif s['chapter']==15 and s.get('file')=='15-a01.png':place('repere',f+3,-21,info)
 return sorted(events,key=lambda e:e['start'])
def prepare():
 for folder in (AMBIENCE,FX,CUE):folder.mkdir(parents=True,exist_ok=True)
 stats=sources()
 for key in stats:
  dest=CUE if key[0].isdigit() else AMBIENCE if key in ['village','altitude'] else FX
  path=dest/(key+'.wav')
  if path.exists() and dest!=CUE:continue
  if path.exists() and dest==CUE:
   parts=cuts.get(key,[(0,stats[key]['seconds'])])
   if abs(sf.info(path).duration-(sum(b-a for a,b in parts)-2.5*(len(parts)-1)))<.001:continue
  if dest==CUE:
   snd=trim(key,cuts.get(key,[(0,stats[key]['seconds'])]))
   sf.write(path,snd,R,subtype='PCM_24')
  else:shutil.copyfile(RAW_AUDIO/path.name,path)
 stereo_effects()
 return stats
def ceiling(a):
 # Limiteur progressif au-dessus de -6 dB, marge pour le codage AAC.
 high=np.abs(a)>.50
 a[high]=np.sign(a[high])*(.50+.178*np.tanh((np.abs(a[high])-.50)/.178))
 return a
def mix(path=OUT/"edit.json"):
 stats=prepare();seq=read(path)
 total=seq[-1]['end'];music=plan(seq,stats);effects=make_effects(seq,stats)
 dump(FINAL/'audio-timeline.json',dict(fps=30,rate=R,frames=total,music=music,effects=effects,navigation=[],shots=[{k:s.get(k) for k in ('chapter','start','end','title','tap','video')} for s in seq]))
 print('Montage du son',total/30,'s',len(effects),'ponctuations',[(m['name'],m['chapter']) for m in music],flush=True)
 with ExitStack() as stack:
  for e in music+effects:
   folder=CUE if 'track'in e else AMBIENCE if e['name'] in ('altitude','village') else FX
   e['src']=stack.enter_context(sf.SoundFile(folder/(e['name']+'.wav')))
   e['src'].seek(round(R*e.get('offset',0)))
  def write(name):
   return stack.enter_context(sf.SoundFile(FINAL/(name+'.wav'),'w',samplerate=R,channels=2,subtype='PCM_24'))
  score,fx,voice,cinema,client=[write(key) for key in ['music','sound-effects','navigation-audio','soundtrack','soundtrack-client']]
  # EQ de présence plus discrète pour laisser la parole au présentateur.
  eq=signal.butter(2,[720,3600],btype='bandpass',fs=R,output='sos')
  state=np.zeros((len(eq),2,2))
  for pos in range(0,total,90):
   end=min(pos+90,total);length=(end-pos)*N
   beds=np.zeros((length,2),np.float32);details=np.zeros_like(beds)
   duck=np.ones(length,np.float32)
   for e in effects+music:
    a=max(pos,e['start']);b=min(end,e['end'])
    if a>=b: continue
    x=(a-pos)*N;y=(b-pos)*N
    samples=e['src'].read(y-x,dtype='float32',always_2d=True)
    if len(samples)<y-x:samples=np.pad(samples,((0,y-x-len(samples)),(0,0)))
    t=np.arange(y-x,dtype=np.float32)/R+(a-e['start'])/30
    dur=(e['end']-e['start'])/30
    ambient=e['name'] in ('village','altitude','motorcycle')
    intro=e.get('fadeIn',1.8 if ambient else .012)
    outro=e.get('fadeOut',3.3 if ambient else .22 if dur>1 else .018)
    gain=(10**(e['gain']/20))*np.sin(np.minimum(1,t/intro)*np.pi*.5)*np.sin(np.minimum(1,(dur-t)/outro)*np.pi*.5)
    pan=e.get('pan',0);samples*=gain[:,None];samples[:,0]*=1-pan*.6;samples[:,1]*=1+pan*.6
    if 'track'in e:beds[x:y]+=samples
    else:
     details[x:y]+=samples
     if e['name'] in ('engine','motorcycle','repere'):
      duck[x:y]*=1-.28*np.sin(t*np.pi/dur)**2
   beds*=duck[:,None]
   score.write(ceiling(beds.copy()));fx.write(details);voice.write(np.zeros_like(details))
   cinema.write(ceiling(beds+details))
   middle,state=signal.sosfilt(eq,beds,axis=0,zi=state)
   client.write(ceiling((beds-.20*middle)*.49+details*.42))
   if pos%4500==0:print('Mix',pos//30,'s',flush=True)
if __name__=='__main__':
 import sys
 if 'prepare'in sys.argv:prepare()
 else:mix()
