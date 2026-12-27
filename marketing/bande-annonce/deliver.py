"""Exports MP4 autonomes, chapitres, crédits et copie de partage sous 25 Mo."""

import shutil
import subprocess as sp
import sys

from scenes import BASE, END, PHOTOS, PROOFS, RAW, WORK, scenes

MASTER = BASE / "HollyBike-Bande-Annonce.mp4"
LIGHT = BASE / "HollyBike-Leger.mp4"
FF = ["ffmpeg", "-v", "error", "-nostdin", "-y", "-threads", "2", "-filter_threads", "1"]
CHAPTERS = [
    (0, "On roule où dimanche ?"),
    (8, "Organiser la sortie"),
    (29, "Du roadbook au Galibier"),
    (40, "Pluie, déviations et essence"),
    (52, "Guidage de jour comme de nuit"),
    (64.5, "Retrouver le groupe"),
    (76, "Rouler en solo"),
    (83.5, "Albums, immersion et film souvenir"),
    (101, "Bilan, garage et badges"),
    (112, "À dimanche ?"),
]


def credits():
    registry = BASE / "sources"
    registry.mkdir(parents=True, exist_ok=True)
    source = RAW.parent / "final"
    for name in ["galibier.json", "photos-club.json", "studio.json"]:
        shutil.copyfile(source / "sources" / name, registry / name)
    shutil.copyfile(source / "assets/Inter-OFL.txt", registry / "Inter-OFL.txt")
    document = """# HollyBike · On roule où dimanche ?

Bande-annonce de 1 min 56 s. Captures de l’application Android, du site et du studio cartographique HollyBike. Les comptes, positions, prix, incidents, horaires, données météo et choix du club sont scénarisés pour la démonstration. Certains enregistrements ont été accélérés. Les marques et logiciels restent la propriété de leurs titulaires. Les personnes photographiées ne cautionnent pas le produit.

## Relief et cartographie

À 36 secondes, le survol du Galibier est une séquence graphique créée pour le film à partir du [tracé du club](sources/galibier.json) et des altitudes [Mapzen / Tilezen](https://github.com/tilezen/joerd/blob/master/docs/attribution.md). La caméra suit environ 9,5 km du parcours de 65,1 km, avec un relief accentué d'un facteur proche de 1,7. Le calcul du tracé provient d’[OSRM](https://project-osrm.org/), avec les données © [contributeurs OpenStreetMap](https://www.openstreetmap.org/copyright) sous ODbL 1.0.

Cartes du produit selon les écrans · [OpenFreeMap](https://openfreemap.org/), [OpenMapTiles](https://openmaptiles.org/), OpenStreetMap, Mapzen, RainViewer, Etalab et IGN, Natural Earth et Wikidata.

## Images

Les photographies de fond et les plans de coupe sont listés ci-dessous. Redimensionnement, recadrage, variations de luminosité et superposition de titres. Les adaptations des photographies sous CC BY-SA conservent les licences correspondantes. Le [fonds photo du club](sources/photos-club.json) recense également les images intégrées aux écrans. Le [registre du studio](sources/studio.json) précise les autres sources. Conserver ces crédits pour la diffusion.

| Photographie | Auteur | Licence |
|---|---|---|
"""
    mention = [
        "HollyBike · Démonstration avec données simulées. Musique originale.",
        "OpenFreeMap · OpenMapTiles · © contributeurs OpenStreetMap, ODbL 1.0 https://www.openstreetmap.org/copyright · Relief Mapzen · RainViewer.",
        "Photographies recadrées et habillées. Les adaptations des photographies CC BY-SA conservent leur licence. Fonds du club et PxHere CC0.",
    ]
    for key in dict.fromkeys(s["photo"] for s in scenes if s["photo"]):
        item = PHOTOS["ride/" + key if key.isdigit() else key]
        title, author, url = item["title"], item["author"], item["source"]
        licence, link = item["license"], item["licenseUrl"]
        document += f"| [{title}](<{url}>) | {author} | [{licence}]({link}) |\n"
        if licence.startswith("CC BY"):
            mention.append(f"{author} · {title} · {url} · {licence} {link}")
    document += """
## Graphisme et son

Identité visuelle HollyBike. Inter, copyright 2020 The Inter Project Authors, [SIL OFL 1.1](sources/Inter-OFL.txt).

Musique instrumentale originale créée avec Sound pour cette bande-annonce. Moteurs, vent et obturateur issus des bruitages Sound de la présentation du club. Sons d’interface synthétisés localement. Mixage stéréo dédié, sans le son des prises vidéo.
"""
    (BASE / "Credits.md").write_text(document)
    return "\n".join(mention)


def prepare():
    PROOFS.mkdir(parents=True, exist_ok=True)
    chapters = ";FFMETADATA1\n"
    for (a, title), (b, _) in zip(CHAPTERS, CHAPTERS[1:] + [(END, "")]):
        chapters += f"[CHAPTER]\nTIMEBASE=1/1000\nSTART={int(a * 1000)}\nEND={int(b * 1000)}\ntitle={title}\n"
    chapter_file = WORK / "chapitres.ffmeta"
    chapter_file.write_text(chapters)
    return [
        "-i",
        WORK / "mix.wav",
        "-i",
        chapter_file,
        "-map",
        "0:v:0",
        "-map",
        "1:a:0",
        "-map_metadata",
        "2",
        "-map_chapters",
        "2",
        "-metadata",
        "title=HollyBike · On roule où dimanche ?",
        "-metadata",
        "artist=HollyBike",
        "-metadata",
        "comment=" + credits(),
        "-metadata:s:a:0",
        "language=fra",
        "-movflags",
        "+faststart",
        "-c:a",
        "aac",
    ]


def export(target):
    src = FF + ["-i", WORK / "picture.mp4"]
    common = prepare()
    temp = WORK / target.name
    if target == MASTER:
        sp.run(src + common + ["-c:v", "copy", "-b:a", "192k", temp], check=True)
    else:
        video = [
            "-vf",
            "scale=1280:720:flags=lanczos",
            "-c:v",
            "libx264",
            "-threads",
            "2",
            "-preset",
            "veryfast",
            "-pix_fmt",
            "yuv420p",
            "-g",
            "60",
            "-b:v",
            "1480k",
            "-passlogfile",
            WORK / "hd",
        ]
        sp.run(src + video + ["-pass", "1", "-an", "-f", "null", "-"], check=True)
        sp.run(src + common + video + ["-pass", "2", "-b:a", "160k", temp], check=True)
        assert temp.stat().st_size < 25_000_000, "Fichier de partage trop lourd"
    temp.replace(target)
    print(target.name, target.stat().st_size, flush=True)


if __name__ == "__main__":
    options = {"full": MASTER, "light": LIGHT}
    for size in sys.argv[1:] or options:
        export(options[size])
