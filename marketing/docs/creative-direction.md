# La route du Galibier

La première image restitue le relief et la position des compagnons dans l’application. La sortie se prépare ensuite dans le club, avec son roadbook et sa météo. Le guidage conduit à la carte de groupe. La photo du col et les statistiques terminent la traversée. Cette narration réunit la préparation d’une prochaine sortie et la relecture d’une édition passée.

## Composition

- Inter, logo et mot-symbole locaux. Bleu pétrole de nuit, vert menthe, blanc givré et cuivre clair. Le dessin des courbes et le filet à double contour reprennent les motifs de l’app. Ils restent derrière les téléphones. Le relief des captures vient du moteur du produit.
- Trois photographies du massif couvrent la fresque de 11 520 × 2 560 px. Les fondus ont lieu à l’intérieur des images. Les raccords 02–03 et 06–07 traversent la route décorative. Les écrans convergent vers ces raccords en gardant les noms et commandes dans leur propre panneau. La météo, le panorama et le bilan restent frontaux.
- Le verre et le cadre sont projetés ensemble en vue orthographique. Aucun reflet sur les textes. Les prises de 1 080 × 2 160 sont redimensionnées proportionnellement. Taille, rotation et décalage figurent dans [campaign.ts](../src/campaign.ts).
- [Couverture](../output/fr-FR/feature-graphic.png) de 1 024 × 500 px obtenue depuis un rendu double. Les lacets forment le sujet. Le mot-symbole à gauche reste distinct de la commande de lecture centrale.
- Les [épreuves](../output/fr-FR/qa/) incluent la fresque, les trois premiers panneaux et les couples sans gouttière et avec 36 px d’écart. Le contrôle final compare les pixels des huit découpes et des deux diptyques avec le master.

## Montage

Les deux bandes-annonces durent 840 images à 30 i/s. Les plans verticaux agrandissent le téléphone. Le paysage ajoute des gros plans synchrones de l’immersion et du guidage, des détails des captures fixes pour le roadbook, le Lautaret et la vue de groupe, et des photos de la région. La carte et les gestes filmés restent ceux de l’application.

| Images incluses | Action |
|---|---|
| 0–115 | Relecture du relief et des positions |
| 116–193 | Défilement de l’agenda |
| 194–279 | Survol de l’itinéraire |
| 280–389 | Météo en altitude puis choix d’un horaire |
| 390–499 | Mise à jour du guidage |
| 500–593 | Cadrage du groupe dans les lacets |
| 594–706 | Photo géolocalisée et consultation de l’album |
| 707–791 | Virages et comparaison |
| 792–839 | Fondu vers la signature |

Une transition de quinze images appartient à la fin de chaque plan avant le suivant. Le montage respecte les horodatages Android et tient la dernière image quand le téléphone ne produit plus de nouvelle trame. Les coupes des deux encodages sont contrôlées par FFprobe. La [visite détaillée](../src/tour.ts) laisse davantage de temps à l’interface et se consulte séparément de la fiche Play.
