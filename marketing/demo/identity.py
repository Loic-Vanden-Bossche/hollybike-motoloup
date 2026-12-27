"""Visuels du club et des sorties. Les portraits du studio suivent l'ordre de pass.dart."""

from __future__ import annotations

import json
import subprocess
from datetime import timezone
from pathlib import Path
from tempfile import TemporaryDirectory
from zoneinfo import ZoneInfo

if __package__:
    from .extras import PLACES
else:
    from extras import PLACES

ROOT = Path(__file__).resolve().parents[2]
MARKETING = ROOT / "marketing"
MEDIA = ROOT / "packages/app/tool/studio/data"
RIDERS = ("Lou", "Maxime", "Léa", "Nora", "Hugo", "Jules")
PARIS = ZoneInfo("Europe/Paris")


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


def render(members: list[str], events: list[dict]) -> dict:
    """Retourne des octets et des chemins relatifs. Le compte de présentation est exclu."""
    if len(set(e["slug"] for e in events)) != len(events):
        raise ValueError("Deux sorties partagent un identifiant")
    source = json.loads((MARKETING / "assets/manifest.json").read_text())
    credits = {
        Path(file).stem: f"{s['owner']} · {s['rights'].split(' https:')[0]}"
        for s in source["sources"]
        for file in s["files"]
        if file.endswith(".jpg")
    }
    portraits, monograms = {}, []
    for index, name in enumerate(members[1:], 1):
        first = name.split()[0]
        if first in RIDERS and index == RIDERS.index(first) + 1:
            portraits[index] = (MEDIA / f"rider{index - 1}.jpg").read_bytes()
        else:
            monograms.append({"index": index, "name": name})

    scenes = []
    for event in events:
        start = event["begin"]
        if start.tzinfo is None:
            start = start.replace(tzinfo=timezone.utc)
        start = start.astimezone(PARIS)
        scenes.append(
            {
                "title": event["title"],
                "slug": event["slug"],
                "km": event["km"],
                "city": event["city"],
                "end": event["end_city"],
                "month": start.month,
            }
        )
    cache = MARKETING / ".cache"
    cache.mkdir(exist_ok=True)
    with TemporaryDirectory(dir=cache, prefix="club-") as directory:
        folder = Path(directory)
        locations = [
            {"title": name, "slug": f"place-{i}", "month": 8} for i, (_, name, *_) in enumerate(PLACES)
        ]
        subprocess.run(
            ["node", str(Path(__file__).with_name("art.mjs")), directory],
            input=json.dumps({"members": monograms, "events": scenes, "places": locations}),
            text=True,
            cwd=ROOT,
            check=True,
        )
        for rider in monograms:
            i = rider["index"]
            portraits[i] = (folder / f"member-{i}.jpg").read_bytes()
        brand = _brand()
        result = {
            "brand": brand,
            "logo": (folder / "jour.png").read_bytes(),
            "assets": {path: (folder / Path(path).name).read_bytes() for path in brand["images"].values()},
            "avatars": dict(sorted(portraits.items())),
            "covers": {},
            "photos": {},
            "bikes": {key: (folder / f"bike-{key}.jpg").read_bytes() for key in ("b0", "spare", "archive")},
            "places": {},
        }
        photos = result["photos"]
        for key, (width, height) in json.loads((folder / "photos.json").read_text()).items():
            file = (MEDIA if key.startswith("rider") else folder) / f"{key}.jpg"
            photos[key] = (file.read_bytes(), width, height, credits[key])
        for i, location in enumerate(locations):
            key = location["slug"]
            if i in (2, 3, 4):
                result["places"][key] = photos[("galibier", "grave", "alpages")[i - 2]][0]
            else:
                result["places"][key] = (folder / f"{key}.jpg").read_bytes()
        for i, scene in enumerate(scenes):
            slug = scene["slug"]
            result["covers"][slug] = (folder / f"cover-{i}.jpg").read_bytes()
            photos[f"carte-{slug}"] = (
                (folder / f"card-{i}.jpg").read_bytes(),
                1200,
                800,
                "HollyBike · illustration du club",
            )
    return result
