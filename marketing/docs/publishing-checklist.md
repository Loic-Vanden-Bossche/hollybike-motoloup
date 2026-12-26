# Publication manuelle · fiche française

[Consignes Google Play sur les éléments de présentation](https://support.google.com/googleplay/android-developer/answer/9866151?hl=fr) consultées le 27 décembre 2026. Vérifier de nouveau les exigences et le rendu réel dans Play Console à la mise en ligne. L’archive contient les médias et les descriptions à utiliser séparément.

1. Exécuter `bun run marketing:validate --strict` et `bun run marketing:package`. Examiner `output/fr-FR/qa/validation.json`, `output/package.json` et le contenu du ZIP identifié par son empreinte. Les PNG téléphone ont un rapport 9:16, entre 320 et 3 840 px par dimension, sans alpha et sous 8 Mo. La série comporte huit images HD. Les trois premières montrent directement l’interface.
2. Ouvrir la bonne application dans Play Console, puis la fiche principale ou la variante **français (France)** correspondant à cette campagne.
3. Déposer les huit PNG du dossier `phone` dans l’ordre de `listing-assets.json`. Contrôler les positions 01 à 08 après import. Les deux diptyques sont déjà découpés. Garder les masters et les planches de contrôle hors de la fiche.
4. Ajouter `feature-graphic.png` à l’emplacement de l’illustration 1 024 × 500. Vérifier la lisibilité de HollyBike et les lacets de la route et les crédits sous le masque de lecture.
5. Mettre `trailer-16x9.mp4` sur la chaîne YouTube autorisée. Choisir public ou non répertorié, autoriser l’intégration et contrôler l’absence de restriction d’âge, de monétisation, de publicité ou de revendication susceptible de déclencher des annonces. Reprendre le titre et la description proposés dans `listing-assets.json → youtube`, y compris les crédits cartographiques et photographiques, les liens de licence et la mention de simulation. Conserver ces crédits aussi pour les captures sur la fiche. Contrôler le traitement 1080p et la lecture muette sur mobile.
6. Copier l’URL standard de la vidéo YouTube dans la fiche. Utiliser une seule vidéo de présentation. Le MP4 vertical est une déclinaison pour une autre surface. Les montages de 35 s et 60 s sont disponibles séparément dans le studio.
7. Reporter les textes alternatifs de `alt-text.json` lorsque l’interface le permet. Ils décrivent les images en français et restent sous 140 caractères.
8. Prévisualiser sur smartphone, contrôler les petits formats, le premier écran, les marges, les attributions et les éventuels recadrages. Contrôler aussi les surfaces tablette si l’application y est distribuée.
9. Comparer les fiches localisées existantes. Vérifier notamment qu’aucune fiche en anglais ne promet une interface traduite. Ne pas importer ces fichiers sous une fausse locale.
10. Faire valider les droits, la version de l’application, les fonctions activées pour le public visé et l’aperçu final par le propriétaire. Publier depuis la console après son accord.

Aucun script du studio n’envoie les médias à Google Play ou à YouTube.
