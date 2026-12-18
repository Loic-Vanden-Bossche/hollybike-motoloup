# HollyBike · Audit des parcours web et Flutter

Revue locale du 17 décembre 2026. La priorité est de pouvoir terminer une action, revenir au bon endroit et comprendre ce qui se passe quand le réseau tarde.

## Ce qui gênait le plus

| Impact | Constat reproductible | Changement et vérification |
| --- | --- | --- |
| Bloquant | À 390 × 816, la carte des événements web masquait 3 098 px de contenu. Les membres et les trajets avaient le même problème. | Le contenu a sa hauteur naturelle dans une zone défilante. Après correction, 3 794 px sont parcourables dans 678 px. La page suivante et les dernières lignes sont accessibles. |
| Bloquant | Un lien direct vers les événements pouvait charger la liste de gestion pour un membre dont le menu ne proposait que le compte. | Contrôle du profil avant le rendu de l’espace. Retour à `/account` et zéro requête de liste dans le scénario membre. Les droits côté serveur restent à vérifier indépendamment. |
| Fort | Ouvrir une fiche détruisait le contexte de la liste. Revenir aux sorties Flutter pouvait recréer l’écran. | Retour web à 1 145 px après passage à 0 sur la fiche. Page et recherche restaurées dans des scénarios distincts. Flutter retrouve le même contrôleur d’onglets. |
| Fort | Une recherche lente pouvait remplacer une plus récente. La pagination des profils envoyait le numéro de page des événements comme taille de page. | Recherches en parallèle, réponses obsolètes ignorées, taille stable, arrêt selon le nombre de pages renvoyé et état d’erreur avec nouvelle tentative. Tests de saisie rapide, effacement et réponse tardive. |
| Fort | La connexion acceptait les doubles envois. Plusieurs refus simultanés pouvaient laisser des appels sans résultat. | Un envoi pour deux validations successives. Quatre refus web simulés ont déclenché un renouvellement commun et quatre reprises. Un échec de connexion Flutter réactive le bouton. |
| Fort | Le guide pouvait avancer après un échec. La réinitialisation du mot de passe menait à une invitation Android. | Une erreur simulée laisse le guide sur le profil. Le nouvel essai atteint l’association, les invitations puis le récapitulatif. Un lien incomplet est expliqué. La validation au clavier ramène à la connexion. |
| Fort | La bibliothèque web ignorait l’association de l’URL, indiquait seulement l’heure et pouvait réutiliser le fichier de la fiche précédente. | Filtre envoyé dès la première requête, date complète, fichier remis à zéro entre fiches. Essai en erreur puis réussi avec rechargement de la liste. |
| Confort | Sur la fiche Flutter à 320 px et texte à 160 %, « Modifier » masquait le compteur de photos. Une miniature absente laissait une grande zone vide. | Action compacte avec infobulle et libellé accessible. État de repli explicite pour les grands aperçus et icône pour les petits. |
| Confort | Sur le tableau de bord web à 320 px, la dernière ligne de légende chevauchait les barres. | Légende compacte, marge haute, mois en français, graduations entières et infobulles contenues. Vérifié avec 12 mois de données en mode sombre. |

Les recherches web restent en mémoire, avec un maximum de 24 visites par instance de l’espace. Un rechargement complet efface ce contexte. La restauration attend le contenu asynchrone pendant quatre secondes au maximum et cède la main dès une interaction.

## Animations et transitions

Les durées ci-dessous sont celles des composants. Elles ne mesurent ni la latence réseau ni le temps de rendu sur un téléphone.

| Moment | Comportement retenu | Pourquoi |
| --- | --- | --- |
| Navigation principale Flutter | Fondu de 180 ms à l’aller, 150 ms au retour. | Les onglets de même niveau gardent une barre stable. |
| Détail secondaire, connexion et inscription | Fondu et déplacement vertical de 1,8 % sur 220 ms, retour en 170 ms. | Un seul mouvement piloté par la route remplace la superposition avec une entrée du formulaire de 650 ms. Une inversion à mi-parcours restitue la même position. |
| Fiche de sortie et carte | Photo partagée sur 300/240 ms. Carte sur 240/190 ms avec création différée de la vue native. | La photo et le titre gardent leur chorégraphie. Les tests de carte couvrent le retour immédiat et le maintien de la surface pendant une fermeture interrompue. |
| Import Flutter | Trois étapes pilotées par les états de création, d’envoi et de rattachement. Fondu de libellé en 180 ms. | L’ancien indicateur inventait une progression et attendait encore 900 ms après succès. La nouvelle fenêtre se ferme dès le résultat, y compris en erreur. |
| Listes et panneaux web | Entrée de 220 ms au niveau du panneau, corps du tableau en 160 ms, recherche après 240 ms de pause. | Les lignes ne défilent plus une à une. Les anciennes lignes restent visibles mais inactives pendant le remplacement. Dix frappes rapides ont généré une seule requête. |
| Menu mobile et fenêtres web | Menu en 220/170 ms, fenêtres en 180 ms sur Chrome compatible. | Le focus passe à « Fermer le menu » puis revient au déclencheur avec Échap. La fenêtre native rend aussi le focus. Les navigateurs sans transitions discrètes gardent une entrée simple. |
| Statistiques | Premier dessin en 420 ms, mises à jour en 220 ms. | Les graphiques ne disparaissent plus avant chaque mise à jour. Leur code est chargé à la demande. |
| Réduction des animations | Transitions de route neutralisées, pulsations et reflets de chargement arrêtés. Préférence système prise en compte sur le web et par les graphiques. | Vérification du changement de préférence à chaud sur les boucles Flutter, des animations CSS et du focus dans Chrome. |

Le JavaScript initial du build Vite passe de **290,63 à 114,35 Ko gzip**, soit environ **61 % de moins**. Les modules graphiques et cartographiques restent lourds lorsqu’ils sont sollicités. Le gain mesuré concerne le transfert initial du code. Mesurer séparément le temps d’accès à la première action et les images lentes sur appareil.

## Couverture et limites

| Famille | Vérifié localement | À valider en conditions réelles |
| --- | --- | --- |
| Accès, consentement et comptes | Connexion, récupération, formulaires, invitation, confidentialité, accès restreint, lien vers la suppression, profil et choix du thème. | Réception des e-mails, ouverture des liens Android et suppression effective sur un compte jetable. |
| Administration web | Tableau de bord, guide en trois étapes, configurations hébergée et autonome, associations, membres, invitations, signalements et pages introuvables. | Envoyer une invitation, modérer un contenu, enregistrer une configuration et contrôler les droits avec l’API de test. |
| Événements | Listes personnelles, globales et archives, recherche, agenda par mois, détail, formulaire, dates, validation, participation, dépenses, bilan, photos et états GPS. | Créer et publier avec un organisateur, rejoindre depuis un second appareil, terminer et rapprocher les bilans. |
| Trajets et médias | Bibliothèque, détail, import simulé, miniatures, galeries de 16 photos, parcours utilisateur, géométrie, lecture et logique de stations. | Rendu des tuiles dans la vue Android, permissions, partage de position, interruption réseau, cache et transferts volumineux. |
| Navigation et ergonomie | Chrome à 320, 390, 1 280 et 1 366 px. Flutter de 320 à 600 px selon les scénarios, texte jusqu’à 200 %, clair et sombre. | TalkBack, clavier virtuel, retour prédictif, rotation, appareil Android à mémoire limitée et lisibilité en extérieur. |

Le contrôle web a utilisé le build local et des réponses HTTP simulées avec 26 sorties, 28 trajets, 12 profils et trois rôles. Les erreurs et refus ont été injectés localement. Un passage sur une page vérifie le rendu ou la redirection, sans présumer la réussite des écritures. Les 97 captures Flutter proviennent des tests de widgets, avec revue visuelle ciblée. Aucun appareil n’était connecté à ADB et l’accélération KVM était absente. La suite intégrée complète contre le serveur et les mesures de fluidité sur GPU restent à faire.

### Reproduire les contrôles

- Dans `packages/app`, exécuter `flutter analyze --no-pub`, `flutter test --no-pub --concurrency=1` et `node --test test/fuel_plan.test.cjs`. Définir `HOLLYBIKE_VISUAL_DIR` sur un dossier local pour les captures. Résultats de la passe, 92 tests Flutter et 5 tests JavaScript réussis.
- Dans `packages/frontend`, exécuter `bun run lint` et `bun run build`. Vite signale la taille des modules différés et l’export facultatif `useOptimistic` de la compatibilité Preact. ESLint signale des règles de style dépréciées.
- Le scénario [Chrome intégré](../tools/e2e/browser.mjs) couvre désormais aussi la recherche de trajet, le retour arrière, le menu au clavier et la redirection d’un membre. Sa syntaxe et les interactions ajoutées ont été vérifiées localement. La suite complète nécessite une instance de test isolée.
- Pour la prochaine mesure, enregistrer en mode profil sur un téléphone à 60 Hz dix séquences liste → détail → carte → retour, à froid puis à chaud. Relever séparément le temps de construction et de rendu au 95e centile, les images au-delà de 16,7 ms et la latence jusqu’au premier geste accepté. Refaire le test avec 100 sorties, 50 photos et une trace longue.

## Améliorations produit à prioriser

| Priorité | Hypothèse et première expérience | Indicateur à suivre |
| --- | --- | --- |
| 1 · Prochaine sortie | Donner à chaque membre une action prioritaire selon la situation. Avant le départ, afficher le rendez-vous, l’heure et le téléchargement. À l’arrêt, proposer la reprise du suivi. Après l’arrivée, proposer de terminer puis partager. Tester d’abord sur la première carte de l’accueil. | Temps entre ouverture et action utile, proportion des suivis correctement terminés. |
| 2 · Continuité sans réseau | Préparer un dossier de sortie hors ligne avec tracé, étapes et rendez-vous. Afficher les envois en attente, permettre une reprise sans doublon et une suppression locale. | Part des trajets récupérés après coupure et nombre de doublons après reconnexion. |
| 3 · Préparation à plusieurs | Proposer à l’organisateur un contrôle avant publication avec les horaires incohérents, les étapes sans tracé et le lieu de départ manquant. Afficher un aperçu membre et permettre de dupliquer la sortie sans inscriptions ni photos. | Temps de préparation, part des brouillons publiés et nombre de corrections après publication. |
| 4 · Retour du groupe | À l’arrivée, permettre une confirmation volontaire sans GPS permanent. Afficher les confirmations manquantes à l’organisateur et préciser quand le partage expire. | Part des retours confirmés, nombre de relances manuelles et compréhension du partage lors d’entretiens. |

Pour ces essais, compter les actions et leur durée sans enregistrer la recherche saisie, une position précise ou le contenu d’une photo.
