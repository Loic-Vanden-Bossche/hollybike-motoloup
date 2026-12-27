# Prises de l’application en mode clair

Les pilotes rejouent les gestes des tests de widgets avec Flutter. Chaque prise utilise le thème clair de HollyBike et les données de démonstration locales. Le lecteur de photo conserve son fond noir natif. Aucun téléphone ni compte de production n’intervient.

## Reproduction

Depuis la racine du dépôt, partir du [poste Flutter du studio](../../presentation/mobile/README.md) et de l’environnement Python avec Pillow. Les dépendances de l’application doivent déjà être résolues. Les prises nécessitent les photos de la campagne, les aperçus du lac en mode clair et le parcours du Galibier.

```bash
export FLUTTER_ROOT="$HOME/.local/opt/flutter-3.50.4/flutter"
export PUB_CACHE="$HOME/.local/opt/flutter-3.50.4/pub"
export PATH="$FLUTTER_ROOT/bin:$PATH"
mkdir -p marketing/.cache
python3 -B marketing/projection-mobile/prises/clair.py
python3 -B marketing/projection-mobile/prises/guide.py
marketing/.cache/studio/bin/python -B marketing/projection-mobile/prises/inventaire.py
```

Pour rejouer quelques suites, passer leurs noms à `clair.py`, par exemple `clair.py club details`. Les autres groupes sont `depart`, `groupe`, `libre`, `suite` et `carnet`. Les copies des pilotes sont temporaires. Chaque invocation de Flutter acquiert le verrou du studio. Les noms historiques contenant « dark » ou « night » identifient les scénarios réutilisés. Le pilote de projection fournit `HollyTheme.light` aux deux variantes avant le chargement des widgets.

Les sorties restent sous `marketing/output/projection-mobile/`. La série de référence contient 204 prises dans `mobile/`. Le fichier `liste.txt` associe chaque nom au titre de l’écran. Les planches `lot-0.jpg` à `lot-5.jpg` permettent de les parcourir. Les 96 images transparentes de `maps/hud/` et les positions de `maps/guidance.json` sont synchronisées toutes les 500 ms. Les fonds de carte sont produits séparément.
