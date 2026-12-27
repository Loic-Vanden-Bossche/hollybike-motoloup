"""Trois exports autonomes à partir du même montage, avec chapitres et crédits."""

import shutil
import subprocess as sp
import sys

from sequence import BASE, CHAPTERS, LENGTH, OLD, PHOTOS, PLANS, WORK

LIVE = BASE / "HollyBike-Projection.mp4"
MASTER = BASE / "HollyBike-Mobile.mp4"
LIGHT = BASE / "HollyBike-Partage.mp4"
CUTS = {"projection": LIVE, "mobile": MASTER, "partage": LIGHT}
FF = ["ffmpeg", "-v", "error", "-nostdin", "-y", "-threads", "2", "-filter_threads", "1"]


def credits():
    registry = BASE / "sources"
    registry.mkdir(parents=True, exist_ok=True)
    source = OLD / "final"
    for name in ["galibier.json", "photos-club.json", "studio.json"]:
        shutil.copyfile(source / "sources" / name, registry / name)
    shutil.copyfile(source / "assets/Inter-OFL.txt", registry / "Inter-OFL.txt")
    document = """# HollyBike · On roule ensemble ?

Présentation mobile de trois minutes. Les écrans Android en mode clair et les cartes du produit sont mis en scène à partir de cas de démonstration distincts. Comptes, positions, horaires, paiements, alertes, stations et conditions météo sont simulés. Le montage rapproche plusieurs étapes et accélère certains enregistrements. À 2 min 20 s, un extrait du film souvenir du Galibier conserve ses couleurs originales.

## Cartographie

[OpenFreeMap](https://openfreemap.org/), © [OpenMapTiles](https://openmaptiles.org/), © [contributeurs OpenStreetMap](https://www.openstreetmap.org/copyright) sous ODbL 1.0, [Mapzen / Tilezen](https://github.com/tilezen/joerd/blob/master/docs/attribution.md), [RainViewer](https://www.rainviewer.com/), Etalab et IGN, Natural Earth et Wikidata selon les cartes. [Parcours du Galibier](sources/galibier.json) issu du club, calcul d’itinéraire via [OSRM](https://project-osrm.org/).

## Photographies

Les plans de coupe et les arrière-plans sont recadrés, ajustés en luminosité et habillés. Les adaptations des photographies sous CC BY-SA conservent leurs licences respectives. Les personnes photographiées ne cautionnent pas le produit. Voir également le [fonds du club](sources/photos-club.json) pour les images intégrées aux interfaces et le [registre du studio](sources/studio.json).

| Image | Auteur | Licence |
|---|---|---|
"""
    mention = [
        "HollyBike · Application mobile. Données de démonstration. Musique originale.",
        "OpenFreeMap · © OpenMapTiles · © contributeurs OpenStreetMap, ODbL 1.0 https://www.openstreetmap.org/copyright · Mapzen · RainViewer.",
        "Photographies recadrées et habillées. Les adaptations des photographies CC BY-SA conservent leur licence. Fonds du club et PxHere CC0.",
    ]
    for key in dict.fromkeys(str(s.bg) for s in PLANS if s.bg):
        item = PHOTOS["ride/" + key if key.isdigit() else key]
        title, author, url = item["title"], item["author"], item["source"]
        licence, link = item["license"], item["licenseUrl"]
        document += f"| [{title}](<{url}>) | {author} | [{licence}]({link}) |\n"
        if licence.startswith("CC BY"):
            mention.append(f"{author} · {title} · {url} · {licence} {link}")
    document += """
## Graphisme et son

Identité visuelle HollyBike. Inter, copyright 2020 The Inter Project Authors, [SIL OFL 1.1](sources/Inter-OFL.txt).
Musique instrumentale originale créée avec Sound pour cette présentation mobile. Bruitages de moto, ambiances et obturateur issus du studio Sound de la présentation du club. Effets d’interface synthétisés. Mixage stéréo sans les pistes audio des vidéos sources.

Conserver les crédits et les licences lors de la diffusion.
"""
    (BASE / "Credits.md").write_text(document)
    return "\n".join(mention)


def prepare():
    data = ";FFMETADATA1\n"
    for (a, title), (b, _) in zip(CHAPTERS, CHAPTERS[1:] + [(LENGTH, "")], strict=True):
        data += f"[CHAPTER]\nTIMEBASE=1/1000\nSTART={a * 1000}\nEND={b * 1000}\ntitle={title}\n"
    chapters = WORK / "chapitres.ffmeta"
    chapters.write_text(data)
    return [
        "-i",
        chapters,
        "-map",
        "0:v:0",
        "-map",
        "1:a:0",
        "-map_metadata",
        "2",
        "-map_chapters",
        "2",
        "-metadata",
        "title=HollyBike · On roule ensemble ?",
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


def export(target, metadata):
    src = FF + ["-i", WORK / "film.mp4"]
    mix = WORK / ("projection.wav" if target == LIVE else "diffusion.wav")
    temp = WORK / target.name
    video = ["-c:v", "copy"]
    if target == LIGHT:
        video = [
            "-vf",
            "scale=1280:720:flags=lanczos",
            "-c:v",
            "libx264",
            "-threads:v",
            "2",
            "-preset",
            "veryfast",
            "-pix_fmt",
            "yuv420p",
            "-g",
            "60",
            "-b:v",
            "920k",
            "-passlogfile",
            WORK / "hd",
        ]
        sp.run(src + video + ["-pass", "1", "-an", "-f", "null", "-"], check=True)
        video += ["-pass", "2"]
    sp.run(
        src
        + ["-i", mix]
        + metadata
        + video
        + ["-b:a", "128k" if target == LIGHT else "192k", temp],
        check=True,
    )
    if target == LIGHT:
        assert temp.stat().st_size < 25_000_000, "Version de partage au-delà de 25 Mo"
    temp.replace(target)
    print(target.name, target.stat().st_size, flush=True)


if __name__ == "__main__":
    metadata = prepare()
    for key in sys.argv[1:] or CUTS:
        export(CUTS[key], metadata)
