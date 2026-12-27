"""Choix de réalisation par prise. Coordonnées des points d’attention dans la source."""
from inventory import *
def polish(t):
 file=Path(t['file']).stem
 # Les plans de formulaire du bureau portent sur la carte centrale.
 if t['kind']=='web' and file[:4] in ('0201','0202','0204','0211') or file in ('0203b-nouveau','0203c-retour'):
  t['detail']=[460,46,1140,854]
 if t['kind']=='web':
  t['tap']={'0201-invitation':[800,603],'0202-recuperation':[800,545],'0204-connexion':[800,542],'1901-studio':[1474,790]}.get(file,t.get('tap'))
  if not t['tap']:del t['tap']
 if t['kind']=='mobile':
  at={'02-01-clair':(.82,.5,.82),'02-02-nuit':(.82,None,None),'02-03-choix':(.725,.5,.714),'02-04-qr':(.49,None,None),'02-05-form':(.59,None,None),'02-06-serveur':(.55,None,None),'02-07-recuperer':(.49,None,None),'12-01-depart':(.143,.52,.201),'12-02-prep':(.258,.55,.323),'12-03-son':(.78,None,None),'12-04-intercom':(.78,None,None),'12-10-copie':(.784,.5,.88),'12-11-dossier':(.44,None,None),'12-12-stations':(.63,None,None),'12-13-groupe':(.795,None,None),'12-14-jours':(.215,.47,.252),'12-15-chambre':(.115,None,None),'16-01-libre':(.485,.5,.496),'16-02-destination':(.68,.825,.491),'16-03-boucle':(.706,None,None),'16-06-journal':(.55,None,None),'16-06-stop':(.714,.5,.78),'16-07-pause':(.66,.5,.745),'16-08-nommer':(.61,None,None),'16-09-sauver':(.58,None,None),'16-10-copie':(.646,None,None),'23-01-reprise':(.30,None,None),'23-02-repris':(.22,None,None),'23-03-attente':(.31,None,None),'23-04-sync':(.15,None,None)}
  if file in at:
   f,x,y=at[file]
   t['focus']=f
   if x:t['tap']=[round(x*t['size'][0]),round(y*t['size'][1])]
  if file=='16-03-boucle':t['caption']='Le pilote règle la distance souhaitée avant de lancer le calcul.'
  if file=='12-15-chambre':t['caption']='Les informations de l’étape restent accessibles, jusqu’à la répartition des chambres.'
 if t['kind']=='maps' and t['video'] and t['size'][0]<t['size'][1]:
  t['zoom']=.155 if file=='guide' else .45
  if file=='guide':t['caption']='La prochaine consigne reste en vue pendant le virage.'
 return t
def prologue(shots):
 seq=[]
 for name,moment,title,desc in [
 ('group',1,'Rester ensemble','Les équipages se retrouvent sur une même carte.'),
 ('guide',4,'Suivre les lacets','À chaque virage, une indication.'),
 ('immersion',2,'Revivre la route','Le relief donne une autre dimension au voyage.')]:
  choices=[t for t in shots if t.get('video') and t['chapter']=={'guide':13,'group':14,'immersion':18}[name] and t['seconds']>=moment+3.5]
  if choices:
   item=dict(choices[0],chapter=1,excerpt=moment,seconds=3.5,ids=[],title=title,caption=desc)
   seq.append(item)
 seq.append(dict(kind='maps',video=True,size=[540,960],chapter=1,source='docs/medias/galibier.mp4',file='galibier.mp4',excerpt=17.4,seconds=3.8,ids=[],title='La photo au bon endroit',caption='Les souvenirs apparaissent au fil du parcours.',role='Participant'))
 return seq

def select(t):
 f=Path(t.get('file','')).stem
 if f in ('0724-retrait','0725-effectif','13-h04','02-05-form','15-b07','19-a06','12-w01') or (f=='02-10-connexion' and t['caption'].startswith('Pendant la vérification')):return False
 return True

def sequence(group):
 byname={Path(s['file']).stem:s for s in group}
 if '16-06-stop' in byname:
  pos=group.index(byname['16-06-stop'])
  for name in ('suite-libre-arret','suite-libre-roule'):
   if name in byname:
    group.remove(byname[name])
    group.insert(pos+1,byname[name])
 def last(name):
  if name in byname:
   group.remove(byname[name]);group.append(byname[name])
 # Refermer les options puis suivre le trajet avant de quitter la navigation.
 last('13-i05')
 last('loop-form')
 last('loop-ready')
 return group

def refine(t):
 f=Path(t['file']).stem
 crops={'22-a02':(0,.35),'07-a01':(0,.52),'07-a02':(.72,1),'07-a03':(0,.45),'07-b01':(0,.45),'07-b02':(0,.61),'07-b03':(0,.42),'07-b04':(0,.54),
        '12-01-depart':(0,.264),'12-02-prep':(0,.436),'12-03-son':(.54,.79),'12-04-intercom':(.435,.785)}
 if f in crops:
  a,b=crops[f];w,h=t['size']
  t['detail']=[0,round(a*h),w,round(b*h)]
  if f=='12-03-son':t['tap']=[round(w*.5),round(h*.747)]
  if f=='12-04-intercom':t['caption']='Un message invite à contrôler le volume et la sortie Bluetooth.'
 if f=='07-a02':t['tap']=[round(.45*t['size'][0]),round(.947*t['size'][1])]
 focus={'14-c01':.24,'15-a04':.458,'02-05b-accord':.695,'02-07a-envoi':.108,'02-i055':.29,'14-a045':.81,'15-a045':.506,'15-a046':.533,'15-b05':.284,'15-b06':.83,'15-b08':.834,'15-b09':.834,'19-a01':.437,'21-a07':.843,'22-h02':.224,'22-h03':.767,'02-08-saisie':.358,'02-09-oeil':.44,'02-11-session':.5,'07-d02':.268,'07-d03':.33,'10-a02':.593,'10-a03':.702,'13-h03':.289,'13-h05':.45,'13-h06':.277,'13-i04':.791,'13-i05':.542,'16-x02':.69,'16-04-tour':.18,'16-05-revoir':.606,'22-b02':.302,'19-a03':.814,'19-a04':.444,'19-a05':.895}
 focus.update({'07-c012':.19,'02-i00':.88,'05-b07':.50,'06-d03':.50,'07-c06':.64,
               '09-b03':.53,'09-b04':.66,'09-b05':.50,'17-a05':.78})
 if f=='11-a04':t['caption']='Camille choisit la Triumph pour ses prochains trajets.'
 focus.update({'21-xticket':.58,'21-xjoined':.88,'03-xdepart':.74,'09-xroom':.53,'09-xhotel':.474,'09-xnote':.47,'06-xfinish':.82,'02-i00':.27,'09-b05':.55,'09-b03':.48})
 if f=='03-xfiche':t['detail']=[0,0,t['size'][0],int(.79*t['size'][1])]
 if f=='06-xfinish':t['caption']='Une fois la sortie terminée, les participants retrouvent le bilan et les souvenirs.'
 if f=='16-06-stop':
  t['tap']=[round(t['size'][0]*.50),round(t['size'][1]*.655)]
  t['focus']=.65
  t['caption']='À l’arrêt, Camille retrouve le GPS en mode Ride. Autre exemple à La Grave.'
 if f=='12-xdirections':t['detail']=[0,round(t['size'][1]*.46),*t['size']]
 if f=='12-01-depart':t['tap']=[round(t['size'][0]*.5),round(t['size'][1]*.13)]
 gestures={'13-xsky':(.319,.328),'13-xforecast':(.553,.772),'13-xradar':(.767,None)}
 if f in gestures:
  t['focus'],yy=gestures[f]
  if yy:t['tap']=[round(t['size'][0]*.82),round(t['size'][1]*yy)]
 if f=='2336-paysage':
  t.update(title='Le paysage du Galibier',caption='Camille illustre la fiche du départ avec une vue prise au col du Galibier.',detail=[649,20,1177,647],kind='web')
  t.pop('tap',None)
 if f=='2350-publie':t['caption']='La sortie du 8 août apparaît dans le calendrier du club avec le statut « Prévu ».'
 if f=='0608-agenda':t['caption']='Pour le rendez-vous du 17 juillet, Camille choisit l’export vers son calendrier.'
 if f=='2105-csv':t['caption']='Le trésorier reprend les deux relevés exportés avant la correction du café.'
 if f=='02-h015':t['caption']='Camille complète son nom et sa présentation. La commande d’enregistrement devient disponible.'
 if f in focus:t['focus']=focus[f]
 if f=='19-a01':t['caption']='Sur un premier montage à trois, Camille ajoute une photo au film depuis son téléphone.'
 if f=='19-a05':t['caption']='Le lecteur propose de conserver la vidéo en MP4. Voici ensuite la traversée à six.'
 if f=='15-b03':t['caption']='L’aperçu permet de vérifier les informations qui resteront visibles sur l’écran verrouillé.'
 return t

def roadbook():
 # Variante de l’aller simple du Galibier. Les arrêts sont réellement recalculés.
 options=[
 ('route','À chacun sa route','Camille préfère les virages et choisit d’éviter les péages et les autoroutes.','routing'),
 ('result','Un seul tracé compatible','Le profil Sinueux s’applique. Le calcul conserve la seule route disponible.','routing'),
 ('club','Faire appel au club','Le filtre retient les lieux à moins de cinq kilomètres de l’itinéraire.','places'),
 ('parking','Une bonne adresse à La Grave','Camille choisit le parking conseillé pour reformer le groupe avant le col.','places'),
 ('halte','Cinq minutes de pause','Le parking apparaît au kilomètre 29. L’arrivée passe de 11 h 11 à 11 h 16.','places'),
 ('station','Prévoir le plein à Valloire','La station s’insère après le parking. Dix minutes sont réservées au plein.','refuel'),
 ('plein','Quinze minutes d’arrêt en tout','Les deux haltes décalent l’arrivée à 11 h 26. Camille demande le retour au départ.','refuel close'),
 ('retour','Revenir au Bourg-d’Oisans','Le retour porte le parcours à 130,1 km. Le groupe sera de retour à 13 h 07.','close')]
 rows=[dict(file='option-'+name+'.jpg',chapter=8,role='Organisatrice',title=title,caption=caption,seconds=5.5,ids=['map.'+k for k in goals.split()]) for name,title,caption,goals in options]
 if (RAW/'maps/option-survol.mp4').is_file():rows.append(dict(file='option-survol.mp4',chapter=8,role='Organisatrice',title='Survoler le départ',caption='Cap sur La Grave.',seconds=5,ids=['map.fly']))
 return rows

def references(seq):
 # Une même prise peut répondre à plusieurs grilles. Les deux inventaires restent distincts.
 links={
 'app.solo-ride':'16-06-stop suite-libre-roule suite-libre-arret','map.break':'book-pause-long','web.members':'0422-fiche','app.day':'09-xhotel',
 'map.import':'08-a05 08-b01 08-b02','map.library':'0603-etape 0604-itineraire 08-a04',
 'map.check':'10-c01 10-c02 10-c03','map.variant':'10-c04 10-c05 0811-avis 0812-variante',
 'map.hours':'10-a02 10-a03','map.warning':'10-a02 10-c03 weather-late',
 'map.access':'12-01-depart 12-02-prep 12-e01','map.voiceCheck':'12-03-son 12-04-intercom',
 'map.preferences':'13-i01 13-i02 13-i021','map.pack':'12-10-copie 12-11-dossier',
 'map.downloads':'12-11-dossier 12-14-jours 12-15-chambre','map.watch':'14-b02 14-b03 14-c01 14-c02',
 'map.lead':'14-b01 14-b02 14-c01 14-c02','map.signal':'14-b04 14-b05 1401-besoin 1402-statut',
 'map.pins':'13-h03 groupe','map.voice':'13-i02 13-i021',
 'web.radar':'radar','app.film-export':'19-a05','app.reset':'02-07-recuperer 02-07a-envoi','app.audio':'12-03-son 12-04-intercom',
 'map.modes':'profil vitesse panorama rues','map.fly':'option-retour option-survol',
 'map.approach':'12-01-depart 12-xdirections','map.radarLayer':'13-xforecast 13-xradar gps-radar','map.terrain':'panorama','map.order':'book-stages book-pause',
 'map.draft':'book-result book-stages','map.near':'fuel-near','map.crew':'groupe',
 'web.join':'0201-invitation','web.invite':'0410-creation 0411-invitations',
 'web.newclub':'0431-creer 0432-fiche','web.clubs':'0433-recherche 0434-edition',
 'web.alternate':'0811-avis 0812-variante','web.library':'0801-bibliotheque 0801b-recherche',
 'web.day':'0901-sejour 0902-journee','web.bookings':'0903-reservations','web.rooms':'0904-chambres',
 'web.webm':'1906-rendu 1907-export','web.signout':'0210-fin 0211-reprise',
 'web.draftpoll':'0510-resultats 0511-decision 0512-brouillon',
 'web.prefs':'1501-notifications 1502-heures 1503-preferences','web.copy':'0609-reprise 0610-copie 0611-brouillon',
 'web.renamestep':'0612-etapenom 0613-renommer 0614-renomme','web.cancel':'0620-annulation 0621-controle 0622-annulee',
 'web.end':'0623-retour 0624-controle 0625-terminee','web.addpeople':'0720-participants 0721-ajout 0722-inscription',
 'web.trip':'0901-sejour','web.expense':'2100a-ajout 2100b-justificatif 2100c-frais',
 'web.editexpense':'2103-correction 2104-edition 2104b-cafe 2104c-beneficiaires 2104d-nouveausolde'}
 for i,s in enumerate(seq):
  if s['chapter']==1:continue
  name=Path(s.get('file','')).stem
  ids=list(s['ids'])
  for key,files in links.items():
   if name in files.split() and key not in ids:ids.append(key)
  if i and s['kind']=='web' and seq[i-1]['kind']=='web' and seq[i-1]['chapter']==s['chapter'] and not seq[i-1]['ids']:
   seq[i-1]['ids']=list(s['ids'])
  s['ids']=ids
 return seq

def pickups(shots):
 # Le résultat reste à côté du geste, même lorsque la reprise vient d’un autre jour.
 after={
 '0723-coorganisation':'2360 2361','0810-edition':'2362 2363 2364 2365',
 '0207-fiche':'2340 2341','0412-qr':'2349','0430-signalement':'2346 2347',
 '0712-priorite':'2342 2343','0713-groupe':'2344 2345',
 '1907-export':'2351','2213-affectation':'2348','0607-publication':'2350'}
 seen={s['file'][:4]:s for s in shots if s['kind']=='complement'}
 for key,codes in after.items():
  pos=next(i for i,s in enumerate(shots) if Path(s['file']).stem==key)
  for code in reversed(codes.split()):
   if code not in seen:continue
   s=seen[code]
   shots.remove(s)
   s['chapter']=shots[pos]['chapter']
   shots.insert(pos+1,s)
 if '2341'in seen:
  shots[:]=[t for t in shots if t['file']!='0208-changer.jpg']
 if '2340' in seen:seen['2340']['ids']=['web.password']
 if '2343' in seen:seen['2342']['ids']=['web.capacity']
 if '2347' in seen:seen['2346']['ids']=['web.reports']
 pending=[]
 for s in shots:
  if s['kind']!='complement':pending=[];continue
  if not s['ids']:pending.append(s)
  else:
   for t in pending:t['ids']=s['ids'].copy()
   pending=[]
