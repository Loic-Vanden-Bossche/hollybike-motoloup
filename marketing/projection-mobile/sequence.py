"""Une sortie à moto, racontée exclusivement depuis le mobile."""

import sys
from dataclasses import dataclass
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "marketing/bande-annonce"))
import scenes

BRAND, PHOTOS, photo = scenes.BRAND, scenes.PHOTOS, scenes.photo

BASE = ROOT / "marketing/output/projection-mobile"
WORK = BASE / "work"
QA = BASE / "controle"
for folder in (WORK, QA):
    folder.mkdir(parents=True, exist_ok=True)
OLD = ROOT / "marketing/output/presentation-client"
FPS = 30
LENGTH = 180
END = LENGTH * FPS
CHAPTERS = [
    (0, "HollyBike"),
    (8, "Trouver une date et une place"),
    (24, "Répartir les rôles et les étapes"),
    (40, "Tracer une boucle"),
    (50, "Anticiper la météo et les détours"),
    (68, "Partir hors connexion"),
    (80, "Se laisser guider"),
    (94, "Rouler en groupe"),
    (108, "Partir en solo"),
    (118, "Partager les frais et les photos"),
    (132, "Revivre la sortie"),
    (148, "Comparer les virages"),
    (160, "Remplir son carnet"),
    (172, "Le prochain départ"),
]


@dataclass(frozen=True)
class Plan:
    at: float
    kind: str
    bg: str | int = ""
    label: str = ""
    title: str = ""
    detail: str = ""
    takes: str = ""
    left: bool = False
    offset: float = 0
    speed: float = 1

    @property
    def start(self):
        return round(self.at * FPS)

    @property
    def count(self):
        return stops[self.at] - self.start

    @property
    def sources(self):
        return self.takes.split()


p = Plan
PLANS = [
    p(0, "cut", 265015),
    p(0.5, "cut", 959463),
    p(1, "cut", 660299),
    p(1.5, "brand", 107079),
    p(
        4,
        "phone",
        809449,
        "Agenda",
        "On roule|ensemble ?",
        "Le Galibier vous attend.",
        "03-a01>03-xfiche",
    ),
    p(
        8,
        "phone",
        934537,
        "Sondage du club",
        "Qui vient|samedi ?",
        "Votez pour une date|et une destination.",
        "05-b02 05-b03",
        True,
    ),
    p(
        13,
        "phone",
        "alps/colombiere",
        "Résultats",
        "10 partants !",
        "Le col du Granier arrive en tête.|Le club peut créer la sortie.",
        "05-c01",
    ),
    p(
        17,
        "phone",
        640591,
        "Inscriptions",
        "Le quota moto|est atteint ?",
        "Il reste une selle|avec Anouk.",
        "07-a01 07-a03",
        True,
    ),
    p(
        20.5,
        "phone",
        67946,
        "Liste d’attente",
        "Une place|se libère.",
        "Confirmez votre venue|avant la fin du délai.",
        "07-b01>07-b02",
    ),
    p(
        24,
        "phone",
        809449,
        "Groupes d’allure",
        "Chacun|son rythme.",
        "Un ouvreur et un serre-file|pour chaque groupe.",
        "14-a015 14-a02",
        True,
    ),
    p(
        29,
        "phone",
        1200200,
        "Voyage",
        "3 jours|dans les Alpes.",
        "602,5 km au programme.",
        "09-a01",
    ),
    p(
        33,
        "phone",
        "alps/roselend",
        "Étapes et nuitées",
        "Où dort-on|ce soir ?",
        "Du col à l’auberge, chacun|retrouve sa chambre.",
        "09-a01 09-a02",
        True,
    ),
    p(37.5, "cut", 780022),
    p(38.5, "cut", 488257),
    p(39, "cut", 721314),
    p(39.5, "cut", "alps/aravis"),
    p(
        40,
        "phone",
        "alps/galibier",
        "Balade personnelle",
        "Une boucle|de 80 km ?",
        "Choisissez la distance.|L’appli propose un circuit.",
        "16-03-boucle 16-04-tour",
    ),
    p(
        45,
        "wide",
        "",
        "Roadbook",
        "Vos étapes, dans le bon ordre.",
        "",
        "m:book-stages>m:book-result",
    ),
    p(
        50,
        "phone",
        "alps/annecy",
        "Prévisions heure par heure",
        "Au départ.|À l’arrivée.",
        "Comparez la météo avant|de choisir votre équipement.",
        "10-a03 10-a04",
        True,
    ),
    p(55, "weather", "", "Météo sur le trajet", "Où passera la pluie ?", "", "v:weather v:radar"),
    p(
        60,
        "phone",
        1200200,
        "Alertes de route",
        "Route|fermée ?",
        "Une variante évite la fermeture|en sept minutes de plus.",
        "10-c01 10-c05",
    ),
    p(
        64,
        "wide",
        "",
        "Pause essence",
        "Une minute de détour pour le plein.",
        "",
        "m:fuel-route>m:fuel-stop",
    ),
    p(
        68,
        "phone",
        "alps/studio-alpages",
        "Hors connexion",
        "Des zones|blanches ?",
        "Avant de partir, téléchargez|votre sortie sur le téléphone.",
        "12-10-copie 12-11-dossier",
        True,
    ),
    p(
        73,
        "phone",
        660299,
        "Avant le départ",
        "La voix dans|le casque.",
        "Testez la voix du guidage|sur votre intercom.",
        "12-02-prep 12-04-intercom",
    ),
    p(77.5, "cut", 959463),
    p(78, "cut", 827062),
    p(78.5, "launch", 809449, title="En route !"),
    p(
        80,
        "guide",
        719064,
        "Guidage GPS",
        "Virage serré.|À droite.",
        "Suivez le tracé, virage par virage.",
        "v:guide",
        speed=1.31,
    ),
    p(
        89,
        "phone",
        265015,
        "Suivi en direct",
        "Votre GPS,|vos réglages.",
        "Personnalisez votre notification|de suivi GPS.",
        "15-b01 15-b02",
        True,
    ),
    p(94, "wide", "", "Mode Ride", "Où sont les autres ?", "", "v:groupe", speed=0.84),
    p(
        101,
        "phone",
        56484,
        "À l’arrêt",
        "Une pause ?|Une panne ?",
        "Prévenez le groupe|depuis votre téléphone.",
        "14-b04 14-b02",
    ),
    p(106, "break", 56484, title="Et si on partait|en solo ?"),
    p(
        108,
        "free",
        "",
        "Balade libre",
        "Roulez sans destination.",
        "",
        "16-01-libre m:suite-libre-roule",
    ),
    p(
        113,
        "phone",
        67946,
        "Carnet privé",
        "Un trajet|privé.",
        "Pour le partager, masquez|les abords de votre domicile.",
        "16-06-journal 16-10-copie",
        True,
    ),
    p(117.5, "cut", 767841),
    p(
        118,
        "phone",
        767841,
        "Partage des frais",
        "42,50 €|à récupérer.",
        "Indiquez qui a payé.|Chacun retrouve sa part.",
        "21-b03 21-b04",
    ),
    p(123, "cut", 104213),
    p(124, "cut", 1328367),
    p(125, "cut", "alps/studio-grave"),
    p(
        126,
        "phone",
        "alps/studio-galibier",
        "Album partagé",
        "Une photo.|Un souvenir.",
        "Retrouvez où elle a été prise|et revivez le passage en 3D.",
        "17-b01 17-d02",
        True,
    ),
    p(
        132,
        "wide",
        "",
        "Immersion 3D",
        "Reprenez les lacets du Galibier.",
        "",
        "a:panorama",
        offset=1.6,
        speed=1.24,
    ),
    p(
        136,
        "wide",
        "",
        "Immersion 3D",
        "Puis traversez Valloire.",
        "",
        "a:rues",
        offset=1.3,
        speed=1.4,
    ),
    p(
        140,
        "film",
        "alps/studio-galibier",
        "Film souvenir",
        "Votre balade|devient un film.",
        "Les photos du groupe s’affichent|au fil du parcours.",
        "f:galibier",
        offset=26.1,
        speed=1.75,
    ),
    p(147, "cut", 1641431),
    p(147.5, "cut", 873340),
    p(
        148,
        "stat",
        1200200,
        "Les balcons du Vercors",
        "110|virages.",
        "56 à gauche. 54 à droite.",
        "20-a01",
        True,
    ),
    p(
        152,
        "phone",
        "alps/colombiere",
        "Bilan de la sortie",
        "Et le reste|du groupe ?",
        "Comparez vos parcours|et votre temps en selle.",
        "20-a03 20-a04",
    ),
    p(
        156,
        "phone",
        67946,
        "Garage",
        "La prochaine|vidange ?",
        "Suivez le kilométrage et|les échéances de chaque moto.",
        "11-a01 11-e01",
        True,
    ),
    p(
        160,
        "phone",
        1328367,
        "Carnet de route",
        "Où êtes-vous|déjà passé ?",
        "Vos itinéraires et les cols|franchis se dessinent.",
        "22-c03 22-a01",
    ),
    p(
        165,
        "phone",
        "alps/galibier",
        "Badges et niveaux",
        "Le prochain|défi ?",
        "20 niveaux à parcourir,|sortie après sortie.",
        "22-d03 22-d02",
        True,
    ),
    p(169, "cut", 934537),
    p(169.5, "cut", 721314),
    p(170, "cut", 660299),
    p(170.5, "cut", "alps/aravis"),
    p(171, "cut", 809449),
    p(172, "close", 50916, title="On repart quand ?"),
    p(176, "end", 107079, title="À vous de rouler."),
]
stops = {s.at: e for s, e in zip(PLANS, [x.start for x in PLANS[1:]] + [END], strict=True)}
assert all(s.count > 0 for s in PLANS)


def asset(name):
    kind, _, ref = name.partition(":")
    if not ref:
        return BASE / "mobile" / (name + ".png")
    if kind == "f":
        return ROOT / "docs/medias" / (ref + ".mp4")
    if kind == "a":
        return OLD / "raw/maps" / (ref + ".mp4")
    return BASE / "maps" / (ref + (".jpg" if kind == "m" else ".mp4"))


def inputs(s):
    if s.bg:
        yield photo(str(s.bg))
    for src in s.sources:
        for name in src.split(">"):
            yield asset(name)


if __name__ == "__main__":
    missing = {f.name for s in PLANS for f in inputs(s) if not f.exists()}
    print(len(PLANS), "plans", END, "images", sorted(missing))
    sys.exit(bool(missing))
