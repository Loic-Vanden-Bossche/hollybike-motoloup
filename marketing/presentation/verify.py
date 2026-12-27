"""Contrôles structurels du dossier hors ligne et création du kit de projection."""
from inventory import *
import re,zipfile,os,subprocess
from urllib.parse import unquote
def check_cuts(chapters,shots):
 # Les B-frames changent l’ordre des paquets, mais chaque instant doit exister une seule fois.
 for c in chapters:
  output=FINAL/c['file']
  lines=subprocess.check_output(['ffprobe','-v','error','-select_streams','v:0','-show_entries','packet=pts_time','-of','csv=p=0',output]).splitlines()
  stamps=sorted(float(s) for s in lines)
  total=sum(shots[k-1]['frames'] for k in c['shots'])
  assert len(stamps)==total and all(abs(t*30-i)<.002 for i,t in enumerate(stamps)),output
 for output in FINAL.glob('HollyBike-Presentation-*'):
  meta=json.loads(subprocess.check_output(['ffprobe','-v','error','-show_chapters','-of','json',output]))['chapters']
  for tag,c in zip(meta,chapters,strict=True):
   assert tag['tags']['title']==f"{c['chapter']:02} · {c['title']}",tag
   for number,bound in [(c['shots'][0],'start'),(c['shots'][-1],'end')]:
    assert abs(float(tag[bound+'_time'])*30-shots[number-1][bound])<.002,(output,c['title'],bound)
 print('Repères des cinq fichiers longs et cadence des chapitres validés.')
def inspect():
 seq=read(FINAL/'timeline.json')
 sound=read(FINAL/'audio-timeline.json')
 coverage=read(FINAL/'coverage-report.json')
 chapters=seq['chapters'];shots=seq['shots']
 assert len(chapters)==24 and seq['frames']==sound['frames']==shots[-1]['end']
 assert len(shots)==len(sound['shots'])
 check_cuts(chapters,shots)
 for i,s in enumerate(shots):
  assert s['shot']==i+1 and s['start']==(shots[i-1]['end'] if i else 0)
  assert s['end']==s['start']+s['frames'] and (FINAL/s['jpg']).is_file()
  assert s['start']==sound['shots'][i]['start'] and s['end']==sound['shots'][i]['end']
  assert (ROOT/s['source']).is_file() if 'source' in s else s['kind']=='title'
 for section in ['music','effects','navigation']:
  for cue in sound[section]:
   assert 0<=cue['start']<cue['end']<=seq['frames']
 assert sound['music'][0]['start']==0 and sound['music'][-1]['end']==seq['frames']
 assert all(x['end']>=y['start'] for x,y in zip(sound['music'],sound['music'][1:]))
 html=(FINAL/'index.html').read_text()
 data=json.JSONDecoder().raw_decode(html.split('const data=',1)[1])[0]
 assert len(data['chapters'])==24 and len(data['features'])==coverage['total']['verified']
 for k in ('chapters','shots','features'):
  for e in data[k]:assert (FINAL/e['jpg']).is_file() and e['sec']<data['duration']
 assert not re.search(r'(src|href)="https?://|\bfetch\(',html)
 for f in (FINAL/'Guide-Presentation-Client.md',FINAL/'Sommaire-Chapitres.md',FINAL/'Fonctionnalites-Demontrees.md',FINAL/'credits.md',FINAL/'README.md',FINAL/'sound-design.md'):
  for ref in re.findall(r'\]\(([^)]+)\)',f.read_text()):
   if ref.startswith('https://'):continue
   path=FINAL/unquote(ref.split('#')[0])
   assert path.is_file(),(f,path)
 for r in coverage['objectives']:
  if r['status']=='vérifiée':assert r['proofs']
  else:assert r.get('reason')
  for p in r['proofs']:
   s=shots[p['shot']-1]
   assert r['id'] in s['ids'] and s['start']<=p['firstFrame']<p['endExclusive']<=s['end']
   assert (FINAL/p['image']).is_file()
 assert not list(FINAL.rglob('*.dat'))
 print('Galerie, documents, preuves et synchronisation validés.')
def archive():
 # Le kit suffit pour projeter les quatre versions hors ligne. Les WAV et le MOV restent dans final.
 target=OUT/'HollyBike-Projection.zip'
 temp=target.with_suffix('.tmp')
 with zipfile.ZipFile(temp,'w',compression=zipfile.ZIP_STORED) as z:
  z.writestr('HollyBike/LISEZ-MOI.txt',(
   'HollyBike · La route du Galibier\n\n'
   'Extrayez tout le dossier avant la réunion. Ouvrez index.html dans un navigateur compatible MP4. '
   'Les vidéos, les images et les notes fonctionnent hors connexion.\n\n'
   'Choisissez Présentation orale si vous commentez le film. Sélectionnez Cinéma pour une diffusion autonome. '
   'Le plein écran affiche la vidéo seule.\n\n'
   'Pour une lecture directe, ouvrez HollyBike-Presentation-Client.mp4. '
   'Les 24 fichiers du dossier chapitres incluent le mix cinéma.\n\n'
   'Les vues utilisent des données de démonstration. Consultez Limites.md avant la réunion et conservez les crédits avec le film.\n'))
  for path in sorted(FINAL.rglob('*')):
   rel=path.relative_to(FINAL)
   if not path.is_file():continue
   if rel.parts[0] in ('assets','captures','sources','chapitres','extraits') or (path.parent==FINAL and (path.name.startswith('HollyBike-Presentation-') and path.suffix=='.mp4' or path.suffix=='.jpg' or path.name in ['index.html','coverage-report.json','coverage-matrix.md','credits.md','Sommaire-Chapitres.md','Guide-Presentation-Client.md','Fonctionnalites-Demontrees.md','Limites.md'])):
    z.write(path,'HollyBike/'+str(rel))
 with zipfile.ZipFile(temp) as z:
  assert 'HollyBike/index.html' in z.namelist()
  assert sum(n.startswith('HollyBike/HollyBike-Presentation-') for n in z.namelist())==4
  assert z.testzip() is None
 os.replace(temp,target)
 print('Kit validé',target.stat().st_size)
if __name__=='__main__':
 inspect()
 archive()
