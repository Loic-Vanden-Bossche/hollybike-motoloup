"""Concordance des parcours, index de projection et rapports de contrôle."""
from package import *
from notes import notes
import csv
def save(name,lines):
 (FINAL/name).write_text(('\n\n'.join(lines) if isinstance(lines,list) else lines).strip()+'\n')
def copy(src,dest):
 target=FINAL/dest
 target.parent.mkdir(exist_ok=True,parents=True)
 if not target.exists() or src.stat().st_mtime>target.stat().st_mtime or src.stat().st_size!=target.stat().st_size:shutil.copyfile(src,target)
 return dest
def link(frame):
 return f'[{tc(frame)[:8]}](index.html#{frame/30:.3f})'
def item(t):
 return dict(sec=round(t['start']/30,4),ch=t['chapter'],title=t['title'],caption=t['caption'],jpg=t['jpg'],note=t.get('note',''))
def measure(rows):
 n=len(rows)
 ok=sum(r['status']=='vérifiée' for r in rows)
 blocked=sum(r['status']=='bloquée' for r in rows)
 part=sum(r['status']=='montée' for r in rows)
 accessible=n-blocked
 return dict(identified=n,accessible=accessible,demonstrated=ok,verified=ok,partial=part,missing=accessible-ok,
             blocked=blocked,percent=round(100*ok/n,2),percentAccessible=round(100*ok/accessible,2) if accessible else None)
def review(seq,rows):
 # Le simple démarrage d’une opération, comme l’activation d’une voix, ne suffit pas.
 for shot in seq:
  if shot.get('file') in ('06-d01.png','groupe.mp4') and shot['chapter'] in (6,14) and 'map.share' not in shot['ids']:
   shot['ids'].append('map.share')
 unverified={**read(SRC/'independent.json'),**read(SRC/'mobile/review.json'),**read(SRC/'mobile/limits.json'),**read(SRC/'web/review.json')}
 maps=read(SRC/'maps/limits.json')
 for key in 'access voiceCheck approach pack voice pins offline rest share finish angle'.split():
  unverified['map.'+key]=maps['map.'+key]
 unverified.update({
 'map.share':'Le suivi actif est visible dans l’aperçu de la sortie et les positions apparaissent dans le mode Ride sur un autre parcours. Le banc cartographique démarre sur une session déjà autorisée. Ces deux prises ne démontrent donc pas le consentement au démarrage ni la transmission entre appareils.',
 'map.finish':'La commande de clôture de la sortie du club laisse le GPS actif. La suspension de la carte par suspendRide fait l’objet d’un test séparé. La WebView Android manque pour montrer le retour depuis Ride et constater la suspension des mises à jour.',
 'map.angle':'La rotation et le changement de hauteur sont filmés. Le retour en suivi après manipulation manuelle est à vérifier.',
 'map.approach':'La sélection du GPS et du point de départ est visible. L’autorisation GPS et le calcul jusqu’à ce point demandent le système Android.',
 'web.kick':'Le geste de retrait et le passage de sept à six inscrits sont filmés. Le dialogue de confirmation natif a été accepté par le pilote du navigateur, hors champ.',
 'web.pace':'Le bureau indique le rôle et le rythme individuels. Le code web calcule le total des présences et ne propose aucun sous-total par allure. La ventilation des effectifs par rythme est illustrée dans le groupe mobile.',
 'map.downloads':'Le dossier, les étapes et la nuitée sont visibles. La gestion des zones cartographiques elles-mêmes reste à vérifier.',

 'map.signal':'Le signal apparaît chez son émetteur. La réception par un autre équipage connecté n’a pas été établie.',
 'app.fuel-filter':'Le réglage E10 enregistré est visible sur le téléphone. FuelMap lit bien FuelPreferences à l’ouverture. Le banc cartographique indépendant démarre avec du SP98 et montre la sélection manuelle de l’E10. La transmission de la préférence à la carte n’est pas filmée.',
 'app.film-export':'La commande MP4 est montrée. Le test s’arrête au contrôle des droits à 0 %, avant le canal natif Android. La copie du Galibier provient du stock de films déjà produits.',
 'web.radar':'Le moteur radar et la lecture temporelle sont montrés séparément. La réponse au recentrage depuis le bureau reste hors champ.'})
 resolved={'web.radar':'suite-radar-centre','app.solo-ride':'suite-libre-roule','app.guide-weather':'13-xradar','web.clone':'2365','map.angle':'suite-centre','map.near':'suite-pompe-gps','app.departure':'03-xfiche','app.rooms':'09-xroom','app.proof':'21-xjoined','app.status':'06-xfinish',
           'map.live':'suite-ride','map.stops':'suite-ride','map.rest':'suite-pause-result',
           'map.rejoin':'suite-origine','map.album':'suite-photo','map.edit':'suite-renomme','map.order':'suite-valide','map.draft':'suite-reprise',
           'web.capacity':'2343','web.participants':'2344','web.reports':'2347','web.password':'2341','web.qr':'2349',
           'web.assign':'2348','web.publish':'2350','web.webm':'2351','app.booking':'09-xnote',
           'web.calendar':'sortie.ics','web.csv':'juillet.csv','web.reportcsv':'juillet.csv','map.export':'galibier.gpx'}
 for k,p in resolved.items():
  if any(s.get('file','').startswith(p) and k in s['ids'] for s in seq):unverified.pop(k,None)
 blocked=set(read(SRC/'mobile/limits.json'))|set('map.access map.voiceCheck map.voice map.offline app.voice app.audio app.share app.session app.photo-share'.split())
 for r in rows:
  k=r['id']; evidence=[]
  for i,t in enumerate(seq):
   if k not in t['ids']:continue
   start,end=t['start'],t['end']
   jpg=t['jpg']
   if k in markers:
    a,b=markers[k]
    start,end=start+a*30,min(end,start+b*30)
    jpg='captures/'+k+'.jpg'
    if not (FINAL/jpg).exists() or (FINAL/jpg).stat().st_mtime<(OUT/t['clip']).stat().st_mtime:ff('-ss',(a+b)/2,'-i',OUT/t['clip'],'-frames:v',1,'-q:v',2,FINAL/jpg)
   evidence.append(dict(shot=i+1,start=tc(start),end=tc(end),firstFrame=start,endExclusive=end,chapter=t['chapter'],file=t.get('file'),image=jpg,clip=t['clip']))
  r['proofs']=evidence
  if evidence:
   r.update(start=evidence[0]['start'],end=evidence[-1]['end'],capture=[e['clip'] for e in evidence],status='montée')
  if k in blocked:r['status']='bloquée'
  elif evidence and k not in unverified:r['status']='vérifiée'
  if r['status']!='vérifiée':r['reason']=unverified.get(k,'Aucune séquence complète de ce parcours dans le montage.')
  if r['status']=='bloquée':
   r['attempt']='Banc Flutter et contrôle des accès Android par ADB et emulator -accel-check. Aucun appareil connecté, accélération KVM indisponible. Contrôle séparé des éléments accessibles.'
 return rows
def stats(rows):
 return dict(total=measure(rows),**{field:{v:measure([r for r in rows if r[field]==v]) for v in sorted(set(r[field] for r in rows))} for field in ('module','platform','role','chapter')})
def shots(seq):
 for j,t in enumerate(seq):
  t['jpg']=copy(OUT/t['proof'],'captures/'+Path(t['proof']).name)
  t['shot']=j+1
  t['in']=tc(t['start']);t['out']=tc(t['end'])
 return seq
def scenes(seq,rows):
 docs=[];guide=['# La route du Galibier · Présenter HollyBike',
 'Ouvrez [la galerie](index.html) et choisissez « Présentation orale ». Faites une pause avec la commande du lecteur. Un clic sur une heure ouvre la galerie à cet instant. Les images du club sont une démonstration isolée. Les inscriptions, photos et trajets ne concernent aucun membre réel.',
 '## Un fil conducteur pour la réunion',
 'Commencez par le besoin du club. Une fois la date choisie, qui prépare le parcours et qui veille sur les équipages ? Passez du vote au roadbook, puis aux indications et au film. Demandez ensuite quel sujet approfondir. Le sommaire de droite et la recherche donnent accès aux chapitres et aux opérations vérifiées.',
 'Pour une démonstration courte, choisissez les chapitres 1, 5, 8, 13, 14 et 19. Pour le bureau, privilégiez les chapitres 4, 6, 7, 9, 21 et 23. Le casque, la réception des notifications système et le fonctionnement réseau en conditions réelles demandent un appareil Android.']
 listing=['# Sommaire · La route du Galibier'];features=['# Fonctions vérifiées à l’image','Chaque ligne renvoie au film et au dernier plan de la démonstration. La matrice et le rapport détaillent également les objectifs incomplets.']
 cards=[];index=[];board=['# Conducteur définitif','Les écrans de consultation restent quelques secondes à l’image. Les fiches de sortie, les itinéraires et les équipages correspondent à plusieurs exemples du club.']
 for ch,(name,desc,topic) in enumerate(chapters,1):
  group=[t for t in seq if t['chapter']==ch]
  t=group[0];end=group[-1]['end'];a=t['start']
  title=f'{ch:02} · {name}'; filename=f'chapitres/{ch:02}-{slug(name)}.mp4'
  listing+=[f"{link(a)}  **[{title}]({filename})**  ·  {tc(end-a)[:8]}\n\n{desc}"]
  cards.append(dict(**item(t),info=desc))
  board+=[f'## {title}',notes[ch-1],'\n'.join(f"- {s['in']} · {s['title']} — {s['caption']}" for s in group)]
  targets=sorted([r for r in rows if r['proofs'] and r['proofs'][0]['chapter']==ch],key=lambda r:r['start'])
  docs.append(dict(chapter=ch,id=f'HB-{ch:02}',title=name,theme=topic,story=desc,start=tc(a),end=tc(end),file=filename,roles=sorted(set(s['role'] for s in group)),shots=[s['shot'] for s in group],objectives=sorted(set(i for s in group for i in s['ids']))))
  guide+=[f'## {link(a)} · {title}',notes[ch-1]]
  good=[r for r in targets if r['status']=='vérifiée']
  if not good:continue
  features+=[f'## {title}']
  for r in good:
   ev=r['proofs'];x,y=ev[0],ev[-1]
   choose={'map.order':'suite-ordre-initial','map.break':'book-pause-long','web.members':'0422-fiche','app.day':'09-xhotel','map.library':'0604-itineraire'}
   if r['id'] in choose:y=next(p for p in ev if p['file'].startswith(choose[r['id']]))
   action=r['action'].rstrip('.');result=r['result'].rstrip('.')+'.'
   stamp=link(x['firstFrame']);extra=''
   if y['firstFrame']!=x['firstFrame']:extra=' · résultat '+link(y['firstFrame'])
   hint=seq[y['shot']-1]['caption']
   if r['id'] in markers:hint=notes[ch-1].split('.')[0]+'.'
   guide+=[f"{stamp}{extra}  **{r['feature']}** · {r['platform']} · {r['role']}\n\n{action}. {result}"+(' '+hint if hint!=result else '')]
   features.append(f"- {stamp} · {r['module']} · [{r['feature']}]({y['image']}) · {r['platform']} · {r['role']}")
   index.append(dict(title=r['feature'],info=' '.join((action,result,r['platform'],r['id'])),role=r['role'],module=r['module'],sec=round(x['firstFrame']/30,4),ch=x['chapter'],jpg=y['image']))
   for e in ev:
    s=seq[e['shot']-1]
    if s['kind']!='title':s['note']=result
 for t in seq:
  if t['kind']=='title':t['note']=notes[t['chapter']-1]
  else:t.setdefault('note','')
 for c in cards:c['note']=notes[c['ch']-1]
 save('Sommaire-Chapitres.md',listing)
 save('Guide-Presentation-Client.md',guide)
 save('Fonctionnalites-Demontrees.md',features)
 save('storyboard.md',board); dump(FINAL/'scenarios.json',docs)
 data=dict(duration=seq[-1]['end']/30,chapters=cards,shots=[item(t) for t in seq],features=index)
 save('index.html',(SRC/'gallery.html').read_text().replace('__DATA__',json.dumps(data,ensure_ascii=False).replace('</','<\\/')))
 assert len(index)==measure(rows)['verified']
 return docs

def assets(seq):
 copy(ROOT/BRAND['font'],'assets/Inter.ttf')
 copy(ROOT/'packages/app/assets/icon/icon.png','assets/logo.png')
 copy(SRC/'Inter-OFL.txt','assets/Inter-OFL.txt')
 copy(ROOT/'marketing/assets/manifest.json','sources/studio.json')
 copy(DATA/'credits.json','sources/photos-club.json')
 copy(ROOT/'packages/app/tool/studio/data/galibier.json','sources/galibier.json')
 copy(OUT/'inventory/sources.json','sources/references.json')
 copy(ROOT/'docs/medias/galibier.mp4','extraits/Film-Galibier.mp4')
 copy(RAW/'web/studio.webm','extraits/Film-Studio.webm')
 copy(RAW/'maps/galibier.gpx','extraits/roadbook.gpx')
 for file in sorted((RAW/'web/exports').iterdir()):
  if file.is_file():copy(file,'extraits/'+file.name)
 body=(ROOT/'marketing/docs/limitations.md').read_text().split('## Origines et réutilisation')[1].split('Les binaires du moteur')[0]
 body=body.replace('../assets/manifest.json','sources/studio.json').replace('../../packages/app/tool/studio/data/galibier.json','sources/galibier.json')
 body=body[:body.index(' Les affiches et les films')]+body[body.index('\n\nSix portraits'):]
 save('credits.md',['# HollyBike · Crédits et origines',
 'Film de démonstration du club, produit localement. Les marques, logiciels et logos HollyBike appartiennent à leurs titulaires. Les prénoms, identités de compte et actions ont été scénarisés. Aucune personne photographiée ne cautionne le produit.',
 '## Photographies et interfaces',
 'Chaque image du fonds de campagne est détaillée dans le [registre photographique](sources/photos-club.json), avec son auteur, son titre, sa source et sa licence. Les couvertures de chapitre proviennent de PxHere sous CC0. Les photographies ont pu être recadrées, redimensionnées et assombries pour le film. Des images sous CC BY-SA apparaissent dans le club de démonstration. Conserver les crédits et les conditions propres à chaque œuvre lors de toute réutilisation.',
 'Les titres et légendes utilisent Inter. Copyright 2020 The Inter Project Authors (https://github.com/rsms/inter). [Licence SIL OFL 1.1](assets/Inter-OFL.txt). Les vues du produit conservent leurs propres mentions. Les données de météo, de radar, d’incidents et de stations ont été simulées. Les indications et les horaires ne sont pas utilisables pour préparer un déplacement réel.',
 '## Studio et géographie',body.strip(),
 'Les positions et altitudes de la traversée sont disponibles dans [la trace source](sources/galibier.json). Données cartographiques © contributeurs [OpenStreetMap](https://www.openstreetmap.org/copyright), [OpenMapTiles](https://openmaptiles.org/), OpenFreeMap, Mapzen. Fond du carnet et repères géographiques selon les écrans, Etalab et IGN, Natural Earth et Wikidata.',
 '## Son','Musique instrumentale originale, moteurs, ambiances et obturateur produits avec Sound pour cette présentation. Sons de contact, déplacement et validation synthétisés localement. Montage et mixage propres à ce film. Les fichiers vidéo sources ont été utilisés sans leur son. Aucune voix de guidage n’a été imitée.'])
 cards=[t for t in seq if t['kind']=='title']
 cover=OUT/cards[0]['proof']
 copy(cover,'HollyBike-Couverture.jpg')
 board=Image.new('RGB',(4*536+30,6*342+30),BASE);d=ImageDraw.Draw(board)
 for j,t in enumerate(cards):
  x=30+j%4*536;y=30+j//4*342
  with Image.open(OUT/t['proof']) as im:board.paste(im.resize((512,288),Image.Resampling.LANCZOS),(x,y))
  text(d,x,y+300,tc(t['start'])[:8],18,700,MINT);block(d,x+96,y+300,t['title'],408,20,670,INK,1)
 board.save(FINAL/'Planche-Chapitres.jpg',quality=93)
def archive_old_stills(seq,rows):
 # Exclure les planches de versions antérieures du dossier client, conserver les sources.
 keep={s['jpg'] for s in seq}|{e['image'] for r in rows for e in r['proofs']}
 folder=OUT/'qa/versions'
 for img in (FINAL/'captures').glob('*.jpg'):
  if str(img.relative_to(FINAL)) in keep:continue
  if not re.fullmatch(r'[0-9]{2}-[0-9a-f]{16}\.jpg',img.name):continue
  if not (OUT/'qa'/img.name).exists() or digest(img)!=digest(OUT/'qa'/img.name):continue
  folder.mkdir(exist_ok=True,parents=True)
  if not (folder/img.name).exists():img.rename(folder/img.name)
def catalogue():
 seq=shots(read(OUT/'edit.json'));rows=review(seq,inventory())
 assert set(i for t in seq for i in t['ids'])<=set(r['id'] for r in rows)
 results=stats(rows);print(results['total'],flush=True)
 archive_old_stills(seq,rows)
 assets(seq);docs=scenes(seq,rows)
 dump(FINAL/'feature-inventory.json',rows)
 save('coverage-matrix.md',matrix(rows))
 dump(FINAL/'coverage-report.json',dict(criteria='Unité de contrôle par usage, plateforme et rôle. Un parcours peut recouper plusieurs contrôles. Les éléments seulement montés ou bloqués ne comptent pas comme démontrés. Les contrôles portent sur ce que montre le film, pas sur les services de production.',**results,objectives=rows))
 dump(FINAL/'timeline.json',dict(fps=FPS,frames=seq[-1]['end'],seconds=seq[-1]['end']/30,unit='Images depuis zéro, borne de fin exclue. Les deux derniers chiffres des repères sont des images.',chapters=docs,shots=seq))
 missing=['# Limites de la démonstration','Les limites ci-dessous ne sont pas incluses dans les parcours vérifiés. Les manœuvres, les photos et le relief sont reconstitués par les moteurs du produit. Le mobile est filmé sur le moteur de test Flutter et les cartes sont exécutées dans le navigateur. Les notifications reçues, le casque et les autorisations du téléphone demandent une vérification complémentaire sur un appareil Android.']
 for r in rows:
  if 'reason' in r:
   partial=' · '.join(link(p['firstFrame']) for p in r['proofs'])
   missing.append(f"**{r['id']} · {r['feature']}** · {r['status']}\n\n{r['reason']}"+('\n\nÉléments visibles · '+partial if partial else ''))
 save('Limites.md',missing)
 return seq,rows,results

def hash_manifest():
 cache={};files=[]
 for path in sorted(FINAL.rglob('*')):
  if not path.is_file() or path.name=='manifest.json':continue
  info=path.stat()
  if info.st_ino not in cache:cache[info.st_ino]=digest(path)
  files.append(dict(path=str(path.relative_to(FINAL)),bytes=info.st_size,sha256=cache[info.st_ino]))
 dump(FINAL/'manifest.json',dict(title='HollyBike · La route du Galibier',fps=30,format='1920 × 1080',files=files))
 print(len(files),'fichiers vérifiés',flush=True)

def documentation(seq,rows,totals):
 pictures=read(OUT/'video-qa.json');levels=read(OUT/'audio-qa.json')
 tracks=read(OUT/'streams.json');sound=read(FINAL/'audio-timeline.json')
 summary=totals['total'];duration=tc(seq[-1]['end'])
 assert pictures['frames']==seq[-1]['end']==sound['frames'] and len(pictures['plans'])==len(seq)
 assert not any(pictures[k] for k in ('white','black','flat'))
 assert len(tracks['files'])==29
 for version in ('Complete','Client','Sans-Musique'):
  assert levels[prefix+version+'.mp4']['dBTP']<=-1.5
 for item in (pictures,levels,tracks):assert item
 for label,filename in [('video-qa','mesures-images'),('audio-qa','mesures-son'),('streams','flux')]:
  copy(OUT/(label+'.json'),'controle/'+filename+'.json')
 for filename in ['mouvement.jpg']+[f'raccords-{j:02}.jpg' for j in range((len(seq)+23)//24)]:
  copy(OUT/'previews'/filename,'controle/'+filename)
 for i in range(6):copy(OUT/'previews'/f'projection-{i}.jpg',f'controle/projection-{i}.jpg')
 evidence=f"{summary['verified']} des {summary['identified']} objectifs inventoriés ont une démonstration vérifiée à l’image ({summary['percent']:.2f} %). Il reste {summary['blocked']} blocages techniques et {summary['missing']} contrôles incomplets sur les {summary['accessible']} considérés comme accessibles."
 save('README.md',[
 '# HollyBike · La route du Galibier',
 f"**{duration[:8]} · {len(chapters)} chapitres · {len(seq)} plans · 1 920 × 1 080 · 30 images/s.** La durée exacte est de {duration}, les deux derniers chiffres indiquent les images.",
 'Ouvrez [la galerie](index.html) hors connexion dans un navigateur compatible MP4 H.264. Gardez les dossiers ensemble. Pour une projection, sélectionnez « Présentation orale », cherchez le sujet dans le sommaire puis cliquez sur le passage. Le bouton « Plein écran » projette la vidéo seule. Sur un seul écran, quittez le plein écran pour retrouver les notes.',
 'Pour lire le film directement, ouvrez [la version client](HollyBike-Presentation-Client.mp4) ou sa copie [Full HD](HollyBike-Full-HD.mp4). Pour un visionnage autonome, choisissez [la bande-son cinéma](HollyBike-Presentation-Complete.mp4). La [version sans musique](HollyBike-Presentation-Sans-Musique.mp4) conserve les bruitages et les ambiances. La [version silencieuse](HollyBike-Presentation-Silencieuse.mp4) ne comporte aucune piste son. Le [master MOV](HollyBike-Presentation-Master.mov) conserve le flux visuel et le mixage cinéma PCM 24 bits.',
 'Consultez le [guide](Guide-Presentation-Client.md), le [sommaire des fichiers séparés](Sommaire-Chapitres.md), la [planche](Planche-Chapitres.jpg) et les [crédits à conserver](credits.md). Le dossier extraits regroupe les deux films souvenirs, les exports réellement obtenus et quelques contrôles bruts. Le QR et les adresses de démonstration concernent le banc local uniquement.',
 '## Périmètre',
 evidence+' Voir [les écarts](Limites.md), la [matrice](coverage-matrix.md) et le [contrôle final](quality-report.md).',
 'Les vues mobiles proviennent des widgets Flutter et les cartes des moteurs du produit. Le bureau est le client web du dépôt. Les prises utilisent des données locales et plusieurs scénarios indépendants. Les interactions des formulaires sont montées par états successifs avec des repères graphiques. Les parties animées incluent de véritables séquences des moteurs et des films exportés.',
 'La lecture du casque et de la voix GPS Android est indisponible sur ce banc. La piste navigation-audio.wav est une réserve synchronisée entièrement silencieuse. Les réglages apparaissent à l’écran. Voir [le montage sonore](sound-design.md).'])
 table=['| Version | LUFS intégrés | Crête vraie, dBTP | Dynamique, LU |','|---|---:|---:|---:|']
 for name in ['soundtrack','soundtrack-client']+[prefix+k+'.mp4' for k in ('Complete','Client','Sans-Musique')]:
  m=levels[name]
  table.append(f"| {name} | {m['LUFS']:.1f} | {m['dBTP']:.1f} | {m['LRA']:.1f} |")
 mix='\n'.join(table)
 music='\n'.join(f"- {tc(m['start'])} → {tc(m['end'])} · [Mouvement {i:02} · {m['track']}](pistes/{m['track']}.wav) · chapitre {m['chapter']:02}" for i,m in enumerate(sound['music'],1))
 save('sound-design.md',[
 '# La route du Galibier · Réalisation sonore',
 f"{len(sound['music'])} mouvements instrumentaux originaux et {len(sound['effects'])} événements sonores. Les pièces ne sont pas bouclées. Guitares, piano et matières rythmiques légères laissent de la place à la parole. Le démarrage de la moto, les haltes et le passage des photos ponctuent le voyage. La signature finale accompagne le retour au club.",
 'Les enregistrements propres à cette production sont issus de Sound. Les montages écartent les débuts, interruptions et fins trop silencieux. Les transitions emploient des fondus croisés à puissance constante. Le moteur et les signaux prioritaires abaissent localement la musique. Les effets de contact et de page sont synthétisés, puis panoramiqués discrètement. Les variations de régime illustrent le montage sans prétendre reproduire la télémétrie.',
 'Les pistes individuelles sous pistes, ambiances et effets alimentent [la feuille de mixage](audio-timeline.json). Les positions de départ et de fin sont exprimées en images à 30 i/s. Les offsets des prises et les fondus sont exprimés en secondes. Les gains sont en dB. L’équivalence est exacte à 1 600 échantillons par image.',
 'Les WAV longs sont en PCM 24 bits, 48 kHz, stéréo. Les MP4 sonorisés sont en AAC à 256 kbit/s demandés. Le mix client atténue les médiums de la musique entre 720 Hz et 3,6 kHz pour dégager la voix du présentateur. La crête du premier mix cinéma a motivé une limitation à fréquence quadruple, avec compensation de latence.',
 'Les fichiers music.wav et sound-effects.wav isolent la musique et les sons d’action. La piste navigation-audio.wav est silencieuse. Le service de synthèse du téléphone et l’intercom n’ont pas fourni de voix enregistrable. Le film n’utilise aucune imitation de cette voix.',
 '## Mesures après export',mix,'## Musique par ordre d’entrée',music])
 qa=['# Contrôle de livraison','## Périmètre des preuves',evidence,
 'Un objectif est une combinaison de geste, résultat et contexte. Plusieurs objectifs peuvent porter sur la même fonction du produit, notamment entre les plateformes. Le dénominateur est l’inventaire audité, pas une garantie que toute fonction du dépôt a été découverte. Les boutons isolés, confirmations manquantes et vérifications réseau non observables ne sont pas crédités.',
 'La première grille a été étendue pendant les prises. Une contre-lecture du montage a conduit à retourner notamment le réglage de la capacité, l’ouverture des fichiers, le retour au guidage après une liaison, l’arrêt de la moto, le déplacement de la caméra et la conservation d’un brouillon. Le dossier [contrôle](controle/) conserve les mesures et la [matrice](coverage-matrix.md) les limites individuelles.',
 '## Image',
 'Première image, milieu et dernière image de chaque chapitre du MP4 client. '+' · '.join(f'[Chapitres {4*i+1:02} à {4*i+4:02}](controle/projection-{i}.jpg)' for i in range(6)),
 f"Les {pictures['frames']} images du flux commun ont été décodées par FFmpeg. Une version en luminance à 160 × 90 a servi à mesurer le contraste, les détails et les variations d’une image sur l’autre. Images noires {pictures['black']}, blanches {pictures['white']}, uniformes {pictures['flat']}. Les prises fixes sont maintenues pour la lecture. Les arrêts supérieurs à une seconde dans les séquences en mouvement sont signalés séparément. Nombre de prises concernées {len(pictures['stills'])}.",
 'Les planches de contrôle ont été examinées et les légendes, agrandissements, valeurs et raccords corrigés. Ce contrôle associe une analyse image par image à des inspections visuelles par échantillons. Il ne constitue pas un visionnage humain continu en salle ni un essai sur un téléphone physique.',
 f"Les {sum(bool(t.get('video')) for t in seq)} prises vidéo en mouvement couvrent {tc(sum(t['frames'] for t in seq if t.get('video')))} du film. Le reste est monté à partir de captures par état, de documents et de titres. La [planche des mouvements](controle/mouvement.jpg) prélève une image par seconde de ces prises. Les planches de raccords du dossier controle rassemblent cinq repères par plan, du premier au dernier photogramme.",
 f"Le master et les quatre versions ont les mêmes images. Le SHA-256 du flux H.264 est `{tracks['video'].split('=')[-1]}`. Chaque fichier long comporte 24 chapitres. Les chapitres séparés sont assemblés depuis les mêmes plans. FFprobe contrôle les tailles, les cadences, le nombre d’images et la durée des pistes audio.",
 '## Son',mix,
 'FFmpeg a décodé les pistes encodées. Contrôles de durée, du nombre de canaux et de la fréquence des WAV. Mesure des crêtes vraies par EBU R128 après compression. Écoutes par extraits pendant la création et après montage. Simulation numérique d’un passage en mono et d’un haut-parleur limité en bande, sans test de sonorisation de salle.',
 '## Détail par chapitre','| Chapitre | Début | Fin | Plans | Prises animées |\n|---|---|---|---:|---:|\n'+'\n'.join(f"| {j:02} · {name} | {group[0]['in']} | {group[-1]['out']} | {len(group)} | {sum(bool(t.get('video')) for t in group)} |" for j,(name,*_) in enumerate(chapters,1) if (group:=[s for s in seq if s['chapter']==j]))]
 for name,key in [('Plateforme','platform'),('Rôle du parcours','role'),('Module','module')]:
  qa+=['## '+name,'| Groupe | Vérifiés | Accessibles | Bloqués | Total | Couverture globale |\n|---|---:|---:|---:|---:|---:|\n'+'\n'.join(f"| {k} | {m['verified']} | {m['accessible']} | {m['blocked']} | {m['identified']} | {m['percent']:.1f} % |" for k,m in totals[key].items())]
 save('quality-report.md',qa)
if __name__=='__main__':
 seq,rows,totals=catalogue()
 if 'draft' not in sys.argv:
  documentation(seq,rows,totals)
  hash_manifest()
