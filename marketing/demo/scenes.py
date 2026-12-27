"""Planche photo. Chaque ligne associe une couverture et deux souvenirs.

Les noms de routes renvoient à Commons, les numéros aux clichés CC0 de PxHere.
Les éditions successives d'une même balade ont une sélection distincte.
"""

SPECIAL = {
    # Date, titre et identifiant déterminés dans programme.py.
    "live": "esterel adrets 827063",
    "lights": "lumieres 688663 990775",
    "cafe": "780022 104213 48575",
    "queue": "vignes 958744 767841",
    "full": "avantpays 710547 873620",
    "duo": "640591 1225402 827062",
    "vote": "bourget 50916 1052305",
    "rain": "827066 2561 716063",
    "draft": "934537 120138 150160",
    "trip": "107079 aravis colombiere",
    "galibier": "studio-galibier galibier 1641431",
    "sommet": "place-2 vanoise 1200200",
    "grave": "studio-grave place-3 120138",
    "alpages": "studio-alpages alpages 959463",
    "vercors": "719064 vercors 827062",
}

# First leg identifies the route, except for the three departures from the lake.
SERIES = {
    "bourget chautagne": ["chautagne 780050 382218", "1052305 488257 104213"],
    "lac": [
        "716063 124163 703029",
        "annecy 1328368 813567",
        "1225402 624532 853368",
        "989185 675836 1328367",
        "duingt 999507 703029",
    ],
    "vignes": [
        "919814 948422 970943",
        "778620 721314 919814",
        "958744 873620 265015",
        "488257 919647 663975",
    ],
    "quais": ["427041 141413 120941", "2561 1408705 2947", "place-0 141413 120294", "721314 120138 56267"],
    "valensole": ["1337834 537409 1241314", "valensole verdon 543279"],
    "esterel": [
        "56484 1348293 146831",
        "adrets 959463 713407",
        "559132 531284 809688",
        "67946 427041 1335826",
    ],
    "bourget quais": [
        "54864 56267 752397",
        "827063 850110 733493",
        "752397 719306 48575",
        "22551 120294 1398056",
    ],
    "avantpays": [
        "1408705 48575 710547",
        "780050 264993 1242012",
        "873620 2394 827066",
        "970943 1052305 767841",
        "710547 150160 677376",
    ],
    "traversee": ["675836 bauges 853368", "traversee 1328368 813567"],
    "porte": ["granier 610648 porte", "948906 prealpes 120941"],
    "aravis": ["aravis colombiere chalets"],
    "roselend": ["roselend vanoise 1329550"],
    "bourget revard": ["revard 50916 chat"],
    "annecy arly": ["traversee arly montblanc"],
    "grave": ["grave 1200200 place-3", "place-6 826530 grave"],
    "bourne": ["bourne 873340 vercors", "vercors 873340 granier"],
}


def selections(events):
    used = {}
    scenes = {}
    for event in sorted(events, key=lambda e: e["begin"], reverse=True):
        slug = event["slug"]
        if slug in SPECIAL:
            row = SPECIAL[slug]
        else:
            legs = event["routes"]
            key = " ".join(legs[:2])
            if key not in SERIES:
                key = "lac" if legs[0] == "annecy" else legs[0]
            options = SERIES[key]
            index = used.get(key, 0)
            row = options[index % len(options)]
            used[key] = index + 1
        scenes[slug] = row.split()
    return scenes
