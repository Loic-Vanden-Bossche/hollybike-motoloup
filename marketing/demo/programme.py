"""Calendrier du club. Les heures de rendez-vous suivent l'heure de Paris."""

from datetime import date, datetime, time, timedelta, timezone
from random import Random
from zoneinfo import ZoneInfo

PARIS = ZoneInfo("Europe/Paris")
UTC = timezone.utc
DAY = timedelta(days=1)
# First six names follow pass.dart. Index 0 is bound at installation only.
MEMBERS = [
    "Moi",
    "Lou Besson",
    "Maxime Girard",
    "Léa Perrier",
    "Nora Garnier",
    "Hugo Favre",
    "Jules Morel",
    "Camille Roche",
    "Samir Haddad",
    "Élodie Dubois",
    "Nicolas Blanc",
    "Sofia Martin",
    "Bastien Roy",
    "Yasmine Benali",
    "Enzo Richard",
    "Manon Rey",
    "Alex Nguyen",
    "Sarah Lopez",
    "Noé Pelletier",
    "Alice Michaud",
    "Thomas Clerc",
    "Inès Rahmani",
    "Arthur Durand",
    "Chloé Bernard",
    "Luc Meyer",
    "Juliette Arnaud",
    "Gabriel Roux",
    "Maëlle David",
    "Lina Costa",
    "Romain Leroy",
    "Anaïs Vidal",
    "Paul Lemaire",
    "Margot Caron",
    "Simon Dupont",
    "Laura Ferrand",
    "Loris Fontaine",
    "Emma Chevalier",
]
ROLES = {
    1: "Photographe",
    2: "Référent atelier",
    4: "Accueil des nouveaux",
    7: "Présidente",
    8: "Trésorier",
    12: "Référent sécurité",
    15: "Secrétaire",
    23: "Roadbooks",
}

# Pairs of connected stages, including low-altitude alternatives for winter.
RIDES = [
    (
        "Les cabanes de Chanaz",
        "bourget chautagne chat",
        "On retrouve les habitués au port de Tresserve. Déjeuner au bord du canal de Savières avant la traversée du mont du Chat.",
    ),
    (
        "Le tour des deux rives",
        "annecy duingt",
        "Départ d’Annecy côté Est, pique-nique à Doussard et retour par le château de Duingt. Prévoyez votre gourde.",
    ),
    (
        "Les jardins de la combe",
        "vignes bauges",
        "Départ groupé de Chambéry. Café sur la place de Montmélian, puis retour par les petites routes de la combe.",
    ),
    (
        "Du lac aux halles",
        "quais lumieres",
        "On suit le lac depuis Tresserve avant de rejoindre les artisans du centre. Le dernier arrivé choisit la brioche.",
    ),
    (
        "Carnet de voyage en Provence",
        "valensole verdon",
        "Rendez-vous sur le plateau de Valensole. Arrêt photo au-dessus du lac de Sainte-Croix puis déjeuner à Castellane.",
    ),
    (
        "Les roches rouges de l’Estérel",
        "esterel adrets",
        "Corniche le matin et retour par les Adrets. Les deux groupes se rejoignent près du port de Mandelieu.",
    ),
    (
        "Premier guidon au bord du lac",
        "bourget quais",
        "Sortie d’accueil, allure tranquille. Briefing sur le stationnement en groupe et débrief autour d’un café à La Motte.",
    ),
    (
        "Dimanche à Chanaz",
        "avantpays",
        "Départ du marché de Chambéry. On file vers le canal pour visiter le moulin et se retrouver au ponton.",
    ),
    (
        "La baignade des Bauges",
        "traversee annecy",
        "Un départ matinal, le massif des Bauges puis la rive orientale. Serviette et maillot dans les valises !",
    ),
    (
        "Les balcons de la Chartreuse",
        "porte granier",
        "Montée depuis Grenoble. Le groupe de tête attend au col de Porte et le second mène le retour vers Chambéry.",
    ),
    (
        "Des Aravis à la vallée de l’Arve",
        "aravis chalets colombiere prealpes",
        "Grande journée de cols. Plein fait au départ, déjeuner à Cluses et petite pause à Thônes sur le retour.",
    ),
    (
        "Les lacets du Cormet",
        "roselend vanoise",
        "Depuis Albertville, montée par le Beaufortain. On se retrouve à Bourg-Saint-Maurice avant la traversée de la Vanoise.",
    ),
    (
        "Le réveil du Revard",
        "bourget revard",
        "Le lac au petit matin puis les belvédères du Revard. On partage les clichés au retour à Chambéry.",
    ),
    (
        "La vallée de l’Arly",
        "annecy arly chalets montblanc",
        "Déjeuner près de Flumet. Deux arrêts sont prévus dans les vallées avant l’arrivée à Albertville.",
    ),
    (
        "La terrasse du Lautaret",
        "grave",
        "Pause au pied de la Meije, déjeuner au col et fin de journée dans la vallée de la Clarée.",
    ),
    (
        "À l’ombre des gorges",
        "bourne vercors",
        "Les gorges de la Bourne à rythme souple. Le pique-nique est prévu à Villard-de-Lans avec le groupe de Grenoble.",
    ),
]


def at(day, hour=9, minute=0):
    return datetime.combine(day, time(hour, minute), PARIS).astimezone(UTC)


def programme(routes, now):
    today = now.astimezone(PARIS).date()
    # Reserve dates before choosing the training rides, including overnight stays.
    calendar, occupied = [], set()

    def add(
        slug,
        day,
        title,
        legs,
        text,
        count,
        *,
        owner=7,
        status=2,
        people=None,
        joined=True,
        pax=0,
        hour=9,
        minute=0,
        days=1,
        full=False,
        cost=1900,
        current=1,
    ):
        ids = legs.split()
        if day.month in (11, 12, 1, 2, 3, 4):
            ids = ["lac" if key == "annecy" else key for key in ids]
        origin, destination = routes[ids[0]], routes[ids[-1]]
        duration = sum(routes[k]["seconds"] for k in ids)
        begin = at(day, hour, minute)
        finish = max(
            begin + timedelta(seconds=int(duration * 1.16 + 2700 + 1200 * len(ids))),
            at(day + DAY * (days - 1), 17 if days > 1 else hour + 2, 30),
        )
        if slug in ("galibier", "sommet", "grave", "alpages"):
            finish = max(finish, at(day, 16))
        occupied.update(day + DAY * n for n in range(days))
        rng = Random(slug)
        if people is None:
            people = [owner] + ([0] if joined and owner else [])
            people += rng.sample([u for u in range(1, len(MEMBERS)) if u not in people], count - len(people))
        pairs = {people[-1 - i]: people[2 + i] for i in range(pax)}
        created = min(begin - DAY * rng.randint(18, 38), now - DAY * rng.randint(7, 17))
        joins = {u: created + timedelta(minutes=i * rng.randint(43, 320)) for i, u in enumerate(people)}
        if not (
            len(people) == len(set(people)) == count
            and owner in people
            and max(joins.values()) < min(now, begin)
        ):
            raise ValueError(f"Inscriptions incohérentes pour {slug}")
        calendar.append(
            dict(
                slug=slug,
                title=title,
                description=text,
                routes=ids,
                city=origin["city"],
                end_city=destination["end_city"],
                km=sum(routes[r]["stats"]["total_distance"] for r in ids) / 1000,
                begin=begin,
                finish=finish,
                created=created,
                owner=owner,
                status=status,
                members=people,
                pax=pairs,
                joins=joins,
                budget=cost * count,
                limit=count if full else count + max(2, count // 3),
                current=current,
            )
        )

    # Permanent memories, all recorded during plausible opening periods.
    year = today.year if today >= date(today.year, 9, 15) else today.year - 1
    add(
        "galibier",
        date(year, 7, 17),
        "La route du Galibier",
        "galibier",
        "Le col par le versant du Lautaret. Tout le monde se retrouve à La Grave pour le café. Lou s’occupe de la photo au sommet, puis descente vers Valloire.",
        6,
        people=[7, 0, 1, 2, 3, 4],
        status=4,
        hour=9,
        minute=30,
        cost=3700,
    )
    add(
        "vercors",
        date(year, 8, 22),
        "Les quatre balcons du Vercors",
        "bourne vercors porte granier",
        "Pont-en-Royans, Villard-de-Lans, puis les hauteurs de Grenoble. Déjeuner sur la terrasse et deuxième départ vers la Chartreuse.",
        12,
        owner=3,
        status=4,
        pax=1,
        cost=3200,
        current=4,
    )
    add(
        "lights",
        today - 2 * DAY,
        "Les quais au crépuscule",
        "quais lumieres",
        "La lumière rasante du lac, puis les petites rues de Chambéry. On termine à Saint-Alban autour d’un chocolat chaud.",
        11,
        owner=4,
        status=4,
        pax=1,
        hour=15,
        minute=30,
        current=2,
        cost=1400,
    )
    # A two-day gathering stays available overnight without inventing a live GPS feed.
    add(
        "live",
        today - DAY,
        "Deux jours sur la Corniche d’Or",
        "esterel adrets",
        "Week-end sur la côte. Première étape de Saint-Raphaël à Mandelieu, nuit au port. Deuxième briefing à 9 h 30 pour le retour par les Adrets.",
        14,
        days=2,
        owner=0,
        people=[0, 7, 1, 2, 3, 4, 5, 6, 8, 12, 14, 16, 20, 24],
        pax=2,
        hour=13,
        current=2,
        cost=8400,
    )
    if calendar[-1]["finish"] <= now + timedelta(hours=1):
        calendar[-1]["finish"] = at(today + DAY, 10)
        occupied.add(today + DAY)
    add(
        "cafe",
        today + DAY,
        "Le café des nouveaux",
        "bourget quais",
        "Plein fait et casque en main devant le local. Les habitués accompagnent les nouveaux par binômes. Pause café à Tresserve.",
        8,
        owner=4,
        pax=1,
        hour=11,
        minute=30,
        cost=900,
    )
    add(
        "queue",
        today + 3 * DAY,
        "Le relais des vignes",
        "vignes bauges",
        "La terrasse est réservée pour huit. Une place en duo est prévue. Utilisez la liste d’attente en cas de désistement.",
        8,
        owner=0,
        pax=1,
        full=True,
        cost=2500,
    )
    add(
        "full",
        today + 5 * DAY,
        "Une table sur le canal",
        "avantpays",
        "Une petite tablée au bord du canal à Chanaz. Départ devant le local du club et pause à mi-chemin.",
        10,
        owner=2,
        joined=False,
        pax=1,
        full=True,
        cost=2300,
    )
    add(
        "duo",
        today + 7 * DAY,
        "Le lac à deux",
        "lac duingt",
        "Pilotes et passagers, signalez les selles libres dans le groupe. Premier arrêt photo au bout du lac.",
        14,
        owner=1,
        pax=3,
        cost=2600,
    )
    add(
        "vote",
        today + 14 * DAY,
        "Rives du lac du Bourget",
        "bourget chautagne",
        "Le lac a remporté le vote du club. Déjeuner à Chanaz et visite du moulin en deux groupes.",
        9,
        owner=0,
        pax=1,
        cost=2100,
    )
    add(
        "draft",
        today + 19 * DAY,
        "Atelier roadbook et orientation",
        "avantpays",
        "Brouillon du bureau. Valider le café de départ, la pause à mi-parcours et le point de regroupement.",
        1,
        owner=0,
        status=1,
        cost=0,
    )
    add(
        "rain",
        today + 10 * DAY,
        "Initiation au duo",
        "lumieres",
        "Séance reportée, le formateur est indisponible. Rendez-vous à la prochaine permanence de l’atelier.",
        5,
        owner=0,
        status=3,
        cost=0,
    )
    summer = today.year if today + 35 * DAY < date(today.year, 7, 2) else today.year + 1
    add(
        "trip",
        date(summer, 7, 2),
        "Les trois vallées en itinérance",
        "traversee annecy duingt aravis chalets colombiere prealpes",
        "Trois jours, deux nuits et sept étapes. Consultez la répartition des chambres et le carnet des réservations avant le départ.",
        10,
        owner=0,
        days=3,
        cost=22160,
        hour=8,
        people=[0, 7, 1, 2, 3, 4, 5, 6, 8, 12],
    )
    for i, (tag, title, route, size) in enumerate(
        [
            ("sommet", "La route du Galibier", "galibier", 6),
            ("grave", "La Meije par La Grave", "grave", 8),
            ("alpages", "Les alpages de Valloire", "alpages", 12),
        ]
    ):
        add(
            tag,
            date(summer, 7, 17 + i * 7),
            title,
            route,
            [
                "Nouvelle édition du rendez-vous de juillet. Deux pauses, au pied de la Meije puis au Lautaret. Vérifier l’ouverture du col avant de partir.",
                "Traversée de l’Oisans, arrêt au belvédère de La Grave et déjeuner au Lautaret. Arrivée à Névache.",
                "Par le Galibier puis le Télégraphe, on rejoint les alpages au-dessus de la Maurienne. Prévoir une couche chaude.",
            ][i],
            size,
            owner=7,
            hour=9,
            minute=30,
            cost=3800,
        )
    recent = set()
    for i in range(34):
        day = today - DAY * (6 + 7 * i if i < 15 else 115 + 23 * (i - 15))
        day -= DAY * ((day.weekday() - 5) % 7)
        if any(abs((day - d).days) < 3 for d in occupied):
            continue
        options = (
            range(16)
            if day.month in (7, 8, 9)
            else ([0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 12, 15] if day.month in (5, 6, 10) else [1, 2, 3, 5, 6, 7])
        )
        choices = [n for n in options if n not in recent]
        if not choices:
            recent.clear()
            choices = list(options)
        index = Random(i + 11).choice(choices)
        recent.add(index)
        title, legs, desc = RIDES[index]
        # Distinguish subsequent editions within the same year.
        if any(e["title"] == title for e in calendar):
            title += " · " + day.strftime("%m/%Y")
        add(
            f"ride{i}",
            day,
            title,
            legs,
            desc,
            6 + (7 * i) % 11,
            status=4,
            owner=[7, 4, 2, 0, 8, 15][i % 6],
            pax=i % 2,
            joined=i % 4 != 0,
            cost=1200 + 300 * (i % 9),
            current=len(legs.split()),
        )
    for i, index in enumerate([2, 6, 1, 7, 5, 3]):
        title, legs, text = RIDES[index]
        day = today + DAY * (8 + 8 * i)
        if any(abs((day - d).days) < 2 for d in occupied):
            continue
        add(f"open{i}", day, title, legs, text, 5 + i, owner=[8, 7, 12][i % 3], joined=False, cost=1600)
    return sorted(calendar, key=lambda e: e["begin"])
