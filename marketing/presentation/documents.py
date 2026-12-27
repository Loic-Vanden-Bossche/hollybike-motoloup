"""Intertitres documentaires, alimentés exclusivement par les fichiers téléchargés."""
from art import *
import csv,xml.etree.ElementTree as ET
from decimal import Decimal
from datetime import datetime
from zoneinfo import ZoneInfo
def add_documents(seq):
 for after,file,title,caption,ids in [
 ('0608-agenda.jpg','web/exports/sortie.ics','La date à retenir','Le fichier du club contient les deux horaires du rendez-vous.', ['web.calendar']),
 ('roadbook.jpg','maps/galibier.gpx','Six repères sur la trace','Le fichier conserve les deux pauses et la station de Valloire.', ['map.export']),
 ('2106-club.jpg','web/exports/juillet.csv','Les dépenses de juillet','Les deux relevés indiquent encore 35,40 € pour le café, avant la correction à 36 €.', ['web.csv','web.reportcsv'])]:
  pos=next(i for i,s in enumerate(seq) if s.get('file')==after)
  s=seq[pos]
  seq.insert(pos+1,dict(chapter=s['chapter'],role=s['role'],kind='document',file=Path(file).name,title=title,caption=caption,
              ids=ids,source=str((RAW/file).relative_to(ROOT)),seconds=7,version=1))
def card(t):
 src=ROOT/t['source'];i=t['chapter']
 im=backdrop(i,dim=.63,delta=64);contours(im,430,988,.45);d=ImageDraw.Draw(im)
 logo(im,135,125,236)
 text(d,142,324,'CONTENU DE L’EXPORT    /    '+src.suffix[1:].upper(),30,760,MINT)
 block(d,136,400,t['title'],810,88,820,INK,2)
 block(d,142,655,t['caption'],735,41,510,INK,3)
 if src.suffix=='.gpx':
  root=ET.parse(src); pts=root.findall('.//{*}trkpt')
  items=[(f'{k+1:02}',w.findtext('{*}name')) for k,w in enumerate(root.findall('{*}wpt'))]
  assert len(pts)==4086 and len(items)==6
  text(d,142,837,'4 086 points de trace',33,740,COPPER)
 elif src.suffix=='.csv':
  def table(f):
   with f.open() as stream:return list(csv.DictReader(stream,delimiter=';'))
  rows=table(src)
  assert rows==table(src.with_name('galibier.csv')) and len(rows)==4
  money=lambda n:format(n,'.2f').replace('.',',')+' €'
  items=[(money(Decimal(x['Montant'])),x['Dépense']) for x in rows]
  text(d,142,837,money(sum(Decimal(x['Montant']) for x in rows))+' au total',39,750,COPPER)
 else:
  values=dict(s.split(':',1) for s in src.read_text().splitlines() if ':' in s and not s.startswith(' '))
  def time(k):return datetime.strptime(values[k],'%Y%m%dT%H%M%SZ').replace(tzinfo=ZoneInfo('UTC')).astimezone(ZoneInfo('Europe/Paris'))
  start,end=map(time,['DTSTART','DTEND'])
  assert start.date()==end.date() and start.month==7
  items=[('Sortie',values['SUMMARY']),('Date',start.strftime('%d juillet %Y')),('Début',start.strftime('%H h %M')),('Fin',end.strftime('%H h %M'))]
  text(d,142,837,'Heure de Paris',32,730,COPPER)
 y=565-len(items)*51
 for number,name in items:
  d.line((980,y-27,1830,y-27),'#597178',2)
  text(d,985,y,number,33,690,MINT);block(d,1205,y,name,630,42,690,INK,1)
  y+=102
 return im
