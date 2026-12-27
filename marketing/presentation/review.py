"""Planche chronologique des preuves après montage ou en cours de validation."""
from movie import *
def contact(seq,tag,cols=5,count=25,w=300):
 h=w*9//16
 target=OUT/'previews';target.mkdir(parents=True,exist_ok=True)
 for offset in range(0,len(seq),count):
  group=seq[offset:offset+count]
  out=Image.new('RGB',(cols*w,math.ceil(len(group)/cols)*(h+21)),BASE);d=ImageDraw.Draw(out)
  for i,t in enumerate(group):
   x=i%cols*w;y=i//cols*(h+21)
   if 'proof'in t:
    with Image.open(OUT/t['proof']) as a:
     a.draft('RGB',(w,h));out.paste(a.resize((w-1,h)),(x,y))
   else:continue
   text(d,x+4,y+h+3,str(offset+i+1)+' · '+t.get('file',t['title'])[:38],13,640,MINT)
  out.save(target/f'{tag}-{offset//count:02}.jpg',quality=90)
if __name__=='__main__':contact(read(OUT/(sys.argv[1]+'.json')),sys.argv[2])

def inspectable(seq):
 # Montage intermédiaire, uniquement pour repérer les cadrages à reprendre.
 quality=os.getenv('HB_CRF','15')+os.getenv('HB_PRESET','veryfast')
 for t in seq:
  h=hashlib.sha256((json.dumps({k:v for k,v in t.items() if k not in ('start','end','clip','proof','ids')},sort_keys=True)+digest(source(t))+quality+'-r2').encode()).hexdigest()[:16]
  clip=CACHE/f"{t['chapter']:02}-{h}.mp4"; proof=PROOF/(clip.stem+'.jpg')
  if proof.exists():t.update(proof=str(proof.relative_to(OUT)),clip=str(clip.relative_to(OUT)))
 dump(OUT/'working.json',seq)
 print(len([s for s in seq if s.get('proof')]),'plans montés')
 contact(seq,'check',cols=6,count=36,w=212)
