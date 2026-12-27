// Feed this function to the Chrome MCP browser_run_code_unsafe tool, one scene at a time.
// The tab is identified by its loopback origin. No other tab or browser context is altered.
async (page, scene) => {
 const root='http://127.0.0.1:18762'
 let w
 for(const p of page.context().pages().filter(p=>p.url().startsWith(root))){
  if(await p.evaluate(()=>window.name==='film-web'))w=p
 }
 if(!w)w=await page.context().newPage()
 await w.addInitScript(()=>{if(location.origin==='http://127.0.0.1:18762'&&window.top===window)window.name='film-web'})
 w.setDefaultTimeout(9500)
 await w.bringToFront()
 await w.setViewportSize({width:1600,height:900})
 await w.emulateMedia({colorScheme:'dark'})
 await w.unroute('**/*')
 await w.route('**/*',r=>r.request().url().startsWith(root+'/')||r.request().url().startsWith('blob:')?r.continue():r.abort())
 const state=async query=>(await w.request.get(root+'/film/state?'+query)).json()
 const {slugs}=await state('')
 const loc=s=>w.locator(s)
 const text=(s,n=0)=>w.getByText(s,{exact:typeof s==='string'}).nth(n)
 const btn=(s,n=0)=>w.getByRole('button',{name:s,exact:typeof s==='string'}).nth(n)
 const click=async (s,n=0)=>text(s,n).click()
 const wait=(n=360)=>w.waitForTimeout(n)
 const read=async()=>await loc('body').innerText()
 const fields=async()=>loc('input,textarea,select').evaluateAll(a=>a.map(e=>[e.type,e.name,e.placeholder,e.value].join(' · ')))
 const go=async path=>{await w.goto(root+path,{timeout:24000,waitUntil:'domcontentloaded'});await wait(520)}
 const event=slug=>go('/events/'+slugs[slug])
 const center=async (s,offset=200)=>{
  await (typeof s==='string'?text(s):s).evaluate((el,n)=>{
   el.scrollIntoView({block:'start',behavior:'instant'})
   let p=el.parentElement
   while(p&&!(p.scrollHeight>p.clientHeight&&/auto|scroll/.test(getComputedStyle(p).overflowY)))p=p.parentElement
   p?.scrollBy({top:-n,behavior:'instant'})
  },offset)
  await wait(240)
 }
 let target
 const hover=async(s,n=0)=>{target=typeof s==='string'?text(s,n):s;await target.hover({force:true});await wait(160)}
 const home=()=>w.mouse.move(1570,23)
 const list=[]
 const shot=async (slug,chapter,title,caption,ids,role='Administrateur',seconds=6)=>{
  await wait(430)
  await w.evaluate(async()=>{
   await document.fonts.ready
   await Promise.all([...document.images].filter(el=>el.getBoundingClientRect().top<innerHeight&&el.getBoundingClientRect().bottom>=0).map(img=>img.decode().catch(()=>{})))
  })
  const reject=await w.evaluate(()=>{
    const text=Array.from(document.querySelectorAll('p,h1,h2,h3,[role=status],[role=alert]')).filter(e=>e.getBoundingClientRect().top<innerHeight&&e.getBoundingClientRect().bottom>0&&e.getBoundingClientRect().width>0).map(e=>e.innerText)
    return text.filter(s=>/(?:^Chargement…|Impossible de |Une erreur|Page introuvable|Ouverture de la carte|Ouverture de votre espace|Préparation du montage|indisponible\. Réessayez|Aucun résultat)/i.test(s))
  })
  if(reject.length)throw Error('État non filmable '+slug+' · '+reject.join(' '))
  const shot={file:slug+'.jpg',chapter,title,caption,ids:ids?ids.split(' ').map(k=>'web.'+k):[],role,seconds}
  if(target&&await target.isVisible()){const b=await target.boundingBox();if(b)shot.tap=[Math.round(b.x+b.width/2),Math.round(b.y+b.height/2)]}
  target=undefined
  const data=await w.screenshot({type:'jpeg',quality:96,timeout:14000})
  const result=await w.request.post(root+'/film/shot?shot='+encodeURIComponent(JSON.stringify(shot)),{data,headers:{'x-film':'web','content-type':'image/jpeg'}})
  if(!result.ok())throw Error('Capture refusée '+slug)
  list.push(shot.file)
 }
 const member='Membre',org='Organisateur',admin='Administrateur',superadmin='Super administrateur'
 const mail='camille.roche@club.example'
 const logged=async()=>{if(!w.url().startsWith(root))await go('/login');await w.evaluate(()=>{localStorage.setItem('token','simulation');localStorage.setItem('theme','dark')})}
 try{
  if(scene==='join'){
   await go('/invite')
   await w.evaluate(()=>{localStorage.clear();sessionStorage.clear()})
   await hover('Accéder à mon compte')
   await shot('0201-invitation',2,'Le lien du club','Camille retrouve HollyBike sur Android ou ouvre son compte sur le web.','join','Invité')
   await click('Accéder à mon compte')
   await loc('#login-email').fill(mail)
   await click('Mot de passe oublié ?')
   await loc('#reset-email').fill(mail)
   await hover('Envoyer le lien')
   await shot('0202-recuperation',2,'Retrouver son accès','Un lien de réinitialisation peut être demandé depuis la connexion.','','Visiteur')
   await click('Envoyer le lien')
   await shot('0203-envoi',2,'Demande confirmée','La confirmation indique où poursuivre la réinitialisation.','forgot','Visiteur',4)
   await go('/login')
   await loc('#login-email').fill(mail)
   await loc('#login-password').fill('x'.repeat(12))
   await hover('Se connecter')
   await shot('0204-connexion',2,'L’espace de gestion','Camille se connecte au compte qui administre son club.','','Visiteur')
   await click('Se connecter')
   await text('Ma prochaine balade').waitFor({timeout:5000})
   await wait(950)
   await shot('0205-espace',2,'Son club, dès l’accueil','La prochaine balade et les outils d’organisation sont réunis.','login next')
  }
  if(scene==='studio'){
   await logged();await event('galibier')
   await hover('Ouvrir le studio')
   await shot('1901-studio',19,'Le bilan devient un film','Les six participants retrouvent leur montage dans la sortie terminée.','',org)
   await click('Ouvrir le studio')
   const slider=loc('input[type=range]')
   await slider.waitFor({timeout:15000})
   await center(slider,570)
   await home()
   await shot('1902-titre',19,'Le Galibier au générique','Le studio rassemble les photos et les enregistrements de la sortie.','film',org)
   for(const [t,file,title,caption] of [
    [14,'1903-boucle','Reprendre le fil','Le curseur replace le groupe sur un passage précis.'],
    [30,'1904-souvenir','Les images de la journée','Chaque photo retrouve sa place dans le parcours.'],
    [49,'1905-generique','Le groupe à l’honneur','Les participants se retrouvent au générique.']
   ]){
    await slider.fill(String(t))
    await shot(file,19,title,caption,'playfilm',org,5)
   }
   await w.bringToFront()
   await w.evaluate(()=>{
    const next=URL.createObjectURL.bind(URL)
    URL.createObjectURL=blob=>{
     if(blob.type.startsWith('video/webm'))fetch('/film/clips',{method:'POST',headers:{'x-film':'web'},body:blob}).then(r=>r.json()).then(data=>window.proof=data)
     return next(blob)
    }
   })
   await click('Exporter en WebM')
   await wait(1500)
   await shot('1906-rendu',19,'Le film à emporter','Le studio prépare une vidéo verticale au format WebM.','',org,5)
  }
  if(scene==='export'){
   const proof=await w.evaluate(()=>window.proof)
   if(!proof||proof.bytes<50000)throw Error('Export à contrôler')
   await shot('1907-export',19,'Le montage est enregistré','Le fichier WebM peut être conservé après la sortie.','webm',org,5)
   return {proof,list}
  }
  if(scene==='account'){
   await go('/invite')
   await w.evaluate(()=>localStorage.removeItem('token'))
   await go('/change-password?token=simulation&user='+mail+'&expire=1798500000')
   for(const box of await loc('input[type=password]').all())await box.fill('x'.repeat(12))
   await hover('Réinitialiser le mot de passe')
   await shot('0203b-nouveau',2,'Choisir un nouveau mot de passe','La seconde saisie évite les erreurs de frappe.','','Visiteur',5)
   await click('Réinitialiser le mot de passe')
   await shot('0203c-retour',2,'Retour à la connexion','Le compte est prêt à être utilisé avec son nouveau mot de passe.','reset','Visiteur',4)
   await logged();await go('/account')
   await loc('[name=role]').fill('Présidente du club')
   await hover('Enregistrer mon profil')
   await shot('0206-profil',2,'Le rôle de Camille','Une fonction décrit sa mission dans le club, indépendamment des droits de gestion.','',member)
   await click('Enregistrer mon profil')
   await shot('0207-fiche',2,'La fiche est à jour','Le compte conserve le nom et la fonction choisis.','profile',member,4)
   await click('Modifier mon mot de passe')
   for(const box of await loc('input[type=password]').all())await box.fill('x'.repeat(12))
   await center('Mot de passe actuel',215)
   await btn('Modifier mon mot de passe').click()
   await shot('0208-changer',2,'La sécurité du compte','Le changement du mot de passe est confirmé sur la fiche.','password',member,5)
   await go('/account/delete')
   await shot('0209-controle',2,'Un choix protégé','Avant toute suppression, le membre peut vérifier les conséquences et revenir en arrière.','delete',member,5)
   await go('/account')
   await loc('header button').last().click()
   await hover('Se déconnecter')
   await shot('0210-fin',2,'Quitter son espace','Camille peut fermer sa session depuis le menu de son compte.','',member,4)
   await click('Se déconnecter')
   await shot('0211-reprise',2,'La session est fermée','Un nouvel accès demande une connexion.','signout',member,4)
  }
  if(scene==='home'){
   await logged();await go('/')
   await btn('Clair').click()
   await wait(850)
   await shot('0301-jour',3,'Les couleurs du club','Le tableau de bord suit le thème de l’appareil ou le choix de Camille.','')
   await btn('Sombre').click()
   await wait(550)
   await shot('0302-nuit',3,'Un affichage adapté','Le mode sombre conserve les repères du club.','theme')
   await center('Activité de l’association',10)
   await shot('0303-activite',3,'Le club en chiffres','Les graphiques relient chaque période aux statuts des sorties et au suivi des invitations.','dashboard')
   await center('Itinéraires associés',40)
   await shot('0304-statistiques',3,'Les habitudes du groupe','Le club mesure la place des itinéraires et suit la fréquence des connexions.','dashboard')
   await go('/events')
   await shot('0305-sorties',3,'Toute la saison','Les événements passés et à venir se retrouvent dans la même liste.','')
   await loc('input[placeholder="Rechercher…"]').fill('Galibier')
   await wait(430)
   await shot('0306-recherche',3,'Une recherche, deux éditions','Camille retrouve la sortie de juillet et sa prochaine édition.','agenda')
  }
  if(scene==='brand'){
   await logged();await go('/associations/1')
   await hover('Personnaliser')
   await shot('0401-club',4,'L’identité de HollyBike','Le club réunit son logo, ses photos et sa présentation dans une même fiche.','')
   await click('Personnaliser')
   const frame=w.frameLocator('iframe[title="Identité du club"]')
   const fb=name=>frame.getByText(name,{exact:true})
   await fb('Couleurs').waitFor()
   await wait(400)
   await shot('0402-images',4,'Les images du club','Deux logos, une bannière et une photo par défaut donnent le ton.','brand')
   await fb('Couleurs').click();await fb('Glacier').click()
   await shot('0403-couleurs',4,'Choisir une palette','L’aperçu permet de juger les couleurs avant de les enregistrer.','colors')
   await fb('Présentation').first().click()
   await shot('0404-presentation',4,'Accueillir les nouveaux','La description rappelle le lieu de départ et les habitudes du groupe.','brand')
  }
  if(scene==='invites'){
   await logged();await go('/invitations/new')
   await loc('#invite-name').fill('Nouveaux pilotes de Chambéry')
   await loc('select').nth(1).selectOption({label:'Dans 1 mois'})
   await loc('input[type=number]').fill('12')
   await hover('Créer')
   await shot('0410-creation',4,'Douze places pour les nouveaux','L’invitation ouvre un accès membre pour un mois et douze utilisations.','')
   await click('Créer');await text('Nouveaux pilotes de Chambéry').waitFor()
   await hover(btn('Afficher le QR code'))
   await shot('0411-invitations',4,'Suivre les adhésions','La liste indique la date limite et le nombre d’utilisations de chaque lien.','invite invites')
   await btn('Afficher le QR code').click()
   await hover(btn('Télécharger le QR code'))
   await shot('0412-qr',4,'Un QR code pour le rendez-vous','Le code à télécharger peut être présenté aux futurs membres.','qr')
   const qr=w.waitForEvent('download',{timeout:6500})
   await btn('Télécharger le QR code').click()
   await qr
   await go('/invitations')
   await btn('Désactiver le lien',1).click()
   await shot('0413-fermeture',4,'Mettre fin à une invitation','Le club désactive un lien devenu inutile.','disable',admin,4)
  }
  if(scene==='members'){
   await logged();await go('/users')
   await shot('0420-membres',4,'Les membres du club','Camille retrouve les rôles et les dernières connexions de ses trente-sept membres.','')
   await loc('input[placeholder="Rechercher…"]').fill('Lou Besson')
   await wait(420)
   await hover('Lou Besson')
   await shot('0421-recherche',4,'Retrouver une personne','Quelques lettres suffisent pour isoler la fiche de Lou.','members',admin,5)
   await click('Lou Besson');await text('Parcours enregistrés').waitFor()
   await shot('0422-fiche',4,'Le profil de Lou','Les informations de contact et les parcours autorisés sont accessibles depuis sa fiche.','member membertracks')
   await loc('select').first().selectOption({label:'Administrateur'})
   await click('Sauvegarder')
   await shot('0423-role',4,'Déléguer la gestion','Lou reçoit les droits nécessaires pour administrer le club.','roles')
  }
  if(scene==='reports'){
   await logged();await go('/reports')
   await hover('Clôturer')
   await shot('0430-signalement',4,'Examiner un signalement','La modération peut consulter la photo avant de décider de son retrait.','reports')
   await click('Clôturer')
   await shot('0431-traite',4,'La file est à jour','Le signalement examiné quitte la liste des demandes.','resolve',admin,4)
  }
  if(scene==='polls'){
   await logged();await go('/polls')
   await hover('Nouveau sondage')
   await shot('0501-sondages',5,'Donner la parole au club','Le club distingue les votes en cours des consultations clôturées.','polls',org)
   await click('Nouveau sondage')
   await loc('[name=title]').fill('La première sortie de printemps')
   await loc('[name=note]').fill('Deux samedis au choix pour rejoindre les rives du lac. Déjeuner compris.')
   await click('Ajouter une date')
   await click('Ajouter un parcours')
   for(const i of [0,1]){
    const date=i?'2027-04-17':'2027-04-10'
    await loc('[name=start'+i+']').fill(date+'T09:30')
    await loc('[name=end'+i+']').fill(date+'T16:30')
    await loc('[name=ride'+i+']').fill(i?'Le belvédère de la Chambotte':'Le port de Chanaz')
    await loc('[name=cost'+i+']').fill(i?'25,00':'21,00')
   }
   await loc('[name=level1]').selectOption('moderate')
   await center('Nouveau sondage',0)
   await shot('0502-propositions',5,'Deux dates, deux parcours','Chaque option indique son niveau de difficulté et son budget par personne.','',org)
   await hover('Ouvrir au vote')
   await click('Ouvrir au vote')
   await wait(340)
   await shot('0503-vote',5,'La consultation est ouverte','Les deux dates se croisent avec les deux destinations.','newpoll',org)
   await loc('input[type=checkbox]').first().check()
   await loc('input[type=checkbox]').nth(2).check()
   await loc('input[type=checkbox]').last().check()
   await loc('input[inputmode=decimal]').fill('30')
   await hover('Enregistrer mes choix')
   await shot('0504-disponibilites',5,'Venir à deux','Camille indique les créneaux possibles, son passager et son budget maximal.','',org)
   await click('Enregistrer mes choix')
   await text('Retirer ma réponse').waitFor()
   await shot('0505-decompte',5,'Un vote, deux personnes','Les compteurs distinguent les membres et leurs passagers.','vote',org)
   await click('Retirer ma réponse')
   await shot('0506-retrait',5,'Un empêchement','Camille retire sa réponse et remet ses disponibilités à jour.','withdraw',org,4)
   await click('Clôturer sans sortie')
   await click('Clôturer')
   await shot('0507-cloture',5,'Garder une consultation en archive','Un vote peut être clôturé sans créer de sortie.','closepoll',org,5)
  }
  if(scene==='winner'){
   await logged();await go('/polls/'+slugs['poll-club'])
   await hover('Créer le brouillon')
   await shot('0510-resultats',5,'Le choix du groupe','Le nombre de membres et de passagers révèle le créneau le plus demandé.','tally',org)
   await click('Créer le brouillon')
   await shot('0511-decision',5,'Retenir la proposition','Camille confirme le choix qui servira à préparer la sortie.','',org,4)
   await loc('dialog[open]').getByRole('button',{name:'Créer le brouillon',exact:true}).click()
   await wait(700)
   await shot('0512-brouillon',5,'Du vote au brouillon','Le brouillon reprend la destination et le créneau retenus.','draftpoll',org)
  }
  if(scene==='create'||scene==='checkpublish'){
   await logged();await go('/events/new')
   await loc('input').first().fill('Le Galibier au lever du jour')
   await loc('textarea').first().fill('Rendez-vous au Bourg-d’Oisans. Café à La Grave et regroupement au col du Lautaret.')
   await loc('input[type=datetime-local]').nth(0).fill('2027-08-08T07:30')
   await loc('input[type=datetime-local]').nth(1).fill('2027-08-08T14:00')
   await hover(loc('button[type=submit]').last())
   if(scene==='create')await shot('0601-sortie',6,'Préparer le départ','Le nom, les horaires et les rendez-vous donnent le cadre de la journée.','',org)
   await loc('button[type=submit]').last().click()
   await text('Ajouter une étape').waitFor()
   if(scene==='create')await shot('0602-creation',6,'Un brouillon à compléter','Camille peut encore ajuster son programme avant la publication.','create',org)
   await loc('fieldset select').first().selectOption({label:'La route du Galibier'})
   await loc('input[placeholder*="facultatif"]').first().fill('Du Bourg-d’Oisans à Valloire')
   await hover('Ajouter une étape')
   if(scene==='create')await shot('0603-etape',6,'Du Bourg-d’Oisans à Valloire','Le tracé du Galibier est déjà dans la bibliothèque du club.','',org)
   await click('Ajouter une étape')
   await text('Renommer').waitFor()
   await center(text(/Programme de la sortie/),160)
   if(scene==='create')await shot('0604-itineraire',6,'Le tracé rejoint le programme','Les étapes et le dénivelé permettent de vérifier le parcours.','step',org)
   await loc('label').filter({hasText:'Budget (€)'}).first().locator('input').fill('228')
   await loc('input[type=number]').nth(2).fill('15')
   await loc('input[type=number]').nth(4).fill('10')
   await center('Programme de la sortie',85)
   if(scene==='create')await shot('0605-pauses',6,'Intégrer les pauses','Le café à La Grave et le regroupement décalent les heures de passage.','pauses info',org)
   await click('Enregistrer et publier')
   await text('Confirmer la publication').waitFor()
   if(scene==='create')await shot('0606-verification',6,'La dernière vérification','Camille relit le programme et le budget tels que le groupe les verra.','',org,7)
   await click('Confirmer la publication')
   await text('Ajouter au calendrier').waitFor()
   await center('Ajouter au calendrier',150)
   if(scene==='create')await shot('0607-publication',6,'La sortie est publiée','L’itinéraire et les horaires sont prêts pour les inscriptions.','publish',org)
   if(scene==='checkpublish'){
    await go('/events')
    await loc('input[placeholder="Rechercher…"]').fill('Le Galibier au lever du jour')
    await text(/Le Galibier au lever du jour/).waitFor()
    await wait(450)
    await shot('2350-publie',23,'Le Galibier est au programme','La sortie du 8 août apparaît dans la liste des événements du club avec le statut « Prévu ».','publish',org,6)
   }
  }
  if(scene==='calendar'){
   await logged();await event('sommet')
   await hover('Ajouter au calendrier')
   const download=w.waitForEvent('download',{timeout:5000})
   await click('Ajouter au calendrier')
   if(!(await download).suggestedFilename().endsWith('.ics'))throw Error('Export ICS')
   await shot('0608-agenda',6,'Garder la date','Le calendrier personnel peut importer le fichier de la sortie.','calendar',org)
  }
  if(scene==='trip'){
   await logged();await event('trip')
   const voyage=text(/^Voyage · /)
   await center(voyage,24)
   await shot('0901-sejour',9,'Trois vallées en itinérance','Le programme rassemble les étapes, les horaires et les budgets de chaque journée.','trip',org,8)
   await click('Modifier')
   await center('Étapes disponibles',190)
   await shot('0902-journee',9,'Choisir les étapes du jour','Camille rattache les étapes du trajet à la journée correspondante.','day',org)
   await center('Réservations',40)
   await shot('0903-reservations',9,'Prévenir les hébergeurs','Les heures et la confirmation de chaque réservation restent visibles.','bookings',org)
   await center(text('Ajouter une chambre'),56)
   await shot('0904-chambres',9,'Répartir les chambres','La liste des inscrits permet de constituer les chambres du groupe.','rooms',org,7)
  }
  if(scene==='inbox'){
   await logged();await go('/notifications')
   await hover('Préférences')
   await shot('1501-notifications',15,'Les nouvelles du club','Le changement de rendez-vous et les places libérées sont réunis dans les notifications.','inbox')
   await click('Préférences')
   await loc('label').filter({hasText:'Heures silencieuses'}).locator('input').check()
   await loc('input[type=time]').first().fill('21:30')
   await loc('input[type=time]').nth(1).fill('07:00')
   await loc('label').filter({hasText:'Nouvelles sorties'}).locator('input').uncheck()
   await hover('Enregistrer')
   await shot('1502-heures',15,'Du calme après 21 h 30','Camille adapte les alertes Android à ses horaires et conserve les avis météo.','')
   await click('Enregistrer')
   await shot('1503-preferences',15,'Les alertes sont réglées','Les messages restent accessibles dans le centre de notifications.','prefs quiet')
   await click(/^Non lues ·/)
   await click('Marquer comme lue',1)
   await wait(260)
   await hover('Voir la sortie →')
   await shot('1504-lecture',15,'Les messages qui restent à lire','Le filtre et le compteur suivent les alertes déjà consultées.','read')
   await click('Voir la sortie →')
   await text('Ajouter au calendrier').waitFor()
   await shot('1505-ouverture',15,'Du message au rendez-vous','Un clic sur la notification rouvre la fiche du Lac à deux.','openalert')
  }
  if(scene==='gallery'){
   await logged();await event('galibier')
   await center('Galerie',35)
   await hover(w.getByAltText('Agrandir la photo 2'))
   await shot('1701-mosaique',17,'Les photos de la sortie','Les six participants retrouvent les points de vue de la journée.','',org)
   await w.getByAltText('Agrandir la photo 2').click()
   await shot('1702-photo',17,'Une pause dans les Alpes','Un clic agrandit la photo pour revoir les détails du paysage.','gallery',org)
   await go('/events/'+slugs.galibier)
   await center('Galerie',35)
   await click('Mes photos')
   await hover('Limiter aux inscrits')
   await shot('1703-auteur',17,'Les photos de Camille','Le filtre isole les deux images qu’elle a partagées.','mine',org)
   await click('Limiter aux inscrits')
   await shot('1704-partage',17,'Choisir les destinataires','La confirmation précise ce qui restera visible dans le film.','',org)
   await loc('dialog[open]').getByRole('button',{name:'Limiter aux inscrits',exact:true}).click()
   await text('Partager avec l’association').waitFor()
   await shot('1705-cercle',17,'Un album réservé au groupe','Les inscrits conservent les photos dans leur film souvenir.','visibility',org)
   await w.getByAltText('Agrandir la photo 1').click()
   await btn('Supprimer ma photo').click()
   await shot('1706-retrait',17,'Retirer une photo','Avant le retrait définitif, HollyBike indique son effet sur les prochains montages.','',org)
   await loc('dialog[open]').getByRole('button',{name:'Supprimer',exact:true}).click()
   await text('Photo supprimée').waitFor()
   await shot('1707-suppression',17,'L’album est à jour','Le cliché retiré disparaît de la galerie.','removephoto',org,4)
  }
  if(scene==='summary'){
   await logged();await event('galibier')
   await hover('Voir le débrief')
   await shot('2001-bilan',20,'Les chiffres du Galibier','Le bilan rapproche la distance planifiée et les kilomètres cumulés du groupe.','',org)
   await click('Voir le débrief')
   await text('Débrief de l’étape').waitFor()
   await wait(340)
   await center('Débrief de l’étape',35)
   await shot('2002-debrief',20,'Le profil des virages','Chaque secteur de l’étape a sa propre densité de virages.','debrief',org)
   await center(text('Indicateur'),130)
   await shot('2003-comparaison',20,'Le groupe comme repère','La médiane des autres inscrits permet de comparer les temps et le dénivelé.','debrief',org)
  }
  if(scene==='finance'){
   await logged();await event('galibier')
   await center('Exporter CSV',28)
   await hover('Déjeuner à Valloire')
   await shot('2101-depenses',21,'Qui doit combien ?','La compensation réduit les virements nécessaires pour équilibrer les comptes.','expenses balance',org,7)
   await click('Déjeuner à Valloire')
   await hover(btn('Modifier la dépense'))
   await shot('2102-parts',21,'Une répartition sur mesure','Camille vérifie la part de chaque personne sur l’addition du déjeuner.','split',org,7)
   await btn('Modifier la dépense').click()
   await shot('2103-correction',21,'Retrouver le détail des frais','Le montant, le payeur et la répartition peuvent être corrigés.','',org,6)
   await loc('textarea[placeholder=Description]').last().fill('Déjeuner de groupe au retour du col')
   await w.getByRole('button',{name:'Enregistrer',exact:true}).last().click()
   await wait(310)
   await shot('2104-edition',21,'La dépense est corrigée','La fiche conserve les parts choisies et le libellé actualisé.','editexpense',org)
   await go('/events/'+slugs.galibier)
   await center('Exporter CSV',30)
   await hover('Exporter CSV')
   const csv=w.waitForEvent('download')
   await click('Exporter CSV')
   if(!(await csv).suggestedFilename().endsWith('.csv'))throw Error('Export CSV')
   await shot('2105-csv',21,'Un relevé par sortie','Les dépenses autorisées peuvent être téléchargées au format CSV.','csv',org,5)
   await go('/associations/1')
   await loc('#report-start').fill('2026-07-01')
   await loc('#report-end').fill('2026-07-31')
   await hover('Télécharger la période')
   const report=w.waitForEvent('download')
   await click('Télécharger la période')
   if(!(await report).suggestedFilename().endsWith('.csv'))throw Error('Relevé de période')
   await shot('2106-club',21,'Le mois de juillet au club','Le trésorier choisit une période précise ou une année entière.','reportcsv',admin)
  }
  if(scene==='garage'){
   await logged();await go('/garage')
   await hover('Modifier')
   await shot('2201-garage',22,'Le garage de Camille','Camille sélectionne l’une de ses deux motos pour les prochains trajets.','garage',member)
   await click('Modifier')
   await shot('2202-moto',22,'La fiche de la Tracer','La capacité du réservoir et la consommation servent à préparer le ravitaillement.','',member)
   await loc('input[name=consumption]').fill('4.8')
   await click('Enregistrer')
   await text('Moto active').waitFor()
   await shot('2203-fiche',22,'Des réglages personnalisés','Les informations de la moto restent associées au compte.','bike',member,5)
   await click('Activer')
   await shot('2204-active',22,'Changer de monture','Camille sélectionne sa deuxième moto pour la prochaine sortie.','active',member)
   await click('Activer')
   await center('Restaurer',320)
   await hover('Restaurer')
   await shot('2205-archive',22,'Garder une ancienne moto','L’historique d’une moto archivée reste accessible.','',member)
   await click('Restaurer')
   await shot('2206-restauration',22,'Retrouver son historique','La Honda rejoint les motos disponibles.','archive',member,5)
  }
  if(scene==='service'){
   await logged();await go('/garage')
   await click('Entretien')
   await text('Actualiser le compteur').waitFor()
   await hover('Planifier un entretien')
   await shot('2207-entretien',22,'Le prochain entretien','Le compteur, les frais et les échéances se consultent par moto.','maintenance',member)
   await loc('input[name=km]').first().fill('19292')
   await click('Actualiser le compteur')
   await shot('2208-compteur',22,'Un relevé plus récent','Le kilométrage réel sert de référence pour les prochaines échéances.','odometer',member,5)
   await click('Planifier un entretien')
   await loc('input[name=date]').fill('2027-03-19')
   await loc('input[name=km]').last().fill('21000')
   await loc('[name=note]').fill('Contrôle avant les premières sorties du printemps')
   await hover('Enregistrer')
   await shot('2209-intervention',22,'Prévoir la révision','Camille fixe une date et un seuil au compteur avant le printemps.','',member)
   await click('Enregistrer')
   await text('Contrôle avant les premières sorties du printemps').waitFor()
   await shot('2210-echeance',22,'L’échéance est inscrite','La nouvelle opération rejoint la liste des entretiens à venir.','service',member)
   await center('Historique',35)
   await hover('Télécharger la facture')
   const invoice=w.waitForEvent('download')
   await click('Télécharger la facture')
   await invoice
   await shot('2211-facture',22,'Les factures à portée de main','Chaque intervention peut conserver son justificatif.','invoice',member)
  }
  if(scene==='atlas'){
   await logged();await go('/garage')
   await click('Carnet de route')
   await wait(360)
   await shot('2212-carnet',22,'Les trajets du compte','Le carnet donne accès à la balade d’origine et à la moto utilisée.','log',member)
   await loc('select').nth(1).selectOption({index:2})
   await shot('2213-affectation',22,'Une moto pour chaque trajet','Camille corrige l’affectation du trajet directement dans le carnet.','assign',member)
   await click('Carte et badges')
   await text('Mes routes').waitFor({timeout:12000})
   await btn('Recentrer').waitFor({timeout:22000});await wait(750)
   await center('Mes routes',25)
   await shot('2214-atlas',22,'Les routes déjà parcourues','Les enregistrements permettent d’estimer les départements et les cols traversés.','atlas',member,7)
   await loc('[aria-label="Trajet sur la carte"]').selectOption({index:1})
   await wait(1850)
   await shot('2214b-zoom',22,'La Corniche de l’Estérel','Le carnet isole le parcours choisi sur la carte.','atlas',member)
   await center(text(/^Mes badges ·/),25)
   await hover('À débloquer')
   await shot('2215-badges',22,'La progression de Camille','Le niveau, les points et le prochain objectif s’appuient sur les trajets du compte.','',member)
   await click('À débloquer')
   await shot('2216-objectifs',22,'La prochaine distinction','Le filtre rassemble les badges à conquérir et les progrès déjà réalisés.','badges',member)
   await click(/^Les [0-9]+ niveaux/)
   await shot('2217-niveaux',22,'Les paliers à franchir','Chaque niveau indique le nombre de points nécessaires.','badges',member)
  }
  if(scene==='registration'){
   await logged();await event('open1')
   await center('Participants',38)
   await loc('select[aria-label="Équipage"]').first().selectOption({index:1})
   await hover('M’inscrire')
   await shot('0701-rejoindre',7,'Rejoindre une balade','Camille choisit une place passager auprès d’un pilote déjà inscrit.','',admin)
   await click('M’inscrire')
   await text('Vous participez').waitFor()
   await shot('0702-inscrit',7,'Une place réservée','L’inscription est confirmée et Camille rejoint la liste des participants.','register',admin)
   await click('Quitter la sortie')
   await shot('0703-liberer',7,'Un changement de programme','Une confirmation protège la place de Camille avant sa désinscription.','',admin,4)
   await click('Quitter')
   await text('M’inscrire').waitFor()
   await shot('0704-retrait',7,'La place redevient disponible','Une autre personne peut désormais rejoindre la sortie.','leave',admin,4)
   await event('full')
   await center('Participants',38)
   await hover('Rejoindre la liste d’attente')
   await shot('0705-complet',7,'Quand la sortie est complète','Le club propose de conserver la demande pour la prochaine place compatible.','',admin)
   await click('Rejoindre la liste d’attente')
   await text(/En attente · rang/).waitFor()
   await shot('0706-attente',7,'La demande est enregistrée','Camille retrouve son rang et peut encore retirer sa demande.','wait',admin)
   await state('offer=1')
   await event('full')
   await center('Participants',38)
   await hover('Confirmer ma place')
   await shot('0707-place',7,'Une place se libère','Une échéance accompagne la proposition de place.','',admin)
   await click('Confirmer ma place')
   await text('Vous participez').waitFor()
   await shot('0708-confirmer',7,'La réservation est confirmée','La place réservée devient une inscription au départ.','offer',admin)
  }
  if(scene==='limits'){
   await logged();await event('queue')
   await click(/^Capacité et liste/)
   await center(text(/^Capacité et liste/),20)
   await loc('[name=minutes]').fill('90')
   await hover('Enregistrer les limites')
   await shot('0710-capacite',7,'Huit inscrits, sept motos','Le passager occupe une place sans ajouter de moto au convoi.','',org)
   await click('Enregistrer les limites')
   await text('Inscriptions mises à jour').waitFor()
   await center('Enregistrer les limites',170)
   await hover('Donner la priorité')
   await shot('0711-limites',7,'Un délai de réponse adapté','Le club laisse quatre-vingt-dix minutes pour accepter une place disponible.','capacity',org)
   await click('Donner la priorité')
   await shot('0712-priorite',7,'Ajuster l’ordre des demandes','L’organisateur voit immédiatement la nouvelle priorité.','priority',org)
  }
  if(scene==='group'){
   await logged();await event('sommet')
   await center('Participants',34)
   await hover(text(/^Groupe · Présences/))
   await shot('0713-groupe',7,'Les inscrits au Galibier','Le club retrouve les rôles, les inscriptions et le détail du groupe.','participants',org)
   await click(/^Groupe · Présences/)
   await center('Mon groupe',86)
   await hover('Je suis sur place')
   await shot('0714-pointage',7,'Le jour du départ','Chaque personne peut signaler sa présence ou prévenir le groupe d’un retard.','',org)
   await click('Je suis sur place')
   await text('Sur place').waitFor()
   await hover('Répartir',2)
   await shot('0715-presence',7,'Le pointage avance','Les personnes encore attendues restent identifiables.','attendance',org)
   await click('Répartir',2)
   await loc('dialog[open] select').nth(1).selectOption('steady')
   await loc('dialog[open] select').nth(2).selectOption('lead')
   await hover('Enregistrer le groupe')
   await shot('0716-rythme',7,'Choisir un ouvreur','Le club confie le groupe régulier à un pilote identifié.','',org)
   await click('Enregistrer le groupe')
   await text('Régulier · Ouvreur').waitFor()
   await shot('0717-repartition',7,'Le nouveau groupe est visible','L’allure et la responsabilité figurent sous le nom du pilote.','pace duty',org)
   await click('Répartir',3)
   await loc('dialog[open] select').first().selectOption({index:1})
   await hover('Enregistrer le groupe')
   await shot('0718-binome',7,'Voyager à deux','Le passager choisit un pilote parmi les membres disponibles.','',org)
   await click('Enregistrer le groupe')
   await text(/· Passager/).waitFor()
   await shot('0719-equipage',7,'Un seul équipage','Le passager apparaît dans la répartition des groupes.','duo',org)
  }
  if(scene==='participants'){
   await logged();await event('sommet')
   await center('Participants',30)
   await hover('Ajouter des participants')
   await shot('0720-participants',7,'Compléter la liste','Les organisateurs peuvent aussi inscrire des membres au départ.','',org)
   await click('Ajouter des participants')
   await loc('dialog[open] input[placeholder="Rechercher…"]').fill('Lou Besson')
   await wait(640)
   await loc('dialog[open] input[type=checkbox]').first().check()
   await hover(loc('dialog[open]').getByRole('button',{name:/^Ajouter \(/}))
   await shot('0721-ajout',7,'Choisir parmi les membres','La sélection présente les personnes qui peuvent encore rejoindre la balade.','',org)
   await loc('dialog[open]').getByRole('button',{name:/^Ajouter \(/}).click()
   await text('Participants ajoutés').waitFor()
   await hover(btn('Nommer organisateur'))
   await shot('0722-inscription',7,'Le groupe s’agrandit','L’inscription supplémentaire figure maintenant dans le relevé de la sortie.','addpeople',org)
   await btn('Nommer organisateur').click()
   await text('Participation mise à jour').waitFor()
   await shot('0723-coorganisation',7,'Partager l’organisation','Un autre participant peut désormais aider à gérer cette sortie.','promote',org)
  }
  if(scene==='signal'){
   await logged();await event('live')
   await click(/^Groupe · Présences/)
   await center('Mon statut · à l’arrêt',120)
   await hover('Besoin d’essence')
   await shot('1401-besoin',14,'À l’arrêt, prévenir le groupe','Le statut distingue un besoin d’essence, une pause et une panne.','',admin)
   await click('Besoin d’essence')
   await wait(340)
   await shot('1402-statut',14,'Un message dans le groupe','Le statut de Camille indique aux autres pilotes pourquoi elle s’est arrêtée.','signal',admin)
  }
  if(scene==='gpx'){
   await logged();await go('/journeys')
   await hover('Importer un trajet')
   await shot('0801-bibliotheque',8,'Les parcours du club','Le club conserve ses itinéraires et les remet à disposition pour d’autres sorties.','library')
   await click('Importer un trajet')
   await loc('input[placeholder=Nom]').fill('Galibier · par le col du Lautaret')
   const source=await w.request.get(root+'/api/journeys/'+slugs['route-galibier'])
   const file=await w.request.get(root+(await source.json()).file)
   await loc('input[type=file]').first().setInputFiles({name:'Galibier.geojson',mimeType:'application/geo+json',buffer:await file.body()})
   await hover('Créer')
   await shot('0802-import',8,'Importer un itinéraire existant','Le club peut ajouter ses propres fichiers GPX ou GeoJSON.','')
   await click('Créer')
   await wait(720)
   await shot('0803-fichier',8,'Le parcours rejoint la bibliothèque','Le nouveau tracé est disponible pour préparer une prochaine sortie.','import')
  }
  if(scene==='stages'){
   await logged();await event('trip')
   const exportBtn=btn(/Télécharger l’itinéraire GPX/)
   await center(exportBtn,90)
   await hover(exportBtn)
   const download=w.waitForEvent('download',{timeout:8000})
   await exportBtn.click()
   if(!(await download).suggestedFilename().endsWith('.gpx'))throw Error('Export GPX')
   await shot('1201-gpx',12,'Emporter toutes les étapes','Un seul fichier GPX regroupe les tracés de la sortie.','stages',org)
  }
  if(scene==='kick'){
   await logged();await event('sommet')
   await center('Participants',30)
   await hover(btn('Retirer Lou Besson'))
   await shot('0724-retrait',7,'Un imprévu avant le départ','Le retrait d’une participante demande confirmation.','',org)
   w.once('dialog',d=>d.accept())
   await btn('Retirer Lou Besson').click()
   await btn('Retirer Lou Besson').waitFor({state:'detached'})
   await shot('0725-effectif',7,'Une place libérée','Le groupe tient compte du désistement de Lou.','kick',org)
  }
  if(scene==='privacy'){
   await logged();await go('/')
   await hover('CGU et confidentialité')
   await shot('0221-conditions',2,'Des règles accessibles','La politique de confidentialité est toujours à portée de main.','',admin)
   await click('CGU et confidentialité')
   await go('/privacy-policy')
   await shot('0222-consultation',2,'Un sommaire pour se repérer','Camille retrouve les règles du service et les usages de ses données.','privacy',member)
   await loc('input[placeholder^="Ex. localisation"]').fill('localisation')
   await wait(550)
   await shot('2301-recherche',23,'Un point précis sur la localisation','La recherche dirige vers les articles qui parlent de localisation.','legal',member)
  }
  if(scene==='intro'){
   await logged();await state('intro=1');await go('/')
   await wait(1250)
   await hover('Terminer')
   await shot('0291-premierspas',2,'Démarrer un nouveau club','La visite guidée conduit jusqu’à la création du premier lien d’invitation.','onboarding',admin)
   await click('Terminer')
   await wait(930)
   await shot('0292-configuration',2,'Le club est prêt','Toutes les rubriques deviennent accessibles.','onboarding',admin)
  }
  if(scene==='agenda'){
   await logged()
   for (const [mode,button,id,name,title,caption] of [
    ['suggest','Ouvrir la sortie','discover','0308','À découvrir','Lorsque son agenda est libre, Camille trouve une sortie proposée par le club.'],
    ['live','Suivre le groupe','today','0310','Une sortie en cours','Camille rejoint la fiche de la sortie depuis le tableau de bord.'],
    ['galibier','Bilan et souvenirs','last','0312','Le dernier rendez-vous','Après le retour, le bilan de la précédente sortie reste à portée de main.']
   ]){
    await state('next='+mode);await go('/');await wait(520)
    await hover(button)
    await shot(name+'-raccourci',3,title,caption,'',admin)
    await click(button);await wait(780)
    await shot(String(+name+1).padStart(4,'0')+'-ouverture',3,mode==='suggest'?'La proposition du club':mode==='live'?'Retrouver les inscrits':'Les chiffres du Galibier',mode==='suggest'?'Les informations de la sortie aident Camille à décider si elle souhaite venir.':mode==='live'?'Le récapitulatif situe le groupe et son programme.':'La fiche rassemble les kilomètres du groupe et ses souvenirs.',id,admin)
   }
  }
  if(scene==='branches'){
   await logged();await state('role=Root');await go('/associations')
   await hover('Créer une association')
   await shot('0430-associations',4,'Administrer plusieurs clubs','Une seule plateforme peut héberger les espaces de plusieurs associations.','',superadmin)
   await click('Créer une association')
   await loc('input[placeholder^=Nom]').fill('Les Virages du Vercors')
   await hover('Créer')
   await shot('0431-creer',4,'Accueillir une association','Une nouvelle structure commence par un nom.','',superadmin)
   await click('Créer');await wait(850)
   await shot('0432-fiche',4,'Un espace pour le Vercors','Le nouvel espace présente ses propres membres, sorties et trajets.','newclub',superadmin)
   await go('/associations')
   await loc('input[placeholder="Rechercher…"]').fill('Vercors');await wait(510)
   await hover('Les Virages du Vercors')
   await shot('0433-recherche',4,'Trouver le bon espace','Une recherche isole le club à administrer.','',superadmin)
   await click('Les Virages du Vercors')
   await loc('input[type=text]').first().fill('Virages du Vercors')
   await hover('Sauvegarder')
   await shot('0434-edition',4,'Modifier le nom du club','Le responsable décide du nom de la structure et de son statut.','clubs',superadmin)
   await click('Sauvegarder');await wait(560)
   await shot('0435-statut',4,'Le nom est à jour','La nouvelle identité apparaît dans la fiche du club.','clubstate',superadmin)
   await go('/associations/2');await center('Zone de danger');await hover('Supprimer')
   await shot('0436-gestion',4,'Une zone à part','L’action de suppression est isolée des opérations courantes.','',superadmin)
   await click('Supprimer');await wait()
   await shot('0437-controle',4,'La confirmation reste indispensable','Une demande de suppression peut encore être abandonnée.','clubdelete',superadmin)
  }
  if(scene==='conf'){
   await logged();await state('role=Root&setup=1');await go('/conf')
   await shot('2302-configuration',23,'Une installation dédiée','Les administrateurs de l’instance retrouvent les réglages de connexion et de messagerie.','setup',superadmin)
   await center('S3',230)
   await shot('2303-stockage',23,'Le choix du stockage','Le club peut configurer un espace local, un serveur FTP ou un stockage S3.','setup',superadmin)
  }
  if(scene==='transfer'){
   await logged();await go('/journeys')
   const downloadButton=btn('Télécharger le trajet')
   await hover(downloadButton)
   await shot('0804-transfert',8,'Retrouver le GPX','Chaque trajet enregistré peut être téléchargé pour le partager.','',admin)
   const download=w.waitForEvent('download',{timeout:8000});await downloadButton.click()
   if(!(await download).suggestedFilename().endsWith('.gpx'))throw Error('Transfert incomplet')
   await wait(340)
   await hover(btn('Supprimer La route du Galibier'))
   await shot('0805-entretien',8,'Conserver une copie du parcours','Le fichier est téléchargé avant toute intervention sur la bibliothèque.','gpx',admin)
   await btn('Supprimer La route du Galibier').click()
   await hover('Annuler')
   await shot('0806-conserver',8,'Avant de supprimer un parcours','La confirmation permet de vérifier le nom du trajet et de revenir en arrière.','deletegpx',admin)
   await click('Annuler')
  }
  if(scene==='copy'){
   await logged();await event('galibier')
   await hover('Réutiliser l’itinéraire')
   await shot('0609-reprise',6,'Repartir sur un parcours éprouvé','Camille reprend le tracé du Galibier pour un prochain rendez-vous.','',org)
   await click('Réutiliser l’itinéraire')
   await hover('Créer le brouillon')
   await shot('0610-copie',6,'Ce qui sera conservé','Les étapes et les pauses sont reprises. Les inscriptions restent liées à la première sortie.','',org)
   await click('Créer le brouillon')
   await btn('Enregistrer et publier').waitFor()
   await shot('0611-brouillon',6,'Une nouvelle édition à préparer','Le parcours est déjà là. Il reste à fixer la date du nouveau départ.','copy',org)
   await center(btn('Renommer'),500)
   await hover('Renommer')
   await shot('0612-etapenom',6,'Adapter l’étape à la sortie','L’organisateur peut préciser le nom de chaque étape.','',org)
   await click('Renommer')
   const modal=loc('dialog[open]')
   await modal.locator('input').fill('Le Galibier par le Lautaret')
   await hover(modal.getByRole('button',{name:'Enregistrer'}))
   await shot('0613-renommer',6,'Nommer le passage clé','Le nouvel intitulé met en avant le versant choisi.','',org)
   await modal.getByRole('button',{name:'Enregistrer'}).click();await wait(460)
   await center(btn('Renommer'),510)
   await shot('0614-renomme',6,'Le programme est à jour','Le nouveau nom distingue cette étape du parcours d’origine.','renamestep',org)
   await btn('Retirer').click()
   await hover('Retirer l’étape')
   await shot('0615-retrait',6,'Revoir le programme','Le club conserve le tracé dans sa bibliothèque même en cas de retrait.','',org)
   await click('Retirer l’étape')
   await text('Aucune étape prévue.').waitFor()
   await center('Aucune étape prévue.',210)
   await shot('0616-sansetape',6,'Une étape à remplacer','L’organisateur peut choisir un autre parcours ou importer un GPX.','removestep',org)
   await btn('Supprimer').click()
   await hover('Retour')
   await shot('0617-conserver',6,'Une dernière vérification','La suppression d’un brouillon demande une confirmation explicite.','removeevent',org)
   await click('Retour')
  }
  if(scene==='switchstep'){
   await logged();await event('trip')
   await center(btn('Activer'),530);await hover(btn('Activer'))
   await shot('0618-etape',6,'Enchaîner les étapes','La prochaine étape est prête à prendre le relais.','',org)
   await btn('Activer').click();await wait(640)
   await center(text('Étape active'),50)
   await shot('0619-active',6,'Une étape mise en avant','Le repère « Étape active » passe au parcours sélectionné.','activestep',org)
  }
  if(scene==='cancel'||scene==='end'){
   await logged()
   const end=scene==='end'
   await event(end?'live':'duo');await wait(740)
   const action=end?'Clôturer la sortie pour tous':'Annuler la sortie',confirm=end?'Clôturer pour tous':'Confirmer l’annulation'
   await center(btn(action),360);await hover(action)
   await shot(end?'0623-retour':'0620-annulation',6,end?'Le groupe est rentré':'Un départ à reporter',end?'L’organisateur peut terminer la sortie pour tous les inscrits.':'L’organisateur demande l’annulation depuis la fiche de la sortie.','',org)
   await click(action)
   await hover(confirm)
   await shot(end?'0624-controle':'0621-controle',6,end?'Vérifier les enregistrements':'Vérifier les inscriptions',end?'Camille vérifie qu’aucun enregistrement n’est encore ouvert.':'Le club mesure combien d’inscrits seront prévenus.','',org)
   await click(confirm);await wait(980)
   await center(loc('h2').first(),220)
   await shot(end?'0625-terminee':'0622-annulee',6,end?'Le bilan prend le relais':'Une annulation visible',end?'Le groupe peut retrouver le bilan de la sortie et ajouter ses photos.':'Le changement de statut est visible sur la fiche.',end?'end':'cancel',org)
  }
  if(scene==='receipt'){
   await logged();await state('beforeExpense=1');await event('galibier')
   await center('Exporter CSV',28);await hover('Ajouter')
   await shot('2100a-ajout',21,'Ajouter une dépense','Camille prépare le remboursement du panier réservé pour le retour.','',org)
   await click('Ajouter')
   const modal=loc('dialog[open]')
   await modal.locator('input[placeholder=Nom]').fill('Panier supplémentaire')
   await modal.locator('textarea').fill('Sandwich réservé pour le retour')
   const date=modal.locator('input[type=text]').nth(1)
   await date.fill('17/07/2026');await date.press('Tab')
   await modal.locator('input[placeholder=Somme]').fill('8,50')
   const receipt=await w.request.get(root+'/media/galibier-20261227-022140/receipts/HB-017-03.jpg')
   await modal.locator('input[type=file]').setInputFiles({name:'Panier.jpg',mimeType:'image/jpeg',buffer:await receipt.body()})
   await hover(modal.getByRole('button',{name:'Ajouter',exact:true}))
   await shot('2100b-justificatif',21,'Un justificatif pour chaque frais','Le montant, la date et la photo du ticket peuvent être enregistrés ensemble.','',org)
   await modal.getByRole('button',{name:'Ajouter',exact:true}).click()
   await text('Panier supplémentaire').waitFor()
   await center('Exporter CSV',28)
   await shot('2100c-frais',21,'Le panier rejoint le bilan','Le groupe retrouve la dépense dans les comptes de la sortie.','expense',org)
  }
  if(scene==='map'||scene==='roadcopy'){
   await logged();if(scene==='map'){
   await go('/journeys')
   const galibier=w.getByRole('link',{name:'Voir La route du Galibier',exact:true})
   await hover(galibier)
   await shot('0807-ouvrir',8,'Retrouver un tracé','Le club peut ouvrir le parcours du Galibier directement depuis sa bibliothèque.','',admin)
   await galibier.click();await wait(9600)
   await loc('.maplibregl-canvas').first().waitFor()
   target=text('Roadbook')
   await shot('0808-apercu',8,'Une carte et tous les outils','La ligne du parcours permet de retrouver la route avant d’ouvrir le roadbook.','journey',admin,7)
   await text('Roadbook').click({force:true,timeout:16000})
   }else await go('/roadbook?journey='+slugs['route-galibier'])
   await wait(14100)
   target=text('Modifier une copie')
   await shot('0809-copie',8,'Conserver le trajet de départ','Le club retrouve les points de passage du Galibier dans le roadbook.','',admin,7)
   await text('Modifier une copie').click({force:true,timeout:12000})
   await wait(14200)
   await shot('0810-edition',8,'Une version à adapter','Les modifications se font sur une copie. Le parcours de la bibliothèque reste disponible.','clone',admin,7)
  }
  if(scene==='stats'){
   await logged();await go('/user-journey/'+slugs['rgalibier.1.0'])
   await wait(5500)
   await shot('2005-releve',20,'Les mesures du trajet','Le relevé du Galibier associe les données du parcours à sa carte.','stats',member,7)
  }
  if(scene==='live'){
   await logged()
   const [detail,members]=await Promise.all(['/details','/participations'].map(async path=>(await w.request.get(root+'/api/events/'+slugs.live+path)).json()))
   const route=(await (await w.request.get(root+detail.current_journey.file)).json()).geometry.coordinates
   await w.routeWebSocket('**/api/connect',ws=>ws.onMessage(msg=>{
    const {channel}=JSON.parse(msg)
    const send=data=>ws.send(JSON.stringify({channel,data}))
    send({type:'subscribed',subscribed:true})
    members.data.slice(0,5).forEach(({user},i)=>{
     const [longitude,latitude]=route[Math.floor((0.31+i*.062)*route.length)]
     send({type:'receive-user-position',user:user.id,longitude,latitude,speed:14+i,time:new Date().toISOString()})
    })
   }))
   await event('live')
   await center(btn('Suivre le groupe'),245);await hover(btn('Suivre le groupe'))
   await shot('1403-suivre',14,'Où est le groupe ?','Pendant la sortie, le suivi se lance depuis la fiche du club.','',org)
   await btn('Suivre le groupe').click();await text(/^En direct · 5 positions/).waitFor({timeout:11000})
   await wait(9600)
   await center(btn('Recentrer'),95)
   await btn('Recentrer').click({timeout:18000});await wait(1550)
   await shot('1404-positions',14,'Les positions partagées','Le suivi rassemble les positions récentes et distingue les membres par leur nom.','live',org,7)
   await click('Fermer le suivi')
  }
  if(scene==='fuel'){
   await logged();await go('/fuel?journey='+slugs['route-galibier'])
   await wait(10500)
   const bike=btn(/^Utiliser ma /)
   target=bike
   await shot('1101-moto',11,'Choisir sa moto','Camille reprend les paramètres de la moto active dans son garage.','',member)
   await bike.click({force:true,timeout:14000})
   await wait(12400)
   await w.frameLocator('iframe').getByText('Ma moto',{exact:true}).first().click({timeout:11000})
   await wait(850)
   await shot('1102-consommation',11,'Les réglages du garage','Le carburant, le réservoir et la consommation de cette moto sont repris à la demande.','fuelbike',member,7)
   return {list,prefs:await w.evaluate(()=>Object.keys(localStorage).filter(k=>k.endsWith('.fuel')).map(k=>JSON.parse(localStorage[k]).bike)),body:await w.frameLocator('iframe').locator('body').innerText()}
  }
  if(scene==='variant'){
   await logged();await state('west=1');await go('/conditions?journey='+slugs['route-duingt'])
   await hover('Chercher une variante')
   await shot('0811-avis',8,'Des travaux sur la rive ouest','L’avis indique à quel kilomètre le tracé passe à proximité des travaux.','',admin)
   await click('Chercher une variante')
   await text('Variante calculée · arrêts conservés').waitFor()
   await wait(13000)
   await center('Variante calculée · arrêts conservés',255)
   await shot('0812-variante',8,'Comparer les deux rives du lac','Entre Doussard et Annecy, la variante contourne les travaux et conserve les étapes demandées.','alternate',admin,8)
  }
  if(scene==='tripedit'){
   await logged()
   const endpoint=root+'/api/events/'+slugs.trip+'/trip'
   const trip=await (await w.request.get(endpoint)).json()
   trip.days[0].steps.pop()
   trip.days[0].bookings[0].confirmed=false
   trip.days[0].rooms[0].guests.shift()
   await w.route(endpoint,async route=>{
    const req=route.request()
    if(req.method()!=='GET'){
     const body=req.postDataJSON()
     if(body.day)trip.days[0]=body.day
    }
    await route.fulfill({json:trip})
   })
   try{
    await event('trip')
    const voyage=text(/^Voyage · /)
    await center(voyage,24);await hover('Modifier')
    await shot('0901-sejour',9,'Trois vallées en itinérance','Le programme rassemble les étapes, les horaires et les budgets de chaque journée.','trip',org,8)
    await click('Modifier')
    await center('Étapes disponibles',190)
    await loc('input[name=step]').last().check()
    await loc('input[name=finish]').fill('2027-07-02T18:00')
    await shot('0902-journee',9,'Choisir les étapes du jour','Camille rattache la troisième étape au vendredi et ajuste l’heure de fin.','',org)
    await center('Réservations',40)
    await loc('label').filter({hasText:'Confirmé'}).locator('input').first().check()
    await shot('0903-reservations',9,'Confirmer le repas','Camille confirme le pique-nique au bord du lac.','',org)
    await center(text('Ajouter une chambre'),56)
    await loc('label').filter({hasText:'Camille Roche'}).locator('input').first().check()
    await shot('0904-chambres',9,'Répartir les chambres','Camille rejoint Lise dans la première chambre.','',org,7)
    await center(btn('Enregistrer la journée'),560)
    await btn('Enregistrer la journée').click()
    await text('Voyage mis à jour').waitFor()
    await center(voyage,24)
    await shot('0905-valide',9,'Le programme est complet','Chaque étape est affectée. Les réservations et les chambres figurent sous la journée.','day bookings rooms',org,7)
   }finally{await w.unroute(endpoint)}
  }
  if(scene==='proof'){
   await logged();await go('/garage');await click('Carnet de route')
   await loc('select').first().selectOption({index:2})
   await wait(510)
   await shot('2212b-filtre',22,'Les sorties sur la même moto','Le filtre permet de revoir les sorties enregistrées avec une seule monture.','log',member)
   await go('/journeys');await loc('input[placeholder="Rechercher…"]').fill('Galibier')
   await wait(530)
   await shot('0801b-recherche',8,'Trouver un col par son nom','Le filtre de recherche isole le parcours du Galibier.','library')
   await event('galibier');await wait(800)
   await center('Exporter CSV',28);await hover('Exporter CSV')
   await shot('2105-csv',21,'Un relevé par sortie','Les dépenses autorisées peuvent être téléchargées au format CSV.','csv',org,5)
   const download=w.waitForEvent('download');await click('Exporter CSV')
   const csv=await download
   if(!csv.suggestedFilename().endsWith('.csv'))throw Error('Fichier CSV manquant')
  }
  if(scene==='receipts'){
   await logged()
   const proof='http://127.0.0.1:18763/'
   const get=async (control,name)=>{
    const task=w.waitForEvent('download',{timeout:11000})
    await control.click()
    const download=await task
    const chunks=[]
    for await(const chunk of await download.createReadStream())chunks.push(chunk)
    const raw=Buffer.concat(chunks)
    if(name==='invoice')name+=raw[0]===255?'.jpg':'.pdf'
    const result=await w.request.post(proof+name,{data:raw,headers:{'x-film':'web'}})
    if(!result.ok())throw Error('Échec export '+name)
    return {raw,name}
   }
   await event('sommet');await get(btn('Ajouter au calendrier'),'sortie.ics')
   await event('galibier');await get(btn('Exporter CSV'),'galibier.csv')
   await go('/associations/1');await loc('#report-start').fill('2026-07-01');await loc('#report-end').fill('2026-07-31')
   await get(btn('Télécharger la période'),'juillet.csv')
   await go('/journeys');await get(btn('Télécharger le trajet'),'galibier.gpx')
   await event('trip');await get(btn(/Télécharger l’itinéraire GPX/),'troisvallees.gpx')
   await go('/invitations');await btn('Afficher le QR code').click();await get(btn('Télécharger le QR code'),'invitation.png')
   await go('/garage');await click('Entretien');const invoice=await get(btn('Télécharger la facture'),'invoice')
   return [invoice.name,invoice.raw.length]
  }
  if(scene==='openfiles'){
   await logged()
   for(const [name,title,slug,chapter,id] of [
    ['galibier','La route du Galibier','0805b-gpx',8,'gpx'],
    ['troisvallees','Les trois vallées en itinérance','1202-gpx',12,'stages']
   ]){
    const file=await w.request.get('http://127.0.0.1:18763/'+name+'.gpx')
    const raw=await file.body()
    if(!raw.toString().includes('<trkpt'))throw Error('GPX incomplet')
    await go('/journeys/new')
    await loc('input[placeholder=Nom]').fill(title)
    await loc('input[type=file]').first().setInputFiles({name:name+'.gpx',mimeType:'application/gpx+xml',buffer:raw})
    await hover('Créer')
    await shot(slug,chapter,'Réutiliser le GPX','Le fichier téléchargé peut ensuite être sélectionné dans la bibliothèque du club.',id,admin)
   }
  }
  if(scene==='pdf'){
   const base='http://127.0.0.1:18763/'
   const url=root+'/film/invoice.png'
   await w.route(url,async r=>r.fulfill({contentType:'image/png',body:await (await w.request.get(base+'invoice.png')).body()}))
   try{
    await go('/film/invoice.png');await home()
    await loc('img').waitFor()
    await shot('2211b-document',22,'La facture de la révision','Le document téléchargé précise l’intervention, le relevé du compteur et le montant.','invoice',member)
   }finally{await w.unroute(url)}
   for (const [file,result] of [['sortie.ics','agenda'],['galibier.csv','comptes'],['juillet.csv','rapport']]){
    const target=root+'/film/'+file
    await w.route(target,async r=>r.fulfill({contentType:'text/plain; charset=utf-8',body:await (await w.request.get(base+file)).body()}))
    try{
     await go('/film/'+file)
     await w.request.post(base+result+'.jpg',{data:await w.screenshot({type:'jpeg',quality:94}),headers:{'x-film':'web'}})
    }finally{await w.unroute(target)}
   }
   await go('/login')
  }
  if(scene==='sort'){
   await logged();await go('/events')
   const date=loc('th').filter({hasText:/Début/i}).first()
   await hover(date)
   await shot('0306b-debut',3,'Changer l’ordre des sorties','La colonne de départ permet de trier la saison par date.','',admin)
   await date.locator('button').click();await wait(670)
   await shot('0306c-ancien',3,'Du premier départ au dernier','Camille retrouve les premières balades du club en haut de la liste.','agenda',admin)
   await date.locator('button').click();await wait(650)
   await shot('0306d-avenir',3,'Les dates les plus lointaines','Un deuxième clic inverse l’ordre du calendrier.','agenda',admin)
  }
  if(scene==='budget'){
   await logged();await event('sommet')
   await center('Programme de la sortie',350)
   await loc('input[type=datetime-local]').nth(0).fill('2027-07-17T08:00')
   await loc('input[type=datetime-local]').nth(1).fill('2027-07-17T14:30')
   await loc('label').filter({hasText:'Budget (€)'}).first().locator('input').fill('246')
   await loc('textarea').first().fill('Départ à 8 h du Bourg-d’Oisans. Regroupement à La Grave et pause au col du Lautaret.')
   await center('Programme de la sortie',380)
   await shot('0608b-programme',6,'Décaler le départ','Le départ est repoussé de trente minutes. Camille ajuste le budget et les consignes.','',org)
   await btn('Enregistrer').first().click()
   await hover('Confirmer le programme')
   await shot('0608c-validation',6,'Relire les horaires','L’aperçu reprend la nouvelle heure de rendez-vous et les pauses prévues.','',org)
   await click('Confirmer le programme');await text('Modifications enregistrées').waitFor()
   await center('Programme de la sortie',400)
   await shot('0608d-enregistre',6,'Le programme est enregistré','Le nouveau départ et le budget de 246 € figurent dans la fiche.','info',org)
  }
  if(scene==='sharing'){
   await logged();await event('galibier');await wait(710)
   await center('Exporter CSV',28);await click('Café de La Grave')
   await hover(btn('Modifier la dépense'))
   await shot('2104b-cafe',21,'Qui a avancé le café ?','Le groupe peut modifier la répartition prévue pour une dépense existante.','',org)
   await btn('Modifier la dépense').click()
   const modal=loc('dialog[open]')
   await modal.locator('input[placeholder=Somme]').fill('36,00')
   await modal.locator('select').first().selectOption({label:'Camille Roche (moi)'})
   await modal.locator('label').filter({hasText:'Nora Garnier'}).locator('input').uncheck()
   await hover(modal.getByRole('button',{name:'Enregistrer',exact:true}))
   await shot('2104c-beneficiaires',21,'Cinq personnes au café','Camille a avancé 36 €. Les cinq bénéficiaires sont à parts égales.','',org,7)
   await modal.getByRole('button',{name:'Enregistrer',exact:true}).click()
   await wait(570);await center('Exporter CSV',25)
   await shot('2104d-nouveausolde',21,'Un solde recalculé','La part de chacun passe à 7,20 €. Les virements proposés tiennent compte de la correction.','split editexpense',org,7)
  }
  if(scene==='places'){
   await logged();await go('/places')
   const frame=w.frameLocator('iframe')
   const home=frame.locator('.site-home .site-tile')
   await home.waitFor({timeout:18000})
   await wait(13300)
   target=home
   await shot('0406-lieux',4,'Les repères du club','Le siège de Chambéry et les bonnes adresses des membres se retrouvent sur une même carte.','places',member,7)
   await home.click({force:true})
   await frame.locator('.site-title').waitFor()
   await wait(1100)
   await shot('0407-local',4,'Le rendez-vous à Chambéry','La fiche du lieu principal rassemble les photos, l’adresse et les horaires du club.','clubhome',member,7)
   await frame.locator('dialog[open]').press('Escape')
   await wait(370)
   await frame.locator('#search').click({force:true})
   const input=frame.locator('input[placeholder="Nom ou adresse"]')
   await input.fill('Galibier')
   await wait(440)
   const spot=frame.locator('.place-results').getByText('Belvédère du Galibier',{exact:true})
   target=spot
   await shot('0408-adresses',4,'Un belvédère au Galibier','Le moteur de recherche retrouve les repères par nom ou par adresse.','',member)
   await spot.click();await wait(1260)
   await shot('0409-belvedere',4,'Les conseils des membres','La fiche du belvédère réunit les indications et les photos du club.','placedetail',member,7)
   return [list,(await frame.locator('body').innerText()).slice(-720)]
  }
  if(scene==='customize'){
   await logged();await go('/associations/1');await click('Personnaliser')
   const frame=w.frameLocator('iframe[title="Identité du club"]')
   const label=n=>frame.getByText(n,{exact:true}).first()
   await label('Couleurs').click();await label('Glacier').click()
   await label('Présentation').click();await wait(320)
   await label('Images').click()
   const reference=(await (await w.request.get(root+'/api/events/'+slugs.galibier)).json()).image
   const image=await (await w.request.get(root+reference)).body()
   const picker=w.waitForEvent('filechooser')
   await frame.locator('[aria-label="Modifier Bannière du club"]').click()
   await (await picker).setFiles({name:'Galibier.jpg',mimeType:'image/jpeg',buffer:image})
   await label('Appliquer').waitFor()
   target=label('Appliquer')
   await shot('0404b-recadrage',4,'Un paysage pour le club','L’outil de recadrage permet d’ajuster une photographie avant son utilisation.','',admin)
   await label('Appliquer').click()
   await wait(1000)
   target=label('Enregistrer')
   await shot('0404c-preview',4,'Une bannière à son image','Camille vérifie la photographie du Galibier avec les couleurs du club.','',admin)
   await label('Enregistrer').click()
   await label('Identité du club enregistrée.').waitFor()
   await shot('0405-marque',4,'La nouvelle identité est enregistrée','La bannière et la palette choisies apparaissent ensemble sur la fiche du club.','colors',admin)
  }
  if(scene==='changebike'){
   await logged();await go('/garage');await click('Modifier')
   const bike=(await (await w.request.get(root+'/api/rider?garage=2')).json()).bikes[0]
   await loc('input[name=consumption]').fill('4.8')
   await loc('input[type=file]').first().setInputFiles({name:'Yamaha-Tracer.jpg',mimeType:'image/jpeg',buffer:Buffer.from(bike.photo,'base64')})
   await wait(580)
   await hover('Enregistrer')
   await shot('2202b-photo',22,'La photo de la Tracer','La photo choisie apparaît en aperçu avec les nouvelles valeurs de consommation.','',member)
   await click('Enregistrer')
   await text('Moto active').waitFor()
   await shot('2203-fiche',22,'Des réglages personnalisés','La photo et les caractéristiques sont enregistrées dans la fiche de la moto.','bike',member,5)
  }
  if(scene==='addimage'){
   await logged();await event('galibier')
   await center('Galerie',35)
   const photo='/api/places/3/photos/5'
   const response=await w.request.get(root+photo)
   const gallery=loc('input[aria-label="Ajouter une image"]')
   const upload=gallery.locator('xpath=../../button').first()
   await hover(text('Ajouter une image'))
   await shot('2310-album',23,'Compléter les souvenirs','Chaque participant peut ajouter une photo à la galerie de la sortie.','',org,5)
   await gallery.setInputFiles({name:'Galibier.jpg',mimeType:'image/jpeg',buffer:await response.body()})
   await hover(upload)
   await shot('2311-ajout',23,'Les Écrins depuis le col','Camille sélectionne une image puis valide son ajout.','',org,5)
   await upload.click()
   await text('Image ajoutée').waitFor()
   await loc('img[src*="/film/gallery/"]').waitFor()
   await shot('2312-galerie',23,'La nouvelle photo est en ligne','Le cliché de Camille apparaît en tête de la galerie.','upload',org,6)
  }
  if(scene==='memberaccess'){
   await logged();await go('/users')
   await loc('input[placeholder="Rechercher…"]').fill('Lise Marchal')
   await click('Lise Marchal')
   await text('Parcours enregistrés').waitFor()
   await loc('input[placeholder="Nouveau mot de passe"]').fill('✱'.repeat(16))
   await hover('Sauvegarder')
   await shot('2313-access',23,'Rétablir l’accès d’un membre','Sur le compte de démonstration, Camille renseigne un nouveau mot de passe.','',admin,5)
   await click('Sauvegarder')
   await text('Utilisateur mis à jour').waitFor()
   await shot('2314-modifie',23,'Les accès sont mis à jour','La confirmation apparaît et la saisie masquée est effacée.','memberpwd',admin,5)
   await wait(1800)
   await click("Supprimer l'utilisateur")
   await hover('Confirmer')
   await shot('2315-retrait',23,'Supprimer le compte de test','La suppression du profil de démonstration nécessite une confirmation.','',admin,5)
   await click('Confirmer')
   await text('Utilisateur supprimé').waitFor()
   await shot('2316-membres',23,'La liste est à jour','Après confirmation, HollyBike revient à la liste des trente-six membres restants.','memberdelete',admin,6)
  }
  if(scene==='invitemail'){
   await logged();await go('/invitations')
   await hover(btn('Envoyer par e-mail'))
   await shot('2317-inviter',23,'Inviter par courriel','Camille sélectionne l’invitation du printemps.','',admin,5)
   await btn('Envoyer par e-mail').click()
   await loc('input[placeholder="Email"]').fill('nina@club.example')
   await hover(btn('Envoyer le mail'))
   await shot('2318-message',23,'Une invitation personnelle','Une adresse suffit pour transmettre le lien à une future adhérente.','',admin,5)
   await btn('Envoyer le mail').click()
   await text('Mail envoye avec succes').waitFor()
   await shot('2319-confirme',23,'Confirmation de la demande','Le service de démonstration simule l’envoi à la destinataire.','invitemail',admin,5)
  }
  if(scene==='addspot'||scene==='addsite'){
   const site=scene==='addsite'
   await logged();await go('/places')
   const frame=w.frameLocator('iframe')
   const at=s=>frame.locator('dialog[open]').getByText(s,{exact:true}).first()
   const choose=async s=>{const el=at(s);await el.scrollIntoViewIfNeeded();target=el}
   const map=frame.locator('#map canvas').first()
   await frame.locator('.site-home .site-tile').waitFor({timeout:18000})
   await wait(9200)
   const position=await map.evaluate((e,c)=>{const view=e.ownerDocument.defaultView.eval('map');const {x,y}=view.project(c);return {x,y}},site?[6.030,45.055]:[6.175,45.238])
   const box=await map.boundingBox()
   target={isVisible:async()=>true,boundingBox:async()=>({x:position.x+box.x,y:position.y+box.y,width:0,height:0})}
   await shot(site?'2330-relais':'2320-repere',23,site?'Un départ au Bourg-d’Oisans':'Partager une adresse',site?'Camille place un nouveau rendez-vous officiel sur la carte de l’Oisans.':'Camille indique sur la carte le point de vue du col du Glandon.','',site?admin:member,5)
   await w.mouse.click(box.x+position.x,box.y+position.y)
   const choice=site?'Lieu du club':'Bonne adresse'
   await choose(choice)
   await shot(site?'2331-officiel':'2321-type',23,site?'Un lieu officiel':'Un conseil pour les autres',site?'L’administratrice distingue un départ officiel d’une simple recommandation.':'Une bonne adresse est partagée avec les membres du club.','',site?admin:member,5)
   await at(choice).click()
   const name=site?'Départ de l’Oisans':'Col du Glandon'
   await frame.locator('#form input').first().fill(name)
   if(site){
    await frame.locator('input[placeholder="Facultatif si le repère suffit"]').fill('Le Bourg-d’Oisans')
    await frame.locator('input[placeholder="Ex. Chaque samedi à 9 h"]').fill('Dimanche à 8 h')
   }
   await frame.locator('#form textarea').first().fill(site?'Rendez-vous avant la montée au Lautaret.':'Panorama sur les sommets de Belledonne.')
   const submit=site?'Ajouter au club':'Partager au club'
   await choose(submit)
   await shot(site?'2332-lieu':'2322-glandon',23,site?'L’heure du rendez-vous':'La vue sur Belledonne',site?'Le nouveau lieu précise la commune, l’horaire et le point de rendez-vous.':'Camille donne un nom au point de vue et précise ce qu’on y découvre.','',site?admin:member,6)
   await at(submit).click()
   await at(name).waitFor()
   await wait(3900)
   if(site){
    const confirm='Définir comme lieu principal'
    await choose(confirm)
    await shot('2333-fiche',23,'Un nouveau point de départ','La nouvelle fiche indique où et quand retrouver le groupe.','sitecreate',admin,5)
    await at(confirm).click()
    await choose(confirm)
    await shot('2334-principal',23,'Changer le départ habituel','Le point de rendez-vous précédent reste accessible au club.','',admin,6)
    await at(confirm).click();await at('Lieu principal').waitFor()
    await choose('Ajouter une photo')
    await shot('2335-reference',23,'Le nouveau lieu principal','Le rendez-vous de l’Oisans devient le départ proposé pour les prochaines balades.','siteprimary',admin,6)
   }else{
    await choose('Confirmer mon passage')
    await shot('2323-fiche',23,'Une nouvelle adresse du club','La fiche reprend le nom du col, le conseil et le nom de la personne qui l’a ajouté.','spotcreate',member,6)
    await at('Confirmer mon passage').click()
    await choose('Je confirme mon passage')
    await shot('2324-passage',23,'Confirmer son passage','Camille peut attester de son passage au col. Son nom et la date seront visibles.','',member,5)
    await at('Je confirme mon passage').click()
    await frame.locator('.place-check .confirmed').waitFor()
    await choose('Contribuer')
    await shot('2325-verifie',23,'Un repère vérifié','La date du passage accompagne maintenant le conseil de Camille.','spotpass',member,5)
    await at('Contribuer').click()
    const comment='Nous nous sommes arrêtés ici en fin de matinée. Très belle vue sur la vallée.'
    await frame.locator('#form textarea').fill(comment)
    await choose('Publier')
    await shot('2326-avis',23,'Partager son expérience','Camille raconte la pause du groupe au sommet.','',member,5)
    await at('Publier').click();await at(comment).waitFor()
    await shot('2327-conseil',23,'Un avis pour les prochains passages','Le commentaire est associé au lieu et daté.','spotcomment',member,6)
   }
  }
  if(scene==='sitephoto'){
   const frame=w.frameLocator('iframe')
   const at=s=>frame.locator('dialog[open]').getByText(s,{exact:true}).first()
   await at('Ajouter une photo').click()
   const data=await (await w.request.get(root+'/api/places/3/photos/5')).body()
   const picker=w.waitForEvent('filechooser')
   await frame.locator('.site-pick button').first().click()
   await (await picker).setFiles({name:'Les-Ecrins.jpg',mimeType:'image/jpeg',buffer:data})
   await frame.locator('.site-preview').waitFor()
   await frame.locator('textarea').fill('Vue depuis le col du Galibier.')
   target=at('Ajouter à la galerie')
   await shot('2336-paysage',23,'Le paysage du Galibier','Camille illustre la fiche du départ avec une vue prise au col du Galibier.','',admin,5)
   await at('Ajouter à la galerie').click()
   await frame.locator('.site-cover').waitFor()
   await wait(1200)
   await shot('2337-photo',23,'La galerie du lieu','La fiche réunit les informations pratiques et les images proposées par le groupe.','sitephoto',admin,6)
  }
  if(scene==='checkpassword'){
   await logged();await go('/account')
   await click('Modifier mon mot de passe')
   for(const box of await loc('input[type=password]').all())
    await box.fill('✱'.repeat((await box.getAttribute('name'))==='old_password'?12:16))
   await center('Mot de passe actuel',215)
   await hover(btn('Modifier mon mot de passe'))
   await shot('2340-protection',23,'Renouveler son mot de passe','Camille indique la valeur actuelle et saisit deux fois son nouveau mot de passe.','',member,5)
   await btn('Modifier mon mot de passe').click()
   await text('Mot de passe mis à jour').waitFor()
   await shot('2341-valide',23,'Le changement est confirmé','Les trois champs sont vidés une fois la demande acceptée.','password',member,5)
  }
  if(scene==='checkcapacity'){
   await logged();await event('queue');await click(/^Capacité et liste/)
   await center(text(/^Capacité et liste/),20)
   await loc('[name=people]').fill('12')
   await loc('[name=bikes]').fill('10')
   await loc('[name=minutes]').fill('90')
   await hover('Enregistrer les limites')
   await shot('2342-plafonds',23,'Ouvrir de nouvelles places','Le groupe passe de huit à douze personnes et de sept à dix motos.','',org,6)
   await click('Enregistrer les limites')
   await text('Inscriptions mises à jour').waitFor()
   await text(/8 inscrits sur 12/).waitFor()
   await shot('2343-capacite',23,'Les limites sont enregistrées','Le résumé reprend les nouveaux plafonds et le délai est fixé à quatre-vingt-dix minutes.','capacity',org,6)
  }
  if(scene==='checkmembers'){
   await logged();await event('galibier')
   await center('Participants',38)
   await text('Étape terminée').waitFor()
   await hover(text('Étape terminée'))
   await shot('2344-etapes',23,'Les étapes de chacun','Le suivi indique les étapes terminées par chaque membre du groupe.','participants',org,6)
   await text('Étape terminée').click();await wait(660)
   await wait(12750)
   await loc('.maplibregl-canvas').first().waitFor()
   await shot('2345-parcours',23,'Suivre le détail d’une étape','Une étape terminée donne accès au bilan de ce parcours.','participants',org,5)
   return [list,w.url(),(await read()).slice(-430)]
  }
  if(scene==='checkreport'){
   await logged();await go('/reports')
   const source=text('Voir la photo signalée')
   await hover(source)
   await shot('2346-signalement',23,'Vérifier une photo signalée','Avant de prendre une décision, Camille ouvre le cliché concerné.','',admin,5)
   const clicked=w.context().waitForEvent('page',p=>p.url().startsWith(root+'/media/'))
   await source.click()
   const pic=await clicked
   const old=w
   try{
    w=pic;await w.setViewportSize({width:1600,height:900});await w.bringToFront()
    await w.locator('img').waitFor()
    await shot('2347-cliche',23,'Examiner le cliché','L’image s’ouvre seule, dans un onglet de consultation.','reports',admin,5)
   }finally{w=old;await pic.close();await w.bringToFront()}
  }
  if(scene==='checkgarage'){
   await logged();await go('/garage')
   await click('Carnet de route')
   await wait(430)
   await loc('select').nth(1).selectOption({index:2})
   await wait(600);await click('Garage');await wait(550)
   await shot('2348-km',23,'Les kilomètres de la Royal Enfield','Après la correction dans le carnet, le compteur de trajets de chaque moto est recalculé.','assign',member,6)
   return (await read()).slice(0,700)
  }
  if(scene==='checkqr'){
   await logged();await go('/invitations')
   await btn('Afficher le QR code').click()
   const download=w.waitForEvent('download')
   await btn('Télécharger le QR code').click()
   const chunks=[]
   for await (const chunk of await (await download).createReadStream())chunks.push(chunk)
   const url=root+'/film/invitation.png'
   await w.route(url,r=>r.fulfill({body:Buffer.concat(chunks),contentType:'image/png'}))
   try{
    await go('/film/invitation.png')
    await loc('img').waitFor()
    await shot('2349-invitation',23,'Le QR code téléchargé','Le club peut conserver cette image pour présenter son invitation.','qr',admin,5)
   }finally{await w.unroute(url)}
  }
  if(scene==='checkmovie'){
   await go('/film/studio.webm')
   await loc('video').waitFor()
   await loc('video').evaluate(async v=>{v.muted=true;await v.play()})
   await w.waitForFunction(()=>document.querySelector('video').currentTime>2)
   await wait(1300)
   await shot('2351-lecture',23,'Le souvenir exporté','Le fichier WebM enregistré dans le studio est relu dans le navigateur.','webm',org,6)
  }
  if(scene==='checkcopy'){
   await logged()
   const path='/roadbook?journey='+slugs['route-galibier']
   if(!w.url().includes('copy=')){
    await go(path)
    await text('Modifier une copie').click({force:true,timeout:14000})
    await wait(15000)
   }
   const frame=w.frameLocator('iframe')
   const rows=frame.locator('#steps .step')
   const row=rows.filter({hasText:'La Grave'}).first()
   await row.waitFor()
   await row.scrollIntoViewIfNeeded()
   const initial=(await row.innerText()).replaceAll(' ',' ')
   if(!initial.includes('15 min'))throw Error('Pause initiale non disponible')
   target=row
   await shot('2362-arret',23,'La pause de La Grave','La copie reprend les quinze minutes de pause prévues dans l’original.','',org,4)
   await row.click()
   await frame.locator('.location-row input').first().fill('La Grave · déjeuner')
   await frame.locator('.pause-row input').fill('45')
   const confirm=frame.getByText('Enregistrer',{exact:true}).filter({visible:true}).last()
   await confirm.scrollIntoViewIfNeeded()
   target=confirm
   await shot('2363-dejeuner',23,'Transformer la pause en déjeuner','Camille renomme l’arrêt et réserve quarante-cinq minutes pour le repas.','',org,4)
   await confirm.click()
   await frame.locator('#steps').getByText('La Grave · déjeuner',{exact:true}).waitFor()
   await wait(3300)
   if(!(await row.innerText()).replaceAll(' ',' ').includes('45 min'))throw Error('Durée non actualisée')
   await row.scrollIntoViewIfNeeded()
   await shot('2364-variante',23,'Un déjeuner de quarante-cinq minutes','La copie conserve le nouveau nom et recalcule les heures de passage.','',org,4)
   await w.goBack({waitUntil:'domcontentloaded',timeout:14500})
   if(!w.url().includes('/roadbook?')||w.url().includes('copy='))await go(path)
   await wait(13700)
   await text('Modifier une copie').waitFor()
   await row.scrollIntoViewIfNeeded()
   const final=(await row.innerText()).replaceAll(' ',' ')
   if(!final.includes('15 min')||final.includes('déjeuner'))throw Error('Vérifier la source')
   await shot('2365-original',23,'L’original est intact','De retour dans la bibliothèque, La Grave figure toujours avec sa pause de quinze minutes.','clone',org,4)
   return {list,initial,final}
  }
  if(scene==='checkkick'){
   await logged();await event('sommet')
   await center('Participants',30)
   await click('Ajouter des participants')
   await loc('dialog[open] input[placeholder="Rechercher…"]').fill('Lou Besson')
   await wait(640)
   await loc('dialog[open] input[type=checkbox]').first().check()
   await loc('dialog[open]').getByRole('button',{name:/^Ajouter \(/}).click()
   await text('Participants ajoutés').waitFor()
   await wait(500)
   await btn('Nommer organisateur').click()
   await text('Participation mise à jour').waitFor()
   const summary=text(/^Capacité et liste/)
   await summary.click()
   await center(summary,26)
   const search=loc('input[placeholder="Rechercher…"]').first()
   await search.fill('Lou Besson')
   await wait(1050)
   await text(/7 inscrits sur 8/).waitFor()
   const remove=btn('Retirer Lou Besson')
   await hover(remove)
   await wait(3400)
   await center(text(/7 inscrits sur 8/),22)
   const hit=await remove.boundingBox()
   if(!hit||hit.y>870||hit.y<100)target=undefined
   await shot('2360-inscrits',23,'Sept inscrits avant le retrait','Lou figure encore dans le groupe. Sept des huit places sont occupées.','',org,4)
   let checked=false
   w.once('dialog',async d=>{checked=d.message().includes('Lou Besson');await d.accept()})
   await remove.click()
   await remove.waitFor({state:'detached'})
   if(!checked)throw Error('Confirmation manquante')
   await search.fill('')
   await wait(490)
   if(!await text(/6 inscrits sur 8/).isVisible())await summary.click()
   await text(/6 inscrits sur 8/).waitFor()
   await center(text(/6 inscrits sur 8/),22)
   await shot('2361-disponible',23,'Deux places disponibles','Après confirmation du retrait, six personnes restent inscrites sur les huit places prévues.','kick',org,5)
   return {list,checked}
  }
  // SCENES
  return {list,path:w.url(),text:(await read()).slice(-800)}
 }catch(e){return {list,error:e.message.slice(0,350),path:w.url(),text:(await read()).slice(-1300)}}
}
