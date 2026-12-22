# HollyBike · Périmètre du back-office

Le menu **Mon club** concerne l’association de rattachement du compte connecté. Un compte Root qui ouvre une sortie d’une autre association conserve ce contexte pour les actions sur cette sortie. Le garage, les notifications et les enregistrements personnels restent ceux du compte connecté. Un simple membre accède uniquement à son compte depuis le web.

## Parcours à essayer

| Départ | Actions accessibles |
| --- | --- |
| Tableau de bord | Ouvrir la sortie en cours, la prochaine inscription, une découverte ou le dernier bilan selon les sorties disponibles. |
| Mon club → Sondages | Croiser les dates et les propositions, voter avec un budget et un passager, retirer sa réponse, clôturer ou convertir le choix en brouillon. |
| Mon club → Roadbook | Placer des arrêts, générer une boucle, ajuster les pauses et les routes, survoler le trajet, enregistrer en bibliothèque ou exporter en GPX. |
| Bibliothèque ou sortie → étape | Relire en 3D, simuler les horaires météo, consulter les avis routiers, rechercher une variante du roadbook ou préparer le ravitaillement. La modification crée une copie. Pour un GPX importé, vérifier le nouveau calcul à partir des points de passage. |
| Mon club → Bonnes adresses | Consulter la carte et la liste, contribuer et valider selon les droits du compte. Les lieux sont aussi accessibles depuis le roadbook. |
| Sortie → Voyage | Sur plusieurs jours, organiser les étapes, les hébergements, les repas, les chambres et le budget par journée. |
| Sortie → Participants | S’inscrire comme pilote ou passager, proposer une selle, prendre ou libérer une place réservée, gérer les capacités, les groupes, les rôles et les présences. |
| Sortie en cours | Ouvrir le suivi des positions partagées, consulter les statuts, déclarer un retard ou un besoin à l’arrêt. Fermer le suivi coupe l’abonnement. Les positions anciennes sont retirées. |
| Sortie → Galerie et dépenses | Filtrer ses photos, modifier leur visibilité, retirer ses images, consulter les remboursements et exporter les dépenses autorisées en CSV. |
| Sortie terminée | Consulter les débriefs et comparer les trajets par étape. Ouvrir le studio et exporter un montage vertical WebM avec un navigateur compatible. |
| Mon espace moto | Gérer les motos et les photos, affecter les trajets, consulter le carnet, la carte et les badges, saisir les révisions, factures et échéances. |
| Cloche et compte | Lire les alertes, suivre les liens vers les sorties, régler les catégories et les heures silencieuses, modifier son profil, sa photo et son mot de passe. |

## Limites de la version web

- Le suivi est en lecture seule. La diffusion de sa position, le tableau de bord Ride en conduite, le guidage vocal, les données solo conservées sur le téléphone, les packs hors connexion et la synchronisation des enregistrements GPS restent dans l’application. Les exports GPX et calendrier sont des copies ponctuelles.
- Les brouillons de parcours et les préférences carburant sont propres au navigateur et au profil. Le transfert des caractéristiques de la moto active se fait sur demande. L’autonomie restante est à renseigner avant le calcul des arrêts.
- Les avis DIR sont partiels. La météo demande un accès à Open-Meteo avec des coordonnées arrondies. Une variante est une proposition à vérifier et conserve les arrêts du roadbook.
- Le film est réservé aux inscrits d’une sortie terminée. Il inclut automatiquement les pseudos et avatars de tous les inscrits actifs, les enregistrements terminés rattachés à la sortie et jusqu’à dix photos de sa galerie. Les photos limitées aux inscrits sont incluses. Le carnet solo et les positions en direct sont exclus. Le studio vérifie la version du montage avant le téléchargement. Supprimer une photo ne modifie pas les fichiers déjà exportés. Le rendu WebM requiert un onglet visible et les API de capture du navigateur.

## Vérification locale

- Lancer `bunx @moonrepo/cli run frontend:build` puis `bun test tools/e2e/club.test.ts tools/e2e/event-values.test.ts` et `node --test packages/app/test/*.test.cjs`.
- Utiliser des comptes fictifs d’une instance de développement pour les essais de création et de publication de sorties. Contrôler les restrictions avec un membre, un administrateur et un organisateur.
- En mode test, le serveur désactive le chargement périodique des prix et des marques. Vérifier le message d’indisponibilité, puis utiliser des réponses de test pour contrôler la liste et les calculs.
