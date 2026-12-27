"""One video stream for every soundtrack. Independent per-chapter encodes of the audio."""
from movie import *
import re,unicodedata
prefix='HollyBike-Presentation-'
silent=FINAL/(prefix+'Silencieuse.mp4')
def slug(title):
 return re.sub('[^a-z0-9]+','-',unicodedata.normalize('NFKD',title.lower()).encode('ascii','ignore').decode()).strip('-')
def checked(file,frames,*,audio=True,chapters=0):
 streams=probe(file)
 v=next(x for x in streams if x['codec_type']=='video')
 assert (v['width'],v['height'],v['r_frame_rate'],int(v['nb_frames']))==(*FRAME,'30/1',frames),(file,v,frames)
 assert abs(float(v['duration'])-frames/30)<.001,(file,v)
 a=[x for x in streams if x['codec_type']=='audio']
 assert len(a)==int(audio)
 if a:
  assert a[0]['channels']==2 and a[0]['sample_rate']=='48000' and abs(float(a[0]['duration'])-frames/30)<.024,(file,a)
 if chapters:
  meta=json.loads(sp.check_output(['ffprobe','-v','error','-show_chapters','-of','json',file]))['chapters']
  assert len(meta)==chapters,(file,len(meta))
 return streams
def vhash(f):
 return sp.check_output(['ffmpeg','-v','error','-i',f,'-map','0:v:0','-c:v','copy','-f','hash','-hash','sha256','-']).decode().strip()
def stale(path,mtime,n,chapters=0):
 if not path.is_file() or path.stat().st_mtime<mtime:return True
 try:checked(path,n,chapters=chapters)
 except (AssertionError,sp.CalledProcessError,StopIteration,KeyError,ValueError):return True
 return False
def make():
 seq=read(OUT/'edit.json')
 total=seq[-1]['end']; info={}
 info[silent.name]=checked(silent,total,audio=False,chapters=24)
 sha=vhash(silent)
 print('Vidéo',sha,tc(total),flush=True)
 for name,stem in [('Client','soundtrack-client'),('Complete','soundtrack'),('Sans-Musique','sound-effects'),('Master','soundtrack')]:
  master=name=='Master'
  out=FINAL/(prefix+name+('.mov' if master else '.mp4'))
  audio=FINAL/(stem+'.wav')
  if stale(out,max(silent.stat().st_mtime,audio.stat().st_mtime),total,24):
   ff('-i',silent,'-i',audio,'-map','0:v:0','-map','1:a:0','-map_metadata','0','-map_chapters','0','-c:v','copy',*(['-c:a','pcm_s24le'] if master else ['-c:a','aac','-aac_coder','fast','-b:a','256k']),'-movflags','+faststart',out)
  info[out.name]=checked(out,total,chapters=24)
  assert vhash(out)==sha,out
  print(out.name,out.stat().st_size,flush=True)
  if name=='Client':
   portable=FINAL/'HollyBike-Full-HD.mp4'
   if not portable.exists():portable.hardlink_to(out)
   elif not portable.samefile(out):shutil.copyfile(out,portable)
 folder=FINAL/'chapitres';folder.mkdir(exist_ok=True)
 for i,(name,*_) in enumerate(chapters,1):
  shots=[s for s in seq if s['chapter']==i]
  start=shots[0]['start']; n=shots[-1]['end']-start
  playlist=OUT/f'chapitre-{i:02}.ffconcat'
  playlist.write_text('ffconcat version 1.0\n'+''.join("file '"+t['clip']+"'\n" for t in shots))
  out=folder/f'{i:02}-{slug(name)}.mp4'
  if stale(out,max((FINAL/'soundtrack.wav').stat().st_mtime,silent.stat().st_mtime),n):
   ff('-f','concat','-safe',0,'-i',playlist,'-ss',start/30,'-t',n/30,'-i',FINAL/'soundtrack.wav','-map','0:v:0','-map','1:a:0','-c:v','copy','-c:a','aac','-aac_coder','fast','-b:a','256k','-movflags','+faststart','-metadata','title='+name,out)
  info[str(out.relative_to(FINAL))]=checked(out,n)
  print(out.name,tc(n),flush=True)
 ff('-i',FINAL/'soundtrack.wav','-c:a','libmp3lame','-q:a',2,FINAL/'soundtrack.mp3')
 dump(OUT/'streams.json',dict(video=sha,files=info))
if __name__=='__main__':make()
