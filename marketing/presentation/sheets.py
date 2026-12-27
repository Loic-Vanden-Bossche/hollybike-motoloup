"""Planche numérotée, une image issue de chaque plan encodé."""
from movie import *
def sheet(seq,folder,prefix='plan',per=16,cols=4):
 folder.mkdir(exist_ok=True,parents=True)
 for n in range(0,len(seq),per):
  a=seq[n:n+per]; contact=Image.new('RGB',(cols*392,math.ceil(len(a)/cols)*248),BASE);d=ImageDraw.Draw(contact)
  for j,shot in enumerate(a):
   x=392*(j%cols);y=248*(j//cols)
   with Image.open(shot) as im:contact.paste(im.resize((388,218),Image.Resampling.LANCZOS),(x,y))
   text(d,x+6,y+224,f'{n+j+1}   {shot.stem}',16,650,MINT)
  contact.save(folder/f'{prefix}-{n//per:02}.jpg',quality=90)
if __name__=='__main__':sheet(sorted(PROOF.glob('*.jpg')),OUT/'previews')
