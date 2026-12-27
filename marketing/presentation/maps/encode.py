"""Conform WebView sequences. HUD is the transparent native GuidePanel render from
the very same GuideMapFrames.next() call. Never interpolate invalid camera positions.
"""
import json,shutil,subprocess,sys
from pathlib import Path
src=Path(__file__).resolve().parent
repo=src.parents[2]
out=repo/'marketing/output/presentation-client/raw/maps'
exe=lambda name:shutil.which(name) or str(repo/'marketing/.cache/bin'/name)
def check(path):
 return json.loads(subprocess.check_output([exe('ffprobe'),'-v','error','-select_streams','v','-show_entries','stream=duration,width,height,nb_frames','-of','json',path]))['streams'][0]
def encode(stem,n,fps):
 path=out/(stem+'.mp4')
 for i in range(n):
  assert (out/stem/f'{i:04d}.jpg').stat().st_size>10000,(stem,i)
 args=['-framerate',str(fps),'-reinit_filter','0','-i',str(out/stem/'%04d.jpg')]
 if stem=='guide':
  assert n==7*len(json.load(open(out/'guidance.json')))
  args+=['-framerate','30/7','-i',str(out/'hud/%03d.png'),'-filter_complex','[0:v]scale=828:1596:flags=lanczos[base];[base][1:v]overlay=0:0:format=auto,fps=30,format=yuv420p']
 elif stem=='radar':
  args+=['-vf','crop=640:916:(iw-640)/2:(ih-916)/2,fps=30,format=yuv420p']
 else:
  args+=['-vf','scale=trunc(iw/2)*2:trunc(ih/2)*2:flags=lanczos,fps=30,format=yuv420p']
 subprocess.run([exe('ffmpeg'),'-loglevel','error','-y','-threads','2',*args,'-frames:v',str(round(30*n/fps)),'-an','-c:v','libx264','-threads','2','-preset','veryfast','-crf','15','-movflags','+faststart',path],check=True)
 info=check(path)
 assert abs(float(info['duration'])-n/fps)<.04,info
 print(path.name,info)
def index():
 keys={i['id'] for i in json.loads((src/'audit.json').read_text())}
 shots=[]
 for line in (src/'shots.txt').read_text().splitlines():
  if not line or line.startswith('#'):continue
  name,chapter,role,title,caption,ids,duration=line.split('|')
  ids=['map.'+i for i in ids.split()]
  assert set(ids)<=keys,ids
  path=out/name
  if not path.exists():continue
  if name.endswith('.mp4'):
   seconds=float(check(path)['duration'])
   assert abs(seconds-float(duration))<.04,(name,seconds,duration)
  else: seconds=float(duration)
  shots.append(dict(file=name,chapter=int(chapter),role=role,title=title,caption=caption,ids=ids,seconds=seconds))
 tmp=out/'index.tmp'
 tmp.write_text(json.dumps(shots,ensure_ascii=False,indent=2)+'\n')
 tmp.replace(out/'index.json')
 print('indexed',len(shots),'shots')
if __name__=='__main__':
 if len(sys.argv)>1:encode(sys.argv[1],int(sys.argv[2]),float(sys.argv[3]))
 index()
