# HollyBike · MDR · Idées 10 à 27

Propositions du 19 décembre 2026, dans la continuité des [idées 1 à 9](idees-produit.md). Conserver les numéros pour les demandes futures. « Implémente 24 » désigne toujours le mode balade personnelle. La suite figure dans l’[audit fonctionnel et les idées 28 à 43](audit-fonctionnel.md) puis dans les [sept grandes mises à jour moto et vélo 44 à 50](feuille-de-route.md). Le prochain numéro disponible est le 51.

L’objectif est de relier les sorties personnelles du motard à la vie de son club. Le classement, l’impact et la complexité sont des estimations initiales. Aucun calendrier de livraison n’est engagé. [L’unification des parcours](unification.md) est un chantier distinct de ces idées.

## Classement proposé

| Rang | Idée | Intérêt principal |
| ---: | --- | --- |
| 1 | 24 · Mode balade personnelle | Utiliser HollyBike entre deux sorties du club |
| 2 | 10 · Navigation GPS intégrée | Suivre tout le parcours dans l’application |
| 3 | 11 · Ne plus perdre un membre du groupe | Garder le groupe ensemble |
| 4 | 14 · Générateur de balades | Découvrir de nouvelles routes |
| 5 | 20 · Dépenses partagées | Simplifier les comptes du groupe |
| 6 | 15 · Carte collaborative | Conserver les bonnes adresses du club |
| 7 | 16 · Voyages sur plusieurs jours | Organiser des séjours complets |
| 8 | 22 · Carnet d’entretien | Suivre sa moto toute l’année |
| 9 | 18 · Liste d’attente | Gérer les places disponibles |
| 10 | 12 · Conditions routières | Anticiper les difficultés du parcours |

## Pendant la balade

### 10. Navigation GPS intégrée

**Impact 5/5 · Complexité très élevée**

Guider le pilote virage par virage, avec la distance avant la prochaine intersection et des instructions vocales compatibles avec les intercoms Bluetooth. Détecter un écart et recalculer une liaison vers le tracé initial. Prévoir le guidage hors connexion et un affichage minimaliste lisible en plein soleil sur le guidon.

**Implémenté dans l’application Flutter, à valider sur téléphone et intercom.** Le guidage s’ouvre depuis Ride, une balade personnelle planifiée ou une étape téléchargée. Il utilise les indications routières disponibles et estime les virages sur les simples tracés GPS. La voix française nécessite une voix locale Android. La liaison de retour utilise le réseau après activation explicite.

Dans « Mode Ride », toucher « Guider » pour ouvrir la carte plein écran. Le fond de carte en relief est activé par défaut pour les guidages en ligne, y compris les balades personnelles et les variantes. Pour le désactiver à l’arrêt, ouvrir « Trajet ». Si le fond devient indisponible, « Tracé local » apparaît et les consignes restent visibles. Trois tentatives de reprise se succèdent après des délais de 10, 30 et 120 secondes. À l’arrêt, désactiver puis réactiver « Carte en relief » permet de relancer le chargement.

Une flèche indique la manœuvre à l’intersection. Les consignes se placent en haut en portrait et à gauche en paysage. La carte se recentre sur la zone dégagée entre les commandes. Le danger le plus proche visible sur la carte porte un libellé si la place le permet. Pendant le déplacement, les commandes de réglage disparaissent et la voix reste accessible.

Le guidage affiche aussi une seconde flèche si les virages se suivent, la vitesse, la distance restante et l’heure d’arrivée estimée. Le calcul inclut les pauses du roadbook et compte 50 km/h sur les sections sans horaire. Il ne tient pas compte des bouchons.

Sur Android, autoriser les notifications et la localisation pour garder les indications écran verrouillé. La notification affiche la prochaine manœuvre et l’alerte prioritaire. Toucher la notification ramène à la carte. « Fin du guidage » laisse l’enregistrement de la balade actif. La notification de guidage disparaît douze secondes après l’arrivée. En cas de refus des notifications, le guidage reste disponible à l’écran. Un arrêt forcé de l’application interrompt le guidage.

Quand un enregistrement est en cours, la même notification affiche le temps écoulé, la distance enregistrée et l’état du GPS dès que le guidage lui laisse la place. Toucher la notification rouvre le trajet. Pour une balade personnelle ou hors connexion, la commande de pause ou de fin demande confirmation à l’arrêt. Une position trop ancienne ou imprécise masque la vitesse et la commande.

La voix se commande depuis la carte ou la notification à chaque départ. Elle utilise la sortie audio multimédia sélectionnée sur Android, y compris un intercom déjà connecté. « Répéter » relit la consigne actuelle si la position est fiable, même en mode silencieux. À l’arrêt, « Trajet » → « Voix et intercom » permet de choisir les annonces à entendre. Activer une catégorie vocale ne modifie ni le partage de position ni le consentement à la météo.

Dans « Trajet » → « Écran et notification », le guidage écran éteint et la notification discrète sont activés par défaut. Cette dernière masque les noms de voie et le nombre de pilotes. Pour laisser le téléphone se verrouiller automatiquement, désactiver « Garder l’écran allumé ». En veille, la carte se met en pause et la notification espace ses mises à jour loin des virages. Le suivi de groupe et le guidage utilisent le même flux GPS. Le guidage peut lire une position par seconde, les envois au groupe restent espacés d’au moins cinq secondes.

Le guidage attend une nouvelle position après une interruption. Une sortie du tracé demande au moins trois positions sur quatre secondes ou plus. Si une liaison est autorisée, sa cible tient compte de la prochaine pause ou station prévue. Au retour, une consigne de virage imminente a priorité sur le message de reprise. Après l’arrivée, le guidage ne recalcule plus de liaison. Voir les [scénarios de validation du guidage](navigation-tests.md).

À l’arrêt, « Trajet » donne accès aux étapes, au groupe de la sortie et aux stations. Si une autonomie a été saisie dans l’assistant carburant pour le même parcours depuis moins de 24 h, le guidage signale l’approche de la réserve dans les 10 derniers kilomètres avant celle-ci. Cette estimation personnelle dépend de la saisie et de la progression sur le tracé. Elle est suspendue pendant une liaison. Le panneau se referme dès que le déplacement reprend.

### 11. Ne plus perdre un membre du groupe

**Impact 5/5 · Complexité élevée**

À partir des positions partagées volontairement, repérer un éloignement, une immobilisation prolongée ou une sortie du parcours. Distinguer une perte de signal GPS d’un arrêt confirmé. Prévenir l’ouvreur et le serre-file, suggérer un point de regroupement et permettre au participant de demander un itinéraire pour rejoindre les autres.

**Implémenté dans l’application Flutter, à valider en sortie.** Durant la balade, l’ouvreur et le serre-file voient les alertes de leur groupe de rythme dans Ride, le guidage et la fiche du groupe. Seules les positions partagées sont analysées, sur le téléphone. La coupure du suivi suspend ces alertes. Pendant un guidage écran éteint, la notification peut afficher une alerte de groupe anonymisée.

Avant le départ, l’onglet « Groupe » permet de consulter les inscrits, de gérer les places et de confirmer sa présence. Pendant la sortie, le filtre « Mon rythme » se combine avec les filtres de présence et d’aide. La carte et le mode Ride restent accessibles quand une étape est disponible. Les actualisations automatiques de cet onglet s’arrêtent dès qu’il est masqué.

Après la sortie, le groupe retrouve les participants, les profils et les trajets disponibles. « Afficher la suite » charge les pages à la demande. La recherche apparaît dès que la liste complète compte au moins dix personnes. Le bilan collectif, les photos, le film souvenir, le bilan moto et les frais sont accessibles selon les données et les droits de chacun. Les visiteurs peuvent consulter la liste et accéder aux inscriptions ouvertes sans activer le suivi.

La carte de guidage identifie par leurs initiales les pilotes du même groupe de rythme dont la position partagée date de 20 secondes au plus. Les demandes d’essence et les pannes déclarées dans la fiche du groupe restent visibles pendant 15 minutes au maximum, même sans position associée. Ouvrir le guidage n’active aucun partage.

La détection attend 15 secondes à plus de 120 m du tracé, 20 secondes à plus de 1,5 km du pilote le plus proche ou deux minutes de positions stationnaires. Après plus d’une minute sans relevé, la position est ancienne et l’arrêt reste inconnu. Une pause confirmée nécessite une déclaration du pilote. Le point proposé est la prochaine pause du roadbook ou l’arrivée de l’étape. Chaque participant peut demander un guidage vers ce point à l’arrêt, avec une connexion.

### 12. Navigation adaptée aux conditions routières

**Impact 5/5 · Complexité élevée**

Analyser le parcours avant le départ pour identifier les cols fermés, travaux, routes barrées, risques de gel, fortes rafales, intempéries et portions temporairement impraticables. Proposer des variantes lorsque les données le permettent. Afficher la source et la date de chaque information.

**Implémenté dans l’API et l’application Flutter, à valider sur téléphone et en sortie.** Avant le départ, « Vérifier le parcours » est accessible depuis les conditions de route de la sortie, le détail de chaque journée d’un voyage ou une balade personnelle planifiée. Les alertes affichent l’étape, la distance depuis le départ, l’heure de passage estimée, la source et sa date. Le calcul tient compte des pauses et sépare les tracés de chaque étape.

L’API mutualise le [bulletin routier de Bison Futé](https://transport.data.gouv.fr/datasets/evenements-routiers-sur-le-reseau-routier-national-non-concede) pendant trois minutes et écarte les bulletins de plus d’une heure. Le téléphone compare les points publiés au tracé dans un rayon de 150 m. La couverture est partielle, principalement sur le réseau national non concédé. Une route parallèle ou le sens opposé peuvent être concernés. Les restrictions horaires particulières sont indiquées quand elles sont fournies. Toujours vérifier la signalisation locale.

[Open-Meteo](https://open-meteo.com/en/docs) reçoit des points du parcours arrondis au millième de degré. HollyBike signale notamment un risque de gel dès 2 °C ou moins, des rafales à partir de 60 km/h, une pluie forte dès 5 mm en une heure, ainsi que les phénomènes indiqués par les codes météo. Ces seuils sont des repères choisis pour l’application. Une source indisponible est signalée séparément.

Pendant le guidage en ligne, le téléphone vérifie les événements des 30 prochains kilomètres à partir du bulletin commun. Les signalements distinguent notamment les gravillons, les hydrocarbures, les animaux, les ralentissements et les bouchons. Le compteur « Trafic » indique le nombre d’avis détectés sur le trajet. Un compteur à zéro ne garantit pas une circulation fluide.

L’option « Trajet » → « Météo sur le trajet » vaut pour le guidage en cours. Elle transmet à Open-Meteo jusqu’à sept points du tracé arrondis au centième de degré. Les conditions sont actualisées après 5 km ou 5 minutes. Si une source échoue, ses données précédentes restent utilisables sur le tronçon couvert jusqu’à leur expiration initiale, au plus dix minutes après leur chargement. Les consignes vocales de direction ont priorité sur les alertes. Le guidage d’une étape téléchargée reste entièrement hors connexion.

Avant le départ, « Chercher une variante » compare les routes IGN autour d’une fermeture, de travaux, d’un obstacle, d’un accident, d’un ralentissement ou d’un danger signalé comme les gravillons et les hydrocarbures. Un itinéraire est proposé uniquement s’il passe à plus de 200 m des points concernés, respecte les arrêts du roadbook et les exclusions et ne rencontre aucune autre coupure détectée après recalcul. Le pilote peut comparer les tracés et lancer un guidage temporaire sur l’étape. La sortie commune reste inchangée. Une connexion est nécessaire pour l’analyse et le calcul des variantes.

### 13. Incidents et assistance

**Impact 5/5 · Complexité moyenne**

À l’arrêt, signaler une panne mécanique, une crevaison, un accident, une immobilisation ou un besoin d’assistance. Transmettre aux membres concernés l’heure, la dernière position partagée et les informations utiles. Permettre à un membre de se déclarer en route et de confirmer la résolution. Ce dispositif complète les services de secours.

**Implémenté sur Android, sur le web et dans l’API, à valider en sortie.** Dans « Groupe », une demande est visible par les membres du même rythme, les organisateurs et la personne qui intervient. Le signalement peut inclure un point choisi explicitement. Il disparaît à la clôture, à la fin de la sortie ou après deux heures au plus tard. La personne qui intervient peut passer le relais ou signaler la résolution. Le déclarant ou un organisateur confirme la clôture. HollyBike ne contacte pas les secours.

## Préparation des sorties

### 14. Générateur automatique de balades

**Impact 5/5 · Complexité très élevée**

Saisir le départ, la durée, la distance maximale, les envies de route, les pauses et les axes à éviter. Calculer trois propositions distinctes, par exemple une panoramique, une sinueuse et une découverte tranquille. Afficher météo, dénivelé, consommation estimée, horaires et points d’intérêt. Ouvrir la proposition retenue dans l’éditeur de roadbooks.

Exemple à tester depuis Chambéry avec quatre heures disponibles, 180 km maximum, une pause déjeuner, des routes de montagne et aucune autoroute.

**Implémenté dans l’application Flutter, à valider sur téléphone.** Dans l’ajout d’itinéraire ou l’éditeur de roadbooks, « Générer une balade » propose jusqu’à trois boucles en France. La recherche nécessite une connexion. Elle tient compte des pauses dans la durée et écarte les trajets hors limites ou trop similaires. Les pauses se situent dans des communes, à préciser dans l’éditeur. Les horaires hors trafic, le dénivelé et le carburant sont estimés. Les prévisions dépendent de la date et des données disponibles.

Le brouillon reste intact jusqu’au choix d’une boucle. Le tracé retenu s’ouvre sans nouveau calcul et le bouton Annuler restaure le brouillon précédent.

### 15. Carte collaborative des bonnes adresses

**Impact 5/5 · Complexité moyenne**

Permettre au club de recommander restaurants pour groupes, parkings moto, points de vue, aires de pique-nique, hébergements avec garage, ateliers, stations et belles routes. Associer photos, commentaires et date de dernière vérification. Afficher ces recommandations sur la carte pendant la préparation d’une balade.

**Implémenté dans l’application Flutter et l’API, à valider sur téléphone.** Dans Recherche, ouvrir « Bonnes adresses du club ». Rechercher un lieu ou toucher la carte pour le partager dans l’une des huit catégories. Chaque membre du club peut ajouter des avis et des photos, puis confirmer son passage. Modifier la fiche efface la vérification précédente. Chaque membre peut retirer ses propres fiches et contributions. Les administrateurs peuvent aussi modérer celles des autres membres du club.

Dans l’éditeur de roadbook, « Club » affiche les adresses à moins de 5 km à vol d’oiseau du tracé, par ordre de passage. « Tout le club » élargit la recherche. Choisir « Ajouter au roadbook », ajuster la position et la pause, puis confirmer pour recalculer la route. Une belle route est représentée par un point de passage. Les avis et photos restent dans la fiche. Une connexion est nécessaire.

### 16. Voyages sur plusieurs jours

**Impact 5/5 · Complexité élevée**

Organiser plusieurs journées dans une même sortie. Chaque journée a son itinéraire, ses horaires, ses restaurants, ses réservations, son hébergement, sa répartition des chambres, son budget et son téléchargement hors connexion. Réunir les journées dans un bilan global.

Exemple sur trois jours avec Chambéry–Briançon le vendredi, la route des Grandes Alpes le samedi et le retour par le Vercors le dimanche.

**Implémenté dans l’application Flutter et l’API, à valider sur téléphone.** Pour une sortie dont les dates couvrent plusieurs jours, les inscrits accèdent au voyage dans l’onglet Infos. Les organisateurs y préparent une journée par date. Les étapes sont créées dans l’itinéraire de la sortie et affectées à une seule journée, dans l’ordre de l’itinéraire. Une journée sans trajet est possible. La météo du parcours et les horaires du roadbook repartent au début de la journée concernée.

Chaque journée réunit les horaires, le budget du groupe, les restaurants, les réservations et un hébergement. Les états « À confirmer » et « Réservé » servent au suivi des réservations faites auprès des établissements. Les inscrits voient les informations pratiques partagées, leur chambre et leurs colocataires. Les organisateurs gèrent la répartition complète.

Le bilan additionne les budgets journaliers et la distance des étapes affectées. Le budget de la sortie reste indépendant. Les dépenses visibles selon les droits d’accès sont regroupées par date, sans créer de dépense à partir des réservations. Supprimer une journée conserve les étapes et les dépenses de la sortie.

Avant le départ ou pendant la sortie, télécharger une journée ou toute la balade. Les copies coexistent dans Hors connexion. Une modification du programme est signalée à la prochaine consultation en ligne. Les copies enregistrées restent sur le téléphone jusqu’à leur actualisation ou leur suppression.

### 17. Sondages de disponibilité

**Impact 4/5 · Complexité faible**

Avant publication, sonder les membres sur les dates, les destinations, la difficulté, le budget maximal et la présence d’un passager. Recommander la combinaison qui réunit le plus de participants. Transformer le résultat retenu en événement sans ressaisir les informations.

**Implémenté dans l’application Flutter et l’API, à valider sur téléphone.** Dans Évènements, « Sondages du club » est disponible même sans sortie publiée. Chaque membre actif peut proposer jusqu’à six créneaux et six destinations, chacune avec une difficulté et un tarif par personne. Les propositions restent fixes après le lancement. Le vote est modifiable et peut être retiré.

Un membre coche les dates qui lui conviennent pour chaque proposition. Il peut aussi déclarer son indisponibilité, fixer un plafond privé par personne et compter un passager qui ne vote pas séparément. Chaque combinaison est classée d’après les personnes disponibles ensemble. À égalité, la priorité va au nombre de membres, puis au tarif le plus bas et au départ le plus proche. Seuls les choix à venir avec au moins une personne sont éligibles.

L’auteur peut retenir une autre combinaison que celle recommandée ou clore le sondage sans sortie. La clôture fige les totaux et efface les réponses individuelles. Le brouillon reprend le nom, les horaires et les précisions, avec la destination, le niveau et le tarif dans la description. Le budget du groupe est estimé en multipliant le prix par personne par l’effectif retenu, passagers compris. Seul l’organisateur est inscrit à la création. La publication et les inscriptions restent explicites.

## Vie associative

### 18. Liste d’attente intelligente

**Impact 5/5 · Complexité faible**

Gérer séparément les limites de personnes et de motos, en tenant compte des passagers. Après un désistement, proposer automatiquement la place disponible avec un délai de confirmation. Envoyer un rappel avant la clôture et laisser l’organisateur gérer les exceptions.

**Implémenté dans l’application Flutter, le web et l’API, à valider sur téléphone.** Dans les participants, les organisateurs peuvent régler les limites dès le brouillon. Une limite vide reste désactivée. Le décompte inclut les organisateurs et distingue les inscrits des places proposées. Sur une sortie limitée, un pilote inscrit peut proposer sa selle dans l’app. Un passager choisit ce pilote et prend une place sans ajouter de moto. La confirmation crée le binôme dans le groupe.

La liste suit l’ordre d’arrivée des demandes compatibles. Quand une place se libère, elle est réservée pendant 2 h par défaut (5 à 1 440 minutes au choix), au plus tard jusqu’au départ. La fiche de la sortie permet de confirmer ou de décliner. L’API envoie une notification puis un rappel au dernier quart du délai, au plus tôt 30 minutes avant expiration. Les notifications sur téléphone dépendent de la configuration Firebase et des autorisations. Une proposition refusée ou expirée passe à la demande suivante.

L’organisateur peut donner la priorité à une demande, prolonger une proposition jusqu’au départ ou retirer une demande. Ces actions respectent les places déjà réservées. Une annulation efface la liste. Les sorties sans quota conservent leur inscription habituelle.

Dans « Notifications », la prochaine échéance est mise en avant parmi les messages chargés. Les alertes de départ donnent accès à la carte et au groupe, le bilan aux souvenirs. Une place libérée se confirme sur la fiche de la sortie. Dans « Mes alertes », régler les catégories, les heures silencieuses et le mode discret. Ce dernier masque les détails, les raccourcis et les comptes à rebours dans les alertes Android. Le centre reste consultable même si Android bloque les notifications.

### 19. Messagerie dédiée à chaque sortie

**Impact 5/5 · Complexité élevée**

Réunir les annonces des organisateurs, la discussion entre inscrits et les sondages de la sortie. Ajouter messages épinglés, réactions, notifications configurables et modération. Pour un changement important, permettre à l’organisateur de demander une confirmation de lecture.

**Implémenté sur Android, sur le web et dans l’API, à valider en sortie.** Dans « Groupe », les inscrits d’une sortie prévue ou en cours peuvent échanger et voter. Les organisateurs peuvent cibler un rythme, demander la lecture d’une annonce et relancer les destinataires en attente toutes les quinze minutes au maximum. Modifier le texte annule les confirmations précédentes. Couper les alertes du groupe concerne aussi les regroupements, l’assistance et le plan B. Les prolongations restent annoncées.

### 20. Dépenses partagées

**Impact 5/5 · Complexité moyenne**

Pour chaque dépense, préciser le payeur, les bénéficiaires et la répartition égale ou personnalisée. Joindre un justificatif, distinguer les dépenses individuelles et collectives, puis calculer les remboursements en limitant le nombre de virements. La première version peut fonctionner sans paiement intégré.

Exemple de bilan personnel — 42,50 € à recevoir, dont 27,50 € de Thomas et 15 € de Julie.

**Implémenté dans l’application Flutter, le web et l’API, à valider sur téléphone.** Dans les dépenses d’une sortie, les organisateurs et administrateurs peuvent attribuer une avance à un inscrit et choisir une personne, des parts égales ou des montants sur mesure. Le mode « Association » conserve les frais dans le budget sans créer de dette, y compris pour les anciennes dépenses. Tous les frais restent inclus dans le total de la sortie. Sur mobile, le menu de la dépense permet de joindre le justificatif.

Les parts sont figées en centimes. Une inscription ou un départ ne modifie pas les frais déjà répartis. Chaque inscrit peut consulter ses avances, sa part et ses virements proposés. La gestion conserve le détail du groupe et les justificatifs. Les soldes se compensent sur l’ensemble de la sortie, avec priorité aux montants identiques puis aux plus grands soldes. Aucun virement réel ni suivi des paiements effectués.

### 21. Invitations simplifiées pour les personnes extérieures

**Impact 5/5 · Complexité moyenne**

Partager un lien temporaire ou un QR code ouvrant un aperçu web sans installation. Réserver des places aux invités, simplifier l’inscription et laisser l’organisateur valider les demandes. Protéger les données sensibles et les positions des participants. Après la sortie, proposer de rejoindre l’association.

## Utilisation personnelle

### 22. Carnet d’entretien intelligent

**Impact 5/5 · Complexité moyenne**

Pour chaque moto du garage, suivre vidanges, pneus, kit chaîne, freinage, révisions, contrôle technique et assurance. Conserver historique et factures. Estimer les échéances avec les kilomètres enregistrés et permettre de corriger le compteur manuellement. Signaler avant un voyage les échéances susceptibles de tomber pendant le trajet.

**Implémenté dans l’application Flutter et l’API, à valider sur téléphone.** Dans « Mon espace moto » → « Garage » → « Carnet d’entretien », saisir le compteur réel puis planifier une échéance par date, kilométrage total ou les deux. Le premier seuil atteint déclenche le rappel. Valider un rappel ou ajouter directement une intervention, son coût, une note, une facture PDF ou photo (4 Mo maximum) et la prochaine échéance.

Le compteur estimé ajoute au dernier relevé les trajets ultérieurs attribués à cette moto. Les balades privées ne comptent que sur leur téléphone. Sur la fiche d’une sortie à venir, les inscrits voient pour leur moto active les échéances avant le départ et celles susceptibles de survenir jusqu’au retour. Le calcul utilise les distances connues des étapes et signale les données manquantes. Le carnet nécessite une connexion et reste réservé au propriétaire. La marque et le modèle suffisent pour créer une moto. L’autonomie théorique dépend de la capacité du réservoir et de la consommation renseignées.

« Archiver la moto » conserve sa photo, ses trajets, ses entretiens et ses factures. Pour réutiliser cette moto, choisissez « Restaurer » puis « Utiliser cette moto ». L’action distincte « Supprimer définitivement » efface sa fiche, son carnet d’entretien et ses factures après confirmation.

### 23. Suivi réel de la consommation

**Impact 4/5 · Complexité faible**

Enregistrer les pleins par moto et calculer consommation observée, autonomie, coût au kilomètre, évolution dans le temps, dépenses mensuelles et annuelles et coût de chaque sortie. Utiliser cet historique pour affiner les recommandations de l’assistant carburant.

### 24. Mode balade personnelle

**Impact 5/5 · Complexité moyenne · Première priorité proposée**

Depuis l’accueil, « Partir rouler » démarre une balade individuelle sans créer d’événement de club. Proposer l’enregistrement libre, le guidage vers une destination ou une suggestion de boucle. Donner accès aux stations, aux photos et aux statistiques. Sauvegarder la balade dans le carnet privé. Permettre ensuite au motard de transformer son parcours en sortie collective sur décision explicite.

**Implémenté dans l’application Flutter, à valider sur téléphone.** Depuis « Partir rouler », le mode libre fonctionne hors connexion après identification du profil. La destination et les boucles de 30 à 180 km utilisent le réseau pour calculer l’itinéraire en France. Le mode Ride suit le tracé. Le guidage intégré ou Google Maps permettent de suivre une destination.

Les balades terminées sont sauvegardées dans un espace privé du compte. L’application conserve une copie locale séparée par serveur et par profil, y compris hors connexion. Les brouillons et les photos restent sur le téléphone. Une interruption conserve le journal GPS et la reprise est manuelle. L’enregistrement est limité à 16 000 points. Une copie vers le club demande confirmation et crée un brouillon. Seuls les champs de la sortie et les coordonnées du parcours validé sont transmis au club. Les photos, les horaires GPS, la vitesse et la moto restent privés.

Dans **Mes balades privées**, choisir **Sauvegarder sur mon compte** puis **Synchroniser** pour importer les anciens enregistrements encore présents sur le téléphone. La même action sur une fiche importe uniquement cette balade. Attendre la confirmation de sauvegarde avant de désinstaller l’application. À la connexion sur un autre appareil, le carnet récupère les journaux synchronisés du même compte. Supprimer une balade synchronisée retire son tracé des autres appareils. Les photos de ces appareils restent accessibles dans **Mes balades privées** puis **Photos conservées sur ce téléphone**. Leur propriétaire peut les exporter ou les effacer individuellement. Les photos de l’appareil qui confirme la suppression sont supprimées avec la balade.

Le **Bilan moto** de la fiche et de la relecture est calculé localement à partir des mesures disponibles. Les anciens journaux à six valeurs restent lisibles. Un septième champ facultatif conserve l’accélération linéaire en cm/s² pour les nouveaux enregistrements privés. Les interruptions du GPS et les pauses manuelles ne créent pas de virages. Les données privées restent exclues des comparaisons du groupe.

## Expérience et souvenirs

### 25. Carte personnelle des routes à découvrir

**Impact 5/5 · Complexité élevée**

Afficher les routes parcourues et favorites, les zones inconnues, les cols à découvrir, les départements visités et les recommandations des compagnons. Relier cette carte au générateur de balades pour demander, par exemple, une boucle de 150 km empruntant un maximum de routes inédites pour le pilote.

### 26. Comparaison du parcours prévu et réalisé

**Impact 4/5 · Complexité moyenne**

Comparer la distance, la durée, les pauses et le budget réels aux prévisions. Superposer le tracé prévu et le trajet effectué sur une carte animée. Aider l’organisateur à comprendre les écarts et à ajuster une future édition.

### 27. Partage temporaire avec les proches

**Impact 5/5 · Complexité moyenne**

Générer un lien privé accessible sans compte à une personne de confiance. Afficher l’heure de départ, la destination, l’arrivée estimée et, au choix du pilote, sa position. Proposer une notification d’arrivée. Laisser le pilote choisir la précision et la durée du partage, avec expiration automatique et révocation immédiate.
