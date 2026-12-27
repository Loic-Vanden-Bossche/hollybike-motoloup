"""Habillage 16/9. Aucun composant de l'application n'est redessiné."""
from inventory import *
from PIL import Image,ImageFont,ImageDraw,ImageOps,ImageFilter
from functools import lru_cache
import math
BRAND=read(ROOT/'marketing/assets/brand.json')
C=BRAND['dark']
MINT,INK,COPPER,BASE,MUTED=[C[x] for x in ('accent','ink','copper','base','muted')]
DATA=ROOT/'marketing/output/club/20261227-022140-cartes'
PHOTOS=[item for group in read(DATA/'credits.json').values() for item in group]
# Noms stables dans le manifeste de la campagne du club.
covers='809449 660299 104213 1408705 934537 640591 827062 150160 537409 716063 1335826 54864 559132 948906 56267 56484 767841 873340 809449 1329550 677376 120138 265015 50916'.split()
@lru_cache(maxsize=256)
def font(size,weight=650):
 f=ImageFont.truetype(str(ROOT/BRAND['font']),size)
 f.set_variation_by_axes([weight,0])
 return f
def text(d,x,y,s,size=32,weight=650,fill=INK,anchor='lt'):
 d.text((x,y),s,font=font(size,weight),fill=fill,anchor=anchor)
def lines(d,s,width,size=40,weight=650):
 out=[]
 for p in s.split('\n'):
  a=''
  for word in p.split():
   if a and d.textlength(a+' '+word,font(size,weight))>width:out.append(a);a=''
   a=(a+' '+word).strip()
  out.append(a)
 return out
def block(d,x,y,s,width,size=40,weight=650,fill=INK,maxrows=2,spacing=1.22):
 while size>18:
  ll=lines(d,s,width,size,weight)
  if len(ll)<=maxrows and max(d.textlength(t,font(size,weight)) for t in ll)<=width:break
  size-=1
 for line in ll:
  text(d,x,y,line,size,weight,fill);y+=round(size*spacing)
 return y
def logo(im,x,y,w=255,icon=True):
 if icon:
  a=Image.open(ROOT/BRAND['logo']).convert('RGBA')
  a=a.crop(a.getbbox());h=round(w*.27);a.thumbnail((h,h),Image.Resampling.LANCZOS)
  im.paste(a,(x,y),a);x+=h+round(w*.055);y+=h//2
 a=Image.open(ROOT/BRAND['wordmark']).convert('RGBA');a=a.crop(a.getbbox())
 a=a.resize((w,round(a.height*w/a.width)),Image.Resampling.LANCZOS)
 im.paste(a,(x,round(y-a.height/2)),a)
def photo(key):
 q=next((x for x in PHOTOS if x['file']==f'ride/{key}.jpg'),None)
 if not q:raise ValueError(key)
 return DATA/q['path']
def backdrop(i,key=None,dim=.8,reverse=False,delta=0):
 size=(1920+delta,1080+delta)
 im=Image.new('RGB',size,BASE)
 p=ImageOps.fit(Image.open(photo(key or covers[i-1])).convert('RGB'),size,method=Image.Resampling.LANCZOS)
 grad=Image.new('L',(256,1));grad.putdata([int(255*dim*(.075+.90*(x/255)**1.68)) for x in range(256)])
 if reverse: grad=ImageOps.mirror(grad)
 im.paste(p,(0,0),grad.resize(size))
 return im
def contours(im,x,y,factor=1):
 d=ImageDraw.Draw(im,'RGBA')
 for i in range(28):
  d.line([(x+t,int(y+factor*(100*math.sin(t/203+i*.023)+21*math.cos(t/82)+i*14-0.18*t))) for t in range(-1200,1250,4)],fill=(85,225,195,30-i//2),width=2)
def route(d,x,y,w,h):
 coords=read(ROOT/'packages/app/tool/studio/data/galibier.json')[::6]
 u,v,z=zip(*coords);a,b=min(u),min(v)
 pts=[(x+(p-a)*w/(max(u)-a),y+h-(q-b)*h/(max(v)-b)) for p,q in zip(u,v)]
 d.line(pts,fill='#0a151c',width=9,joint='curve');d.line(pts,fill=MINT,width=4,joint='curve')
 for (p,q),c in zip((pts[0],pts[-1]),(MINT,COPPER)):d.ellipse((p-10,q-10,p+10,q+10),c,BASE,4)
def titlecard(i):
 name,desc,topic=chapters[i-1]; im=backdrop(i,dim=1,delta=64)
 contours(im,360,953,.63); d=ImageDraw.Draw(im)
 logo(im,135,125,236)
 if i in (1,24):
  text(d,142,362,('SUR LA ROUTE DU GALIBIER' if i==1 else 'HOLLYBIKE   /   ANDROID ET WEB'),28,730,MINT)
  y=block(d,132,438,('Un club.\nUne route.' if i==1 else 'À la prochaine\nsortie.'),1200,126,840,INK)
  text(d,141,y+28,('De la première invitation au film souvenir.' if i==1 else 'Retrouvez HollyBike sur Google Play.'),39,520,INK)
  route(d,1360,654,480,206)
 else:
  text(d,140,362,f'{i:02}    /    '+topic.upper(),29,760,MINT)
  y=block(d,132,434,name,1050,105,820,INK)
  block(d,141,y+22,desc,910,37,500,INK,3,1.32)
 d.rounded_rectangle((141,988,725,994),3,'#33474d');d.rounded_rectangle((141,988,141+int(584*i/24),994),3,COPPER)
 return im
def stamp(im,i,x,y,role,platform):
 d=ImageDraw.Draw(im); tag=chapters[i-1][2]
 text(d,x,y,f'{i:02}    /    {tag.upper()}',26,740,MINT)
 if role:
  block(d,x,y+55,'   ·   '.join([platform,role]),850,27,540,MUTED)
def frame(im,box,radius,phone=False):
 x,y,w,h=box
 d=ImageDraw.Draw(im);b=11 if phone else 3
 d.rounded_rectangle((x-b,y-b,x+w+b,y+h+b),radius+b,fill='#030a10',outline='#577278',width=2)
def paste_screen(im,ui,box,r=22):
 x,y,w,h=box;mask=Image.new('L',(w,h))
 ImageDraw.Draw(mask).rounded_rectangle((0,0,w-1,h-1),r,255)
 im.paste(ui.resize((w,h),Image.Resampling.LANCZOS),(x,y),mask)
def fit(w,h,mw,mh):
 z=min(mw/w,mh/h)
 return round(w*z/2)*2,round(h*z/2)*2
def layout(t,ui=None):
 i=t['chapter'];w,h=t['size'];role=t.get('role','');title=t['title'];caption=t.get('caption','')
 iswide=w/h>=1.15
 film=t['kind']=='film'
 if t.get('detail'):
  im=backdrop(i,dim=.44);contours(im,600,975,.73)
  d=ImageDraw.Draw(im);logo(im,106,108,239)
  stamp(im,i,106,335,role,'Web' if t['kind']=='web' else 'Android')
  b=block(d,106,475,title,810,68,790,INK,3,1.14)
  block(d,106,b+24,caption,810,36,510,INK,4)
  box=(1000,64,800,950)
  if t['kind']=='mobile':
   x0,y0,x1,y1=t['detail']
   cw,ch=fit(x1-x0,y1-y0,836,952)
   box=(1400-cw//2,540-ch//2,cw,ch)
  frame(im,box,28)
  paste_screen(im,ui.crop(t['detail']),box,28)
  return im,[box]
 if iswide:
  im=Image.new('RGB',(1920,1080),BASE);d=ImageDraw.Draw(im)
  nw,nh=fit(w,h,1824,900);x=(1920-nw)//2;y=142+(900-nh)//2;box=(x,y,nw,nh)
  frame(im,box,16)
  if ui:paste_screen(im,ui,box,15)
  text(d,50,24,f"{i:02}   /   {chapters[i-1][2].upper()}",22,710,MINT)
  block(d,48,66,title,850,42,780,INK,1)
  block(d,940,44,caption,924,30,520,INK,2,1.25)
  return im,[box]
 flip=i%3==0 and not film
 im=backdrop(i,dim=.43 if not film else .74,reverse=flip)
 if film:
  im=backdrop(i,dim=.76)
 contours(im,500 if not flip else 1450,1045,.82)
 d=ImageDraw.Draw(im)
 nw,nh=fit(w,h,750,962)
 px=1440-nw//2 if not flip else 456-nw//2
 if film:px=1370-nw//2
 px=px//2*2; py=((1080-nh)//4)*2
 phone=(px,py,nw,nh)
 frame(im,phone,38,True)
 if ui:paste_screen(im,ui,phone,38)
 x=106 if not flip else 925
 boxes=[phone]
 if film:
  logo(im,x,100,258);stamp(im,i,x,321,'','')
  block(d,x,389,'Du Bourg-d’Oisans\nà Valloire',920,76,810)
  text(d,x,632,'Col du Galibier    /    6 participants',34,570,INK)
  route(d,x,770,556,174)
  return im,boxes
 if t.get('zoom'):
  stamp(im,i,x,100,role,'Android')
  b=block(d,x,251,title,904,66,780,INK,2)
  block(d,x,b+10,caption,904,33,520,INK,3)
  detail=(x,510,914,396)
  frame(im,detail,10);boxes.append(detail)
 elif ui and t.get('focus')!=None and w>=580 and h>w:
  stamp(im,i,x,98,'','')
  b=block(d,x,169,title,885,62,790,INK,2)
  block(d,x,b+6,caption,895,33,510,INK,3)
  # Extrait exact, non étiré, avec mise au point sur la partie changée.
  bw=min(914,round(w*1.12));bh=474
  cut=round(w*bh/bw); yy=max(0,min(h-cut,round(t['focus']*h-cut/2)))
  crop=ui.crop((0,yy,w,yy+cut));big=(x,470,bw,bh)
  frame(im,big,24);paste_screen(im,crop,big,24)
  fx=px+nw+17 if flip else px-22
  d.rounded_rectangle((fx,py+nh*yy/h,fx+5,py+nh*(yy+cut)/h),3,MINT)
  text(d,x,976,'DÉTAIL    /    '+(role or 'Android').upper(),20,690,MUTED)
 else:
  logo(im,x,108,239);stamp(im,i,x,334,role,'Android' if t['kind']=='mobile' else 'Carte')
  b=block(d,x,475,title,880,73,790,INK,3,1.14)
  block(d,x,b+24,caption,880,37,510,INK,4,1.26)
 return im,boxes
