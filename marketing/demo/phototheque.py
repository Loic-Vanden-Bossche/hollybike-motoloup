"""Galerie locale et crédits pour chaque photo utilisée, y compris les pièces jointes."""

import json
import re
from base64 import b64decode
from html import escape


def generate(folder, model, css):
    records = model["rows"]
    filenames = model["photographs"]
    catalog = model["sources"]
    media = folder / "collection"
    media.mkdir(exist_ok=True)
    sections = {"Club": [], "Sorties": [], "Souvenirs": [], "Membres": [], "Garage": [], "Lieux": []}
    titles = {key: v["name"] for t, v, key in records if t in ("events", "club_places")}

    def add(section, title, fname=None, inline=None, tag=None):
        if inline:
            if not re.fullmatch(r"(?:b\d+|spare|archive|place-\d+)", tag):
                raise ValueError("Identifiant de pièce jointe inconnu")
            path = media / (tag + ".jpg")
            path.write_bytes(b64decode(inline["$binary"], validate=True))
        else:
            tag = filenames[fname]
            path = folder / "media" / fname
        sections[section].append(dict(name=title, path=path.relative_to(folder).as_posix(), **catalog[tag]))

    brand = model["brand"]["images"]
    add("Club", "Bannière du club", brand["cover"])
    add("Club", "Couverture par défaut", brand["eventCover"])
    for table, row, tag in records:
        if table == "events":
            add("Sorties", row["name"], row["image"])
        elif table == "event_images":
            add("Souvenirs", titles[row["event"]["$ref"]], row["path"])
        elif table == "users":
            add("Membres", row["username"], row["profile_picture"])
        elif table == "rider_bikes" and row["photo"]:
            add("Garage", row["brand"] + " " + row["model"], inline=row["photo"], tag=tag)
        elif table == "club_place_posts" and row["photo"]:
            place = row["place"]["$ref"]
            add("Lieux", titles[place], inline=row["photo"], tag=place)
    (folder / "credits.json").write_text(json.dumps(sections, ensure_ascii=False, indent=2) + "\n")
    html = [
        f"""<!DOCTYPE html>
<html lang="fr"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
<title>HollyBike · Photothèque du club</title><style>{css}
figure{{overflow:hidden;background:#12242c;border-radius:16px;margin:0}}
figure img{{display:block;width:100%;aspect-ratio:1.75;object-fit:cover}}
figcaption{{padding:14px 18px;font-size:.95rem;overflow-wrap:anywhere}}
figcaption b{{display:block;margin-bottom:5px}}
#Membres .grid{{grid-template-columns:repeat(auto-fit,minmax(min(100%,215px),1fr))}}
#Membres img{{aspect-ratio:1}}#Garage img{{aspect-ratio:1.35;object-fit:contain;background:#08151b}}section h2 a{{font-size:1rem;float:right}}
section h2 span{{color:#55e1c3;font-size:.74em;margin-left:.5rem}}
</style></head>
<body id="top"><header><a class="logo" href="index.html">← Guide de démo</a>
<nav>{" ".join(f'<a href="#{s}">{s}</a>' for s in sections)}</nav></header>
<main><small>HollyBike · Collection photo</small><h1>La vie du club</h1>
<p>Ouvrez une photo pour l’afficher en grand. Les liens sous chaque cliché donnent sa source et sa licence.</p>
<p>Les membres, leurs sorties et les lieux de rencontre sont fictifs. Ces photos illustrent la démo.
Les personnes représentées ne témoignent pas pour HollyBike.</p>"""
    ]
    for section, images in sections.items():
        html.append(
            f'<section id="{section}"><h2><a href="#top">Haut ↑</a>{section}<span>{len(images)}</span></h2><div class="grid">'
        )
        for image in images:
            name = escape(image["name"])
            path = escape(image["path"])
            author = escape(image["author"])
            source = escape(image["source"])
            license_url = escape(image["licenseUrl"])
            licence = escape(image["license"])
            year = escape((image.get("date") or image["published"])[:4])
            html.append(f"""<figure><a href="{path}"><img loading="lazy" decoding="async" src="{path}" alt="{name}"></a>
<figcaption><b>{name}</b><a href="{source}">{author}</a> · {year} · <a href="{license_url}">{licence}</a></figcaption></figure>""")
        html.append("</div></section>")
    html.append("""</main><footer>Photos redimensionnées et compressées en JPEG. Recadrage carré pour les portraits.
Les licences indiquées s’appliquent aux fichiers correspondants. <a href="credits.json">Crédits complets</a>
</footer></body></html>""")
    (folder / "photos.html").write_text("\n".join(html))
