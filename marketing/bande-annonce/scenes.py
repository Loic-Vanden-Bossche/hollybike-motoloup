"""Conducteur à 120 BPM. Une seconde équivaut à trente images."""

import json
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
BASE = ROOT / "marketing/output/bande-annonce"
WORK = BASE / "work"
PROOFS = BASE / "controle"
RAW = ROOT / "marketing/output/presentation-client/raw"
CLUB = ROOT / "marketing/output/club/20261227-022140-cartes"
BRAND = json.loads((ROOT / "marketing/assets/brand.json").read_text())
PHOTOS = {
    x["file"][:-4]: x
    for group in json.loads((CLUB / "credits.json").read_text()).values()
    for x in group
}
FPS = 30
END = 116


def frame(sec):
    return int(sec * FPS + 0.5)


def shot(
    sec,
    style,
    bg="",
    label="",
    title="",
    sources="",
    *,
    reverse=False,
    sub="",
    offset=0,
    speed=1,
    cut="",
):
    return {
        "start": frame(sec),
        "style": style,
        "photo": str(bg),
        "label": label,
        "title": title.split("|") if title else [],
        "sources": sources.split(),
        "reverse": reverse,
        "sub": sub,
        "offset": offset,
        "speed": speed,
        "cut": cut,
    }


# Chaque couple de captures est cadré indépendamment, sans agrandissement de détail.
scenes = [
    shot(0, "opening", 264993),
    shot(1, "opening", 2561),
    shot(1.75, "opening", 959463),
    shot(2.5, "opening", 660299),
    shot(3, "opening", 948906),
    shot(3.5, "question", 809449, title="On roule|où dimanche ?"),
    shot(6, "brand", 559132),
    shot(8, "phones", 1200200, "Agenda", "La prochaine|sortie.", "03-a01 03-xfiche", cut="mint"),
    shot(
        12,
        "phones",
        934537,
        "Sondages",
        "Une date.|Un col.",
        "05-b03 05-c01",
        sub="Le club vote.",
        reverse=True,
    ),
    shot(
        16,
        "phones",
        640591,
        "Groupes d’allure",
        "Qui ouvre|la route ?",
        "14-a015",
        sub="Pilotes, passagers et serre-files.",
    ),
    shot(
        19,
        "desk",
        150160,
        "Espace web",
        "Le club à vos couleurs.",
        "w:0402-images w:0403-couleurs",
        cut="dash",
    ),
    shot(
        22.5,
        "phones",
        "alps/roselend",
        "Voyage",
        "Trois jours.|Deux nuits.",
        "09-a01 09-xhotel",
        sub="Étapes, hôtels et chambres.",
    ),
    shot(
        26,
        "phones",
        767841,
        "Dépenses",
        "Qui doit|combien ?",
        "21-b03 21-b05",
        reverse=True,
        sub="Chacun voit sa part.",
    ),
    shot(
        29,
        "desk",
        934537,
        "Roadbook",
        "Générer une boucle.",
        "m:book-loop m:loop-ready",
        cut="mint",
    ),
    shot(32, "wide", 150160, "Roadbook", "Survoler les étapes.", "v:option-survol"),
    shot(34, "snap", 1335826),
    shot(34.5, "snap", 827062),
    shot(34.75, "launch", 719064, title="En selle."),
    shot(
        36,
        "relief",
        label="Bourg-d’Oisans   /   Valloire",
        title="Le Galibier",
        sources="v:massif",
        cut="light",
    ),
    shot(
        40,
        "weather",
        716063,
        "Météo sur le trajet",
        "Où passe la pluie ?",
        "v:weather v:radar",
        offset=0.2,
        speed=1.25,
    ),
    shot(
        44,
        "phones",
        "alps/vanoise",
        "Alertes de route",
        "Route|fermée ?",
        "10-c01 10-c05",
        reverse=True,
        sub="Découvrez la variante.",
    ),
    shot(
        48,
        "desk",
        1329550,
        "Pause essence",
        "Un plein, une minute de détour.",
        "m:fuel-route m:fuel-stop",
        cut="dash",
    ),
    shot(52, "day", 559132, "Guidage GPS", "De jour.", "m:gps-jour"),
    shot(53, "day", 716063, "Guidage GPS", "De nuit.", "m:gps-nuit"),
    shot(
        54,
        "guide",
        873340,
        "Navigation",
        "Virage serré|à droite.",
        "v:guide",
        offset=2.7,
        speed=1.34,
    ),
    shot(
        61.5,
        "phones",
        54864,
        "Trafic et météo",
        "Sur votre|itinéraire.",
        "m:gps-travaux m:gps-radar",
        reverse=True,
    ),
    shot(
        64.5,
        "wide",
        827066,
        "Mode Ride",
        "Où sont les autres ?",
        "v:groupe",
        offset=2.5,
        speed=1.55,
        cut="mint",
    ),
    shot(70, "wide", 827066, "Mode Ride", "Le groupe en direct.", "v:suite-ride", speed=1.35),
    shot(
        73,
        "phones",
        427041,
        "Statut du groupe",
        "Un pépin ?",
        "14-b04 14-b01",
        sub="Prévenez les autres à l’arrêt.",
    ),
    shot(76, "solo", 56484, title="Et en|solo ?"),
    shot(
        78,
        "free",
        56484,
        "Balade libre",
        "Rouler sans destination.",
        "16-01-libre m:suite-libre-roule",
    ),
    shot(81.5, "snap", "alps/studio-grave"),
    shot(82.5, "snap", "alps/studio-alpages"),
    shot(
        83.5,
        "phones",
        "alps/studio-galibier",
        "Album partagé",
        "Une photo.|Un lieu.",
        "17-b01 17-d02",
        reverse=True,
        sub="Revenez à cet instant.",
    ),
    shot(87, "snap", 1641431),
    shot(87.5, "snap", "alps/galibier"),
    shot(
        88,
        "wide",
        "alps/grave",
        "Immersion 3D",
        "Survoler les lacets.",
        "v:panorama",
        offset=3.3,
        speed=1.94,
        cut="light",
    ),
    shot(
        92,
        "wide",
        "alps/place-1",
        "Immersion 3D",
        "Retrouver les rues de Valloire.",
        "v:rues",
        offset=1.05,
        speed=1.48,
    ),
    shot(
        96,
        "movie",
        "alps/studio-galibier",
        "Film souvenir",
        "Vos traces.|Vos photos.",
        "v:galibier",
        offset=28.7,
        speed=1.62,
        sub="Le film de votre sortie.",
        cut="dash",
    ),
    shot(
        101,
        "phones",
        1200200,
        "Bilan   /   Les balcons du Vercors",
        "110 virages.",
        "20-a01",
        sub="56 à gauche. 54 à droite.",
        reverse=True,
    ),
    shot(104, "garage", 67946, "Garage", "Le suivi de vos motos.", "11-a01 11-e01"),
    shot(
        107,
        "phones",
        120138,
        "Carnet et badges",
        "Chaque sortie|compte.",
        "22-a01 22-d01",
        reverse=True,
        cut="mint",
    ),
    shot(110, "snap", 733493),
    shot(110.5, "snap", 873340),
    shot(111, "snap", "alps/studio-galibier"),
    shot(111.5, "snap", 809449),
    shot(112, "final", 688663, title="À dimanche ?"),
]
for i, s in enumerate(scenes):
    s["index"] = i
    s["end"] = scenes[i + 1]["start"] if i + 1 < len(scenes) else frame(END)
    assert s["end"] > s["start"]


def photo(key):
    return CLUB / PHOTOS["ride/" + key if key.isdigit() else key]["path"]


def asset(name):
    if name.startswith("v:"):
        if name == "v:massif":
            return WORK / "massif.mp4"
        if name == "v:galibier":
            return ROOT / "docs/medias/galibier.mp4"
        return RAW / "maps" / (name[2:] + ".mp4")
    if name.startswith("m:"):
        return RAW / "maps" / (name[2:] + ".jpg")
    if name.startswith("w:"):
        return RAW / "web" / (name[2:] + ".jpg")
    return RAW / "mobile" / (name + ".png")


if __name__ == "__main__":
    for s in scenes:
        for f in ([photo(s["photo"])] if s["photo"] else []) + list(map(asset, s["sources"])):
            if not f.exists():
                raise SystemExit(f"Source manquante · {f}")
    print(len(scenes), scenes[-1]["end"])
