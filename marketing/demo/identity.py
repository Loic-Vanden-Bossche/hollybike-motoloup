"""Visuels du club et des sorties. Les portraits du studio suivent l'ordre de pass.dart."""

from __future__ import annotations

import json
import subprocess
from pathlib import Path
from tempfile import TemporaryDirectory

if __package__:
    from . import scenes
    from .extras import BIKES, PLACES
else:
    import scenes
    from extras import BIKES, PLACES

ROOT = Path(__file__).resolve().parents[2]
MARKETING = ROOT / "marketing"
MEDIA = ROOT / "packages/app/tool/studio/data"
RIDERS = ("Lou", "Maxime", "Léa", "Nora", "Hugo", "Jules")
PHOTOS = Path(__file__).with_name("photos")


def _tint(seed: str, night: bool) -> str:
    """Même arrondi et seuils de luminance que ClubBrand.withPalette de l'API."""
    rgb = [int(seed[i : i + 2], 16) for i in (1, 3, 5)]
    target = 255 if night else 0
    for step in range(101):
        colors = [(channel * (100 - step) + target * step + 50) // 100 for channel in rgb]
        linear = [
            x / 12.92 if x <= 0.04045 else ((x + 0.055) / 1.055) ** 2.4
            for x in (value / 255 for value in colors)
        ]
        luminance = sum(c * weight for c, weight in zip(linear, (0.2126, 0.7152, 0.0722)))
        if (night and luminance >= 0.32) or (not night and luminance <= 0.14):
            return "#" + bytes(colors).hex()
    raise ValueError("Teinte incompatible")


def _brand() -> dict:
    tokens = json.loads((MARKETING / "assets/brand.json").read_text())
    seeds = {"accent": tokens["dark"]["accent"], "action": tokens["dark"]["copper"]}
    return {
        "revision": 1,
        "tagline": "Des rives du Bourget aux lacets du Galibier",
        "about": (
            "Au départ de Chambéry, on roule par petits groupes dans les Alpes. "
            "Un café avant de partir, un ouvreur et un serre-file par groupe, "
            "puis tout le monde se retrouve à la pause. Pour ta première sortie, "
            "choisis l’allure tranquille ou demande une place en duo.\n\n"
            "Club de démonstration. Personnages et sorties fictifs.\n"
            "Photos de Wikimedia Commons redimensionnées. Portraits PxHere (CC0).\n"
            "Galibier © Robbie Shade et alpages © Sjaak Kempe (CC BY 2.0) "
            "https://creativecommons.org/licenses/by/2.0/\n"
            "La Grave © MOSSOT (CC BY 3.0) https://creativecommons.org/licenses/by/3.0/"
        ),
        "website": "https://hollybike.chbrx.com",
        "images": {
            "darkLogo": "club/nuit.png",
            "cover": "club/banniere.jpg",
            "eventCover": "club/panorama.jpg",
        },
        **seeds,
        "day": {k: _tint(v, False) for k, v in seeds.items()},
        "night": {k: _tint(v, True) for k, v in seeds.items()},
    }


def catalogue():
    """Only locally reviewed, attributed photographs. Never call a remote avatar service."""
    entries = {}
    for stock in ("ride", "people", "bikes", "alps"):
        entries.update(json.loads((PHOTOS / (stock + ".json")).read_text()))
    sources = json.loads((MARKETING / "assets/manifest.json").read_text())["sources"]
    publication = ["2021-04-21", "2019-09-11", "2017-02-09", "2021-01-07", "2017-02-19", "2016-12-28"]
    for entry in sources:
        name = Path(entry["files"][0]).stem
        if entry["files"][0].endswith(".jpg") and name.startswith("rider"):
            licence, url = entry["rights"].rsplit(" ", 1)
            entries[name] = dict(
                file="studio/" + name + ".jpg",
                title=entry["name"],
                source=entry["origin"],
                author=entry["owner"],
                license=licence,
                licenseUrl=url,
                published=publication[int(name[-1])],
            )
    for key, entry in entries.items():
        if not (entry.get("date") or entry.get("published")) or not all(
            entry.get(k) for k in ("author", "source", "license", "licenseUrl", "title")
        ):
            raise ValueError(f"Source photographique incomplète pour {key}")
    return entries


def render(members: list[str], events: list[dict]) -> dict:
    """Le profil de présentation conserve son avatar personnel."""
    if len(set(e["slug"] for e in events)) != len(events):
        raise ValueError("Deux sorties partagent un identifiant")
    if tuple(n.split()[0] for n in members[1:7]) != RIDERS:
        raise ValueError("Les six pilotes du studio doivent conserver leur ordre")
    catalog = catalogue()
    selected = scenes.selections(events)
    files = {
        key: (
            MEDIA / Path(item["file"]).name if item["file"].startswith("studio/") else PHOTOS / item["file"]
        )
        for key, item in catalog.items()
    }
    portraits = {i: f"rider{i - 1}" if i <= 6 else f"u{i}" for i in range(1, len(members))}
    garage = [f"b{i}" for i in range(len(BIKES))] + ["spare", "archive"]
    places = [f"place-{i}" for i in range(len(PLACES))]
    cache = MARKETING / ".cache"
    cache.mkdir(exist_ok=True)
    with TemporaryDirectory(dir=cache, prefix="club-") as directory:
        folder = Path(directory)
        subprocess.run(
            ["node", str(Path(__file__).with_name("art.mjs")), directory],
            input=json.dumps({k: dict(v, file=str(files[k])) for k, v in catalog.items()}),
            text=True,
            cwd=ROOT,
            check=True,
        )
        sizes = json.loads((folder / "sizes.json").read_text())

        def content(key):
            prepared = folder / (key + ".jpg")
            return (prepared if prepared.exists() else files[key]).read_bytes()

        def photo(key):
            return content(key), *sizes[key]

        def attribution(key):
            source = catalog[key]
            if source["license"].startswith("CC0"):
                return ""
            return source["author"] + " · " + source["license"]

        credits = {key: attribution(key) for key in catalog}
        return {
            "brand": _brand(),
            "clubShots": {"cover": "809449", "eventCover": "107079"},
            "logo": (folder / "jour.png").read_bytes(),
            "assets": {
                "club/nuit.png": (folder / "nuit.png").read_bytes(),
                "club/banniere.jpg": content("809449"),
                "club/panorama.jpg": content("107079"),
            },
            "avatars": {i: content(k) for i, k in portraits.items()},
            "covers": {slug: content(keys[0]) for slug, keys in selected.items()},
            "photos": {
                key: photo(key)
                for key in {k for keys in selected.values() for k in keys[1:]}
                | {"studio-galibier", "studio-grave", "studio-alpages", "1641431", "660299"}
            },
            "bikes": {key: content(key) for key in garage},
            "places": {k: (folder / (k + "-small.jpg")).read_bytes() for k in places},
            "placeCredits": {k: attribution(k) for k in places},
            "credits": credits,
            "sources": catalog,
            "scenes": selected,
            "portraits": portraits,
        }
