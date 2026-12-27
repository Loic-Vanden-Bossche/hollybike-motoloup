"""Consolide les audits et définit le conducteur avant les prises."""
from pathlib import Path
import json, hashlib, collections
ROOT=Path(__file__).resolve().parents[2]
SRC=ROOT/'marketing/presentation'
OUT=ROOT/'marketing/output/presentation-client'
FINAL=OUT/'final'
RAW=OUT/'raw'
def dump(f,x):
 f.parent.mkdir(exist_ok=True,parents=True)
 f.write_text(json.dumps(x,ensure_ascii=False,indent=2)+'\n')
def read(f): return json.loads(f.read_text())
chapters=[
('La route du Galibier','Le départ approche. Comment réunir un club autour d’une même route ?','Panorama'),
('Rejoindre le club','Une invitation relie la nouvelle recrue à son association.','Accueil'),
('Le prochain rendez-vous','Camille retrouve la prochaine sortie, puis explore le calendrier du club.','Agenda'),
('Aux couleurs du club','Le bureau organise les accès et donne son identité à l’association.','Administration'),
('Choisir ensemble','Il reste à départager les dates et les destinations.','Sondages'),
('Construire la sortie','La proposition retenue devient un rendez-vous pour le groupe.','Organisation'),
('Répartir les équipages','Qui ouvre la marche, qui ferme le groupe et qui emmène un passager ?','Inscriptions'),
('Dessiner la route','Le parcours prend forme entre les étapes et les pauses.','Roadbook'),
('Partir plusieurs jours','Chaque journée a son itinéraire, ses horaires et son hébergement.','Voyage'),
('Lire le ciel','Le groupe confronte les prévisions aux heures de passage.','Météo'),
('Prévoir le plein','La moto choisie détermine les besoins du pilote sur la route.','Garage'),
('Avant de démarrer','À l’arrêt, le pilote vérifie son trajet et ses réglages.','Préparation'),
('Le prochain virage','Les indications évoluent au fil de la progression.','Guidage'),
('Garder le groupe en vue','Le responsable situe les équipages pendant la sortie.','Mode Ride'),
('Garder le fil','Les notifications donnent accès aux dernières nouvelles du club.','Notifications'),
('Rouler pour soi','Le carnet personnel accueille aussi les balades en solo.','Balade libre'),
('Un album en commun','De retour au club, les participants retrouvent les photos de la journée.','Souvenirs'),
('Revivre les lacets','Le relief et les rues replacent la trace dans le paysage.','Immersion'),
('Le film de la sortie','Six pilotes traversent le massif du Bourg-d’Oisans à Valloire.','Film souvenir'),
('Relire la journée','Les chiffres donnent du contexte au parcours et à ses virages.','Bilan'),
('Faire les comptes','Les dépenses et les participations se retrouvent dans le même bilan.','Budget'),
('Au fil des kilomètres','Le carnet relie les itinéraires parcourus à la vie de chaque moto.','Profil'),
('Au quotidien','Les préférences du compte et les informations du service restent accessibles.','Services'),
('À la prochaine sortie','HollyBike réunit le club, la route et les souvenirs.','HollyBike')]
def inventory():
 rows=[]
 for group in ('mobile','web','maps','film'):
  if group=='film':
   rows.extend(dict(id='film.'+key,chapter=19,module='Film souvenir',feature=name,role='Participant',platform='Android',source='packages/app/lib/journey/film/film_painter.dart · '+symbol,conditions='Sortie terminée avec tracés et photos',action=action,result=result)
    for key,name,symbol,action,result in [
    ('depart','Départ dans les rues','map','Lancer le film du Galibier','Le départ au milieu des bâtiments laisse place au relief.'),
    ('riders','Positions individuelles','drawRiders','Suivre les six participants sur le parcours','Les portraits se séparent et avancent selon les enregistrements.'),
    ('terrain','Traversée en relief','panorama','Suivre la montée et la descente','Le point de vue accompagne la progression dans les lacets.'),
    ('photos','Souvenirs géolocalisés','memory','Rejoindre une photo dans le film','La photo apparaît à son emplacement sur le tracé.'),
    ('finish','Arrivée en ville','map','Atteindre Valloire','La caméra passe au-dessus des rues à l’arrivée.'),
    ('stats','Récapitulatif du film','stats','Laisser le parcours se terminer','La distance et les inscriptions apparaissent.'),
    ('credits','Générique du groupe','roll','Rejoindre le générique','Le générique associe les six portraits aux prénoms.')])
  else: rows.extend(read(SRC/group/'audit.json'))
 additions=SRC/'web/complement.json'
 if additions.is_file():rows.extend(read(additions))
 for r in rows:
  if r['platform']=='Web' and r['chapter']!=2 and r['id'] not in ('web.legal','web.setup'):
   r['conditions']+=' · '+('Superadministration hors installation sur site' if r['role']=='Super administrateur' else 'Droits d’administration sur le web')
 assert len(set(r['id'] for r in rows))==len(rows)
 return [dict(r,scenario=f"HB-{r['chapter']:02}",capture=[],start=None,end=None,status='identifiée') for r in sorted(rows,key=lambda x:x['chapter'])]
def matrix(rows):
 title='| ID | Chapitre | Domaine | Parcours | Plateforme | Rôle | Source | Prérequis | Action | Résultat attendu | Prise | Début | Fin | Statut | Limite |\n'+'|---'*15+'|\n'
 return '# Matrice des parcours\n\n'+title+''.join('| '+' | '.join(str(x or '—').replace('|','/').replace('\n',' ') for x in [r['id'],r['scenario'],r['module'],r['feature'],r['platform'],r['role'],r['source'],r['conditions'],r['action'],r['result'],', '.join(r['capture']),r['start'],r['end'],r['status'],r.get('reason')])+' |\n' for r in rows)
def prepare():
 rows=inventory()
 data=OUT/'inventory'
 dump(data/'feature-inventory.json',rows)
 (data/'coverage-matrix.md').write_text(matrix(rows))
 scenes=[]
 board=['# HollyBike · La route du Galibier','Une saison avec le club de Camille Roche. Les rendez-vous du club et le voyage de six pilotes sont deux exemples distincts. En ouverture, le massif et la route. L’agenda introduit la préparation, le départ fait basculer le récit vers le guidage puis le souvenir ramène au club.','Inter, bleu pétrole, menthe et cuivre. Alterner cadres larges du bureau, écrans Android et gros plans synchronisés. Couper sur les changements de point de vue. Respecter les mouvements de la caméra dans le produit.']
 for i,(name,desc,topic) in enumerate(chapters,1):
  rr=[x for x in rows if x['chapter']==i]
  sid=f'HB-{i:02}'; roles=sorted(set(x['role'] for x in rr))
  length=60 if i==19 else 8
  if rr:length+=6*len(rr)
  scenes.append(dict(id=sid,title=name,chapter=i,theme=topic,story=desc,roles=roles,objectives=[r['id'] for r in rr],estimateSeconds=length))
  board+=['## '+sid+' · '+name,desc,' · '.join(roles) or 'Club HollyBike','\n'.join(f"- {r['id']} · {r['action']} → {r['result']}" for r in rr)]
 board.insert(2,'Estimation avant dédoublonnage des parcours communs, environ %d minutes.'%(sum(s['estimateSeconds'] for s in scenes)/60))
 dump(data/'scenarios.json',scenes)
 (data/'storyboard.md').write_text('\n\n'.join(board))
 docs=[ROOT/'README.md',*(ROOT/'docs'/f'{n}.md' for n in 'developpement back-office design-system meteo navigation-tests notifications-android verification-2-7-0 audit-ux-mobile audit-ux journey fuel-brands android-app-links'.split()),*(ROOT/'marketing').glob('docs/*.md'),*(ROOT/'marketing'/f for f in ('README.md','demo/README.md','demo/data/README.md','demo/visuels.md','assets/brand.json','assets/manifest.json','review.json')),*(ROOT/'marketing/google-play/fr-FR').glob('*'),*(ROOT/'marketing/src').glob('*.ts')]
 dump(data/'sources.json',[dict(file=str(f.relative_to(ROOT)),sha256=hashlib.sha256(f.read_bytes()).hexdigest(),sections=[s[:140] for s in f.read_text().splitlines() if s.startswith('#') or s.startswith('export ')] if f.suffix in ('.md','.ts') else []) if f.is_file() else dict(missing=str(f.relative_to(ROOT))) for f in docs])
 print(len(rows),collections.Counter(r['chapter'] for r in rows))
if __name__=='__main__':prepare()
