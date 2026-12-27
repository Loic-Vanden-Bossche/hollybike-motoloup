"""List frames needing visual review and render a contact sheet of each sequence."""
from encode import *
def verify(stem):
 frames=sorted([f for p in out.glob(stem+'-*.json') for f in json.load(open(p))], key=lambda x:x['i'])
 assert [f['i'] for f in frames]==list(range(len(frames))), 'Incomplete series'
 assert all(not f['forbidden'] for f in frames), 'Loading label'
 candidates=[f['i'] for f in frames if not f['loaded']]
 print('Review peripheral tile fetches',candidates[:16])
 print('Peak yaw change',max((abs((a['pose'][2]-b['pose'][2]+180)%360-180),a['i']) for a,b in zip(frames,frames[1:])))
 if stem=='guide':
  cues=[row['direction'] for i,row in enumerate(frames) if i==0 or row['direction']!=frames[i-1]['direction']]
  print('Maneuvers',cues)
  assert all(t['ready']and not t['failed'] for t in frames)
 if stem=='groupe': assert all(t['valid'] and t['people']==5 for t in frames)
 checkframes=candidates[:8]+[int((len(frames)-1)*j/11) for j in range(12)]
 select='+'.join(f'eq(n,{i})' for i in checkframes)
 subprocess.run([exe('ffmpeg'),'-loglevel','error','-y','-threads','2','-i',str(out/stem/'%04d.jpg'),'-vf',f"select='{select}',scale=165:-1,tile=5x4",'-frames:v','1',str(out/(stem+'-review.jpg'))],check=True)
if __name__=='__main__':verify(sys.argv[1])
