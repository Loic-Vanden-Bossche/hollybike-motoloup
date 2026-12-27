"""Generate an offline campaign guide. Only relative links to public demo artwork."""

import argparse
import json
import re
from collections import defaultdict
from datetime import datetime
from html import escape
from pathlib import Path
from zoneinfo import ZoneInfo

if __package__:
    from . import phototheque
else:
    import phototheque

PARIS = ZoneInfo("Europe/Paris")
MONTHS = "janv. févr. mars avr. mai juin juil. août sept. oct. nov. déc.".split()
SCENES = [
    (
        "live",
        "En cours",
        "Groupe",
        "Sur la deuxième étape, montrez les allures, les binômes et l’autonomie partagée. Ce scénario ne simule aucun déplacement GPS en direct.",
    ),
    (
        "queue",
        "Inscriptions",
        "Organiser",
        "Comparez les limites de personnes et de motos. Ouvrez la liste d’attente et repérez la demande prioritaire.",
    ),
    (
        "trip",
        "Voyage",
        "Préparer",
        "Parcourez les sept étapes des trois journées, puis ouvrez les hébergements, la répartition des chambres et les frais.",
    ),
    (
        "galibier",
        "Édition passée",
        "Souvenirs",
        "Dans Archives, lancez le film du Galibier. Suivez les motos sur le tracé et ouvrez les photos prises en chemin.",
    ),
    (
        "sommet",
        "Prochaine édition",
        "Carte",
        "Même col, nouvelle sortie. Repérez la date dans Mes sorties et ouvrez le roadbook pour préparer les pauses.",
    ),
    (
        "vote",
        "Décision du club",
        "Sondages",
        "Retrouvez la sortie issue du vote. Comparez avec « Le grand pique-nique du club », encore ouvert aux réponses.",
    ),
]

CSS = """
*{box-sizing:border-box}html{background:#09151b;color:#ecf7f6;font:16px/1.5 Inter,Arial,Helvetica,system-ui,sans-serif;color-scheme:dark;scroll-padding-top:1rem}
body{width:min(1170px,93%);margin:auto}a{color:#71ebd2;text-underline-offset:.2em}a:hover{color:#ffd7b2}a:focus-visible,summary:focus-visible{outline:3px solid #ff9456;outline-offset:3px}
header,nav,.logo,.tags,.facts,.tools,.links{display:flex;align-items:center;gap:1rem;flex-wrap:wrap}
header{padding:1.35rem 0;justify-content:space-between}nav a,.logo{text-decoration:none;font-weight:650}.logo{gap:.65rem;color:white;font-size:1.4rem;letter-spacing:-.05em}.logo img{width:42px}
.hero{background:#12232c;overflow:hidden;border:1px solid #26454e;border-radius:26px;position:relative;isolation:isolate;padding:clamp(1.5rem,5vw,4.7rem)}
.hero img{position:absolute;inset:0;width:100%;height:100%;object-fit:cover;z-index:-2}
.hero:after{content:'';position:absolute;inset:0;background:linear-gradient(90deg,#08171efc,#08171edc 34%,#08171e08 90%);z-index:-1}
h1,h2,h3,p{margin:0}h1,h2,h3{letter-spacing:-.035em;line-height:1.15}
h1{font-size:clamp(2rem,4.4vw,3.8rem);max-width:16ch;margin:.4em 0}h2{font-size:clamp(1.65rem,3vw,2.1rem);margin:2.5rem 0 .55rem}h3{font-size:1.3rem}
small,.step{font-size:.77rem;letter-spacing:.085em;text-transform:uppercase;font-weight:750;color:#69efd3}
.start{display:inline-block;background:#ff985b;color:#1c1715;padding:.75rem 1.3rem;border-radius:13px;font-weight:750;text-decoration:none;margin-top:1.3rem}.start:hover{color:#09151b;background:#ffb781}
.facts{display:grid;grid-template-columns:repeat(4,1fr);margin:1rem 0;color:#bdd1d5;gap:.6rem}.facts div{padding:1rem 1.4rem;background:#12242c;border-radius:17px}.facts b{display:block;color:white;font-size:1.5rem}
.grid{display:grid;grid-template-columns:repeat(3,1fr);gap:1rem}article,aside,details{border:1px solid #29444e;background:#12242c;border-radius:20px;overflow:hidden}
article{display:flex;flex-direction:column}.art{aspect-ratio:2.18;display:block;position:relative}.art img{width:100%;height:100%;object-fit:cover;position:absolute}
.step{position:absolute;bottom:.8rem;left:1rem;padding:.4rem .8rem;background:#08151bef;border-radius:2rem}
.copy{display:grid;gap:.7rem;padding:1.15rem;flex:auto;grid-template-rows:auto auto 1fr auto}.meta{color:#ffc597;font-size:.9rem;font-weight:650}
p,footer{color:#bccfd3}article a,summary,aside a{font-weight:650}aside{padding:1.2rem;margin-top:1rem;display:grid;grid-template-columns:1fr 1fr;gap:1.2rem}aside p{margin:.5rem 0}
.tools{margin:1.1rem 0;gap:.6rem}input,select{background:#142c35;border:1px solid #44616c;border-radius:12px;padding:.65rem 1rem;font:inherit;max-width:100%}input{flex:1;min-width:12rem}
details{border-radius:14px;margin:.45rem 0}summary{cursor:pointer;display:grid;grid-template-columns:85px 10rem 1fr 8rem 7rem 1rem;align-items:center;gap:.85rem;padding:.75rem;list-style:none}summary::-webkit-details-marker{display:none}
summary:after{content:'+';color:#62e8cf;font-size:1.35rem}details[open] summary:after{content:'−'}summary:hover,details[open] summary{background:#18333c}
summary img{width:100%;aspect-ratio:1.55;object-fit:cover;border-radius:9px}time,.distance{color:#bcd3d5;font-size:.89rem;font-weight:500}.tag{color:#6ee6cc;font-size:.84rem}
.info{padding:1rem 1.3rem}.links{gap:.6rem 1rem;margin-top:.7rem;font-size:.92rem}
.legs{display:grid;grid-template-columns:repeat(auto-fit,minmax(min(100%,290px),1fr));gap:1rem;list-style:none;padding:0;margin:1rem 0 0}
.legs li{max-width:520px;display:grid;grid-template-rows:auto 1fr auto;gap:.45rem}.legs img{width:100%;height:auto;display:block;border-radius:12px}
.legs .links{margin:0}.legs .links a:last-child{margin-left:auto}
footer{overflow-wrap:anywhere;padding:2rem 0;font-size:.85rem}footer p{margin-top:.7rem}
@media(max-width:900px){.grid{grid-template-columns:repeat(2,1fr)}summary{grid-template-columns:64px 1fr auto 1rem;gap:.22rem .7rem}summary img{grid-row:1/3;aspect-ratio:1}summary time{grid-row:2;grid-column:2}summary .distance{grid-column:3}summary:after{grid-column:4;grid-row:1/3}.facts div{padding:.8rem}}
@media(max-width:620px){.grid,aside{grid-template-columns:1fr}.facts{grid-template-columns:1fr 1fr}.hero:after{background:#06141db0}nav{font-size:.9rem}
summary{grid-template-columns:56px 1fr 1rem;gap:.1rem .5rem;font-size:.96rem}summary img{grid-row:1/4}summary:after{grid-column:3;grid-row:1/4}.tag{grid-row:3;grid-column:2}summary .distance{display:none}.tools input,.tools select{width:100%}.tools input{flex-basis:100%}}
"""


def stamp(value):
    dt = datetime.fromisoformat(value).astimezone(PARIS)
    return f"{dt.day} {MONTHS[dt.month - 1]} {dt.year} · {dt:%Hh%M}"


def km(value):
    return f"{value:,.1f}".replace(",", " ").replace(".", ",") + " km"


def generate(folder: Path) -> Path:
    folder = Path(folder)
    summary = json.loads((folder / "agenda.json").read_text())
    model = json.loads((folder / "campaign.json").read_text())
    phototheque.generate(folder, model, CSS)
    brand, counts = model["brand"], summary["records"]
    items = {e["slug"]: e for e in summary["agenda"]}
    events, journeys, steps = {}, {}, defaultdict(list)
    for table, row, tag in model["rows"]:
        if table == "events":
            events[tag] = row
        elif table == "journeys":
            journeys[tag] = row
        elif table == "event_journey_steps":
            steps[row["event"]["$ref"]].append((row["position"], row["journey"]["$ref"]))

    def asset(key):
        if (
            key not in model["files"]
            or ".." in key
            or not re.fullmatch(r"[a-zA-Z0-9._/-]+", key)
            or not (folder / "media" / key).is_file()
        ):
            raise ValueError(f"Ressource invalide {key}")
        return "media/" + key

    def album(slug):
        return f"{model['prefix']}/photos/albums/{slug}-1-0.jpg"

    html = [
        f"""<!doctype html>
<html lang="fr"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
<title>HollyBike · Guide de démonstration</title><style>{CSS}</style></head>
<body id="haut"><header><a class="logo" href="#haut"><img src="{asset(brand["images"]["darkLogo"])}" alt="">HollyBike</a>
<nav><a href="#demo">Parcours de démo</a><a href="#agenda">Agenda</a><a href="photos.html">Photothèque</a><a href="#credits">Crédits</a></nav></header>
<main><section class="hero"><img src="{asset(brand["images"]["cover"])}" alt="">
<small>Guide de démonstration</small><h1>{escape(brand["tagline"])}</h1>
<div>État du club au {stamp(summary["at"])}</div><a class="start" href="#demo">Commencer la visite ↓</a></section>
<div class="facts"><div><b>{counts["users"]}</b>membres fictifs</div><div><b>{counts["events"]}</b>sorties au calendrier</div>
<div><b>{counts["journeys"]}</b>itinéraires</div><div><b>{counts["event_images"]}</b>souvenirs</div></div>
<h2 id="demo">Six scènes à montrer dans l’application</h2><div class="grid">"""
    ]
    for i, (slug, label, tab, note) in enumerate(SCENES, 1):
        item = items[slug]
        cover = events[slug]["image"]
        if slug == "galibier":
            cover = album(slug)
        html.append(f"""<article><a class="art" href="{asset(cover)}"><img src="{asset(cover)}" alt="">
<span class="step">0{i} · {label}</span></a><div class="copy">
<div class="meta">{stamp(item["date"])}</div><h3>{escape(item["name"])}</h3>
<p><strong>{tab}.</strong> {note}</p><a href="#{slug}">Voir la fiche et les étapes ↓</a></div></article>""")
    html.append(f"""</div><aside><div><small>Profil · Mon espace moto</small>
<p>Dans le carnet, partez des {km(summary["km"])} enregistrés. Comparez les départements et les cols, puis montrez les badges et le suivi de la moto active dans le garage.</p>
<a href="{asset(album("lights"))}">Souvenir des quais ↗</a></div>
<div><small>Explorer · Lieux du club</small><p>Parmi les {counts["club_places"]} lieux partagés, retrouvez les arrêts du Galibier, puis comparez leur position au tracé de la sortie.</p>
<a href="{asset(model["previews"]["route-galibier"][0])}">Aperçu de nuit ↗</a></div></aside>
<h2 id="agenda">Tout le calendrier</h2><p>Heure de Paris. Dépliez une sortie pour voir les étapes et télécharger les tracés.</p>
<div class="tools"><input type="search" aria-label="Rechercher une sortie" placeholder="Rechercher une sortie…" id="query">
<select id="status" aria-label="Filtrer par état"><option value="">Tous les états</option>""")
    for label in ["En cours", "À venir", "Terminée", "Annulée", "Brouillon"]:
        html.append(f"<option>{label}</option>")
    html.append('</select><span id="total" aria-live="polite"></span></div>')
    for slug, item in items.items():
        event = events[slug]
        cover = asset(event["image"])
        state = {1: "Brouillon", 3: "Annulée", 4: "Terminée"}.get(
            event["status"], "En cours" if slug == "live" else "À venir"
        )
        html.append(f"""<details id="{escape(slug)}" data-state="{state}"><summary>
<img loading="lazy" src="{cover}" alt=""><time>{stamp(item["date"])}</time>
<span>{escape(item["name"])}</span><span class="tag">{state}</span><span class="distance">{km(item["km"])}</span></summary>
<div class="info"><p>{escape(event["description"].split(chr(10))[0])}</p>
<div class="links">{item["members"]} inscrit{"s" if item["members"] != 1 else ""} · {km(item["km"])}<a href="{cover}">Couverture</a>""")
        if album(slug) in model["files"]:
            html.append(f'<a href="{asset(album(slug))}">Souvenir</a>')
        html.append('<a href="#demo">Retour au parcours ↑</a></div><ol class="legs">')
        for _, tag in sorted(steps[slug]):
            route = journeys[tag]
            dark, light = map(asset, model["previews"][tag])
            title = escape(route["name"])
            html.append(f"""<li><a href="{dark}">
<img loading="lazy" decoding="async" width="1000" height="600" src="{dark}" alt="Carte de nuit en grand · {title}"></a>
<strong>{title} <span class="distance">{km(route["total_distance"] / 1000)}</span></strong>
<div class="links"><a href="{light}">Jour</a><a href="{dark}">Nuit</a>
<a href="{asset(route["file"])}" download>GeoJSON</a></div></li>""")
        html.append("</ol></div></details>")
    html.append(
        """</main><footer id="credits"><a href="#haut">Haut de page ↑</a> · <a href="photos.html">Photos, auteurs et licences</a>
<p>Club de démonstration. Personnages et sorties fictifs. Cartes HollyBike · OpenFreeMap · © OpenMapTiles · © contributeurs OpenStreetMap, ODbL 1.0 · Relief Mapzen.</p>
<p>"""
        + "<br>".join(escape(s) for s in brand["about"].splitlines()[-3:])
        + """</p></footer>
<script>
const rows = [...document.querySelectorAll('details')], search = document.querySelector('#query'), state = document.querySelector('#status');
const fold = s => s.normalize('NFD').replace(/[\u0300-\u036f]/g,'').toLowerCase();
function filter(){
  for (const row of rows) row.hidden = (state.value && row.dataset.state !== state.value) || !fold(row.textContent).includes(fold(search.value.trim()));
  const count = rows.filter(row => !row.hidden).length;
  document.querySelector('#total').textContent = count + (count > 1 ? ' sorties' : ' sortie');
}
function jump(){
  const target = document.getElementById(location.hash.slice(1));
  if (target?.tagName !== 'DETAILS') return;
  state.value = search.value = ''; filter(); target.open = true; target.scrollIntoView();
}
search.oninput = state.onchange = filter; window.onhashchange = jump; filter(); jump();
</script></body></html>"""
    )
    path = folder / "index.html"
    path.write_text("\n".join(html), encoding="utf-8")
    return path


if __name__ == "__main__":
    cli = argparse.ArgumentParser(description=__doc__)
    cli.add_argument("folder", type=Path)
    print(generate(cli.parse_args().folder))
