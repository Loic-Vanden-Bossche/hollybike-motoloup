"""Campaign-only garage, club, polls, expenses, trip and inbox records.

No SQL or network access. References are resolved by the campaign writer, including
the composite room keys used by TripStore and the frozen split shares.
"""

import base64
import json
import subprocess
from datetime import datetime, time, timedelta, timezone
from pathlib import Path
from zoneinfo import ZoneInfo

PARIS = ZoneInfo("Europe/Paris")
UTC = timezone.utc


def millis(date):
    if date.tzinfo is None:
        raise ValueError("An aware timestamp is required")
    return (date - datetime(1970, 1, 1, tzinfo=UTC)) // timedelta(milliseconds=1)


def paris_at(day, hour, minute=0):
    return datetime.combine(day, time(hour, minute), PARIS).astimezone(UTC)


# Fictional garage readings. Tank and consumption are expressed in decilitres.
BIKES = [
    ("Yamaha", "Tracer 9 GT", 2024, 890, 190, 49, "SP98"),
    ("Honda", "CB 650 R", 2023, 649, 154, 47, "E10"),
    ("Triumph", "Tiger 900 GT", 2024, 888, 200, 52, "SP98"),
    ("Suzuki", "SV 650", 2021, 645, 145, 44, "SP95"),
    ("Kawasaki", "Versys 650", 2022, 649, 210, 46, "SP95"),
    ("BMW", "R 1250 GS", 2020, 1254, 200, 54, "SP98"),
    ("Ducati", "Scrambler Icon", 2022, 803, 135, 53, "SP98"),
    ("Honda", "NT1100", 2023, 1084, 204, 51, "E10"),
    ("Moto Guzzi", "V85 TT", 2024, 853, 230, 49, "SP95"),
    ("Yamaha", "MT-07", 2021, 689, 140, 43, "E10"),
    ("Suzuki", "V-Strom 800DE", 2024, 776, 200, 48, "SP95"),
    ("Royal Enfield", "Himalayan 450", 2024, 452, 170, 36, "SP98"),
    ("Triumph", "Street Triple R", 2023, 765, 150, 51, "SP95"),
    ("KTM", "890 Adventure", 2023, 889, 200, 49, "SP98"),
    ("BMW", "F 900 XR", 2022, 895, 155, 48, "E10"),
    ("Honda", "XL750 Transalp", 2024, 755, 169, 45, "SP95"),
    ("Yamaha", "Ténéré 700", 2023, 689, 160, 46, "SP98"),
    ("Kawasaki", "Z 900 RS", 2022, 948, 170, 54, "SP95"),
    ("Aprilia", "Tuareg 660", 2024, 659, 180, 46, "SP98"),
    ("Triumph", "Bonneville T120", 2021, 1200, 145, 49, "SP95"),
    ("BMW", "R 1250 RT", 2022, 1254, 250, 54, "SP98"),
    ("Suzuki", "GSX-8S", 2024, 776, 140, 45, "E10"),
    ("Honda", "CBR 650 R", 2022, 649, 154, 49, "SP95"),
    ("Yamaha", "XSR 700", 2020, 689, 140, 45, "SP98"),
    ("Ducati", "Multistrada V2", 2023, 937, 200, 57, "SP98"),
    ("Kawasaki", "Ninja 650", 2021, 649, 150, 43, "SP95"),
    ("Honda", "Africa Twin", 2024, 1084, 188, 53, "SP98"),
    ("Triumph", "Trident 660", 2022, 660, 140, 46, "E10"),
    ("KTM", "390 Duke", 2022, 373, 134, 36, "SP98"),
    ("Moto Guzzi", "V7 Stone", 2023, 853, 210, 47, "SP95"),
    ("BMW", "F 750 GS", 2020, 853, 150, 45, "E10"),
    ("Honda", "Rebel 500", 2023, 471, 112, 37, "SP95"),
    ("Yamaha", "MT-09 SP", 2024, 890, 140, 54, "SP98"),
    ("Kawasaki", "Z 650 RS", 2022, 649, 120, 45, "SP95"),
    ("Husqvarna", "Norden 901", 2023, 889, 190, 49, "SP98"),
    ("Suzuki", "V-Strom 650 XT", 2019, 645, 200, 44, "E10"),
    ("Honda", "NC 750 X", 2021, 745, 141, 37, "SP95"),
]
SPARE = ("Royal Enfield", "Interceptor 650", 2021, 648, 137, 42, "SP95")
ARCHIVE = ("Honda", "CB 500 X", 2018, 471, 177, 36, "SP95")


def invoice(bike, day, km, service, cents):
    """Small offline PDF with a visible specimen label, no real business details."""

    def label(x, y, size, text):
        escaped = text.replace("\\", "\\\\").replace("(", "\\(").replace(")", "\\)")
        return f"BT /F1 {size} Tf {x} {y} Td ({escaped}) Tj ET"

    content = "\n".join(
        [
            "0.04 0.08 0.11 rg 0 655 595 187 re f",
            "0.33 0.88 0.76 rg",
            label(44, 785, 16, "HOLLYBIKE     /     CARNET D'ATELIER"),
            "1 1 1 rg",
            label(44, 720, 32, "Entretien moto"),
            label(44, 683, 14, f"{bike}      /      {km:,} km".replace(",", " ")),
            "0.04 0.08 0.11 rg",
            label(44, 593, 14, f"Intervention du {day:%d/%m/%Y}"),
            label(44, 515, 18, service),
            "0.0 0.41 0.37 rg 44 485 500 2 re f",
            label(44, 426, 20, "Total TTC"),
            label(396, 426, 20, f"{cents // 100},{cents % 100:02d} EUR"),
            label(44, 91, 13, "EXEMPLE FICTIF    /    SANS VALEUR COMPTABLE"),
        ]
    ).encode("cp1252")
    pdf = bytearray(b"%PDF-1.4\n")
    offsets = []
    objects = [
        b"<< /Type /Catalog /Pages 2 0 R >>",
        b"<< /Type /Pages /Kids [3 0 R] /Count 1 >>",
        b"<< /Type /Page /Parent 2 0 R /MediaBox [0 0 595 842] /Resources << /Font << /F1 4 0 R >> >> /Contents 5 0 R >>",
        b"<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica /Encoding /WinAnsiEncoding >>",
        f"<< /Length {len(content)} >>\nstream\n".encode() + content + b"\nendstream",
    ]
    for i, body in enumerate(objects, 1):
        offsets.append(len(pdf))
        pdf.extend(f"{i} 0 obj\n".encode() + body + b"\nendobj\n")
    start = len(pdf)
    pdf.extend(b"xref\n0 6\n0000000000 65535 f \n")
    for pos in offsets:
        pdf.extend(f"{pos:010d} 00000 n \n".encode())
    pdf.extend(f"trailer\n<< /Size 6 /Root 1 0 R >>\nstartxref\n{start}\n%%EOF\n".encode())
    return bytes(pdf)


def garage(db, now, member_count, media):
    today = now.astimezone(PARIS).date()
    for i in range(member_count + 2):
        archived, spare = i == member_count + 1, i == member_count
        user = 0 if archived or spare else i
        tag = "archive" if archived else "spare" if spare else f"b{i}"
        brand, model, year, cc, tank, consumption, fuel = (
            ARCHIVE if archived else SPARE if spare else BIKES[i % len(BIKES)]
        )
        km = 42100 if archived else 26830 if spare else 19240 if user == 0 else 5200 + (i * 1817) % 30400
        measured = now - timedelta(days=366) if archived else now
        day = measured.astimezone(PARIS).date()
        rows = [
            ("oil", -161, -2980, "Vidange, filtre à huile et joint de bouchon", 12780 + i * 35),
            ("tires", -63, -1180, "Train de pneus route et équilibrage", 28900 + i * 75),
        ]
        if user == 0:
            rows += [
                ("brakes", -38, -640, "Plaquettes avant et purge du circuit", 13650),
                ("chain", -9, -165, "Entretien de la chaîne au local du club", 980),
            ]
        if not archived:
            rows.append(("service", 32 + i % 17, 20000 if i == 0 else km + 1800, "Révision au garage", None))
            if user == 0:
                rows += [
                    ("insurance", 108, None, "Renouveler le contrat et vérifier les garanties", None),
                    ("inspection", 179, None, "Rendez-vous au centre de contrôle", None),
                    ("chain", None, km + 85, "Prochaine vérification de la chaîne", None),
                ]
        db.add(
            "rider_bikes",
            dict(
                owner=db.ref(f"u{user}"),
                brand=brand,
                model=model,
                model_year=year,
                engine_cc=cc,
                tank_dl=tank,
                consumption_dl=consumption,
                fuel=fuel,
                active=not (archived or spare),
                archived=archived,
                odometer_km=km,
                odometer_at=measured,
                maintenance_revision=len(rows) + 1,
                photo=media.get(tag),
            ),
            tag,
        )
        for kind, delta, reading, note, cents in rows:
            done = cents is not None
            date = (day if done else today) + timedelta(days=delta) if delta is not None else None
            doc = (
                invoice(f"{brand} {model}", date, reading, note, cents) if kind in ("oil", "tires") else None
            )
            entry = dict(
                kind=kind,
                done=done,
                note=note,
                cents=cents,
                km=reading,
                date=date.isoformat() if date else None,
            )
            db.add(
                "rider_maintenance",
                dict(bike=db.ref(tag), entry=entry, invoice=doc, invoice_type="pdf" if doc else None),
            )


def fuel(u: int) -> tuple[str, int]:
    *_, tank, consumption, grade = BIKES[u % len(BIKES)]
    return grade, round(100_000 * tank / consumption)


# Club meeting points and fictional discussions. Coordinates indicate the area,
# never a private address or a guarantee of opening times, fuel or parking.
PLACES = [
    (
        "club",
        "HollyBike · Chambéry",
        5.9183,
        45.5705,
        "Notre point de ralliement pour les départs en Savoie.",
        "Je passe chercher les gilets des serre-files avant le briefing.",
        "Les cartes papier sont rangées avec le matériel du club.",
    ),
    (
        "club",
        "Relais de la Maurienne",
        6.3441,
        45.2750,
        "Rendez-vous des équipages qui rejoignent le groupe en vallée.",
        "Je garde une place à table pour le groupe de Chambéry.",
        "On a testé la projection des films souvenirs ici, à refaire !",
    ),
    (
        "view",
        "Belvédère du Galibier",
        6.4076,
        45.0640,
        "Point photo de la montée depuis le Lautaret.",
        "Le panorama sur les Écrins valait bien les dix minutes de pause.",
        "Ma photo préférée de la traversée. On distingue tout le dernier lacet.",
    ),
    (
        "food",
        "La Grave · pause en terrasse",
        6.3050,
        45.0454,
        "Notre halte à mi-parcours face à la Meije.",
        "On a pris le temps de faire la photo de groupe avant les cafés.",
        "Rendez-vous ici pour ceux qui partent du Bourg-d’Oisans.",
    ),
    (
        "picnic",
        "Les alpages de Valloire",
        6.4194,
        45.1120,
        "Panier partagé sur la descente de la route des Grandes Alpes.",
        "Le Beaufort a eu plus de succès que mes barres de céréales.",
        "Je reprends la grande nappe pour la prochaine sortie.",
    ),
    (
        "parking",
        "Le Bourget-du-Lac · plage",
        5.8625,
        45.6524,
        "Départ des petites boucles de l’Avant-Pays savoyard.",
        "Deux groupes au départ, on s’est retrouvés au belvédère.",
        "Le briefing du matin a pris une dizaine de minutes.",
    ),
    (
        "view",
        "Col du Lautaret",
        6.4048,
        45.0358,
        "Pause panoramique entre les vallées de la Romanche et de la Guisane.",
        "Les nuages se sont levés juste au moment de la photo.",
        "Une belle idée pour la couverture du prochain album.",
    ),
    (
        "road",
        "Lacets du Télégraphe",
        6.4449,
        45.2023,
        "Une des montées préférées du groupe de Maurienne.",
        "J’ai ajouté la relecture depuis Saint-Michel dans le carnet.",
        "Le groupe tranquille a choisi une pause plus longue au col.",
    ),
    (
        "stay",
        "Étape du soir · Annecy",
        6.1267,
        45.8994,
        "Quartier prévu pour la première nuit de la traversée.",
        "On a fait les chambres par binômes à la dernière réunion.",
        "Je m’occupe de la répartition des bagages.",
    ),
    (
        "stay",
        "Bivouac du club · Cluses",
        6.5783,
        46.0613,
        "Point de rencontre de la seconde soirée du voyage.",
        "Je prépare la sélection de photos pour le dîner.",
        "Le carnet des étapes est prêt pour le lendemain.",
    ),
    (
        "picnic",
        "Bout du lac · Doussard",
        6.2186,
        45.7961,
        "Pause du premier jour entre les deux rives du lac d’Annecy.",
        "Les sandwichs commandés ensemble étaient une bonne idée.",
        "On remet ça au retour des beaux jours ?",
    ),
    (
        "workshop",
        "Atelier participatif · La Ravoire",
        5.9616,
        45.5559,
        "Rendez-vous de démonstration pour les matinées mécaniques.",
        "Je rapporte les fiches de suivi de nos motos.",
        "Le prochain thème sera la préparation des bagages.",
    ),
    (
        "fuel",
        "Albertville · regroupement carburant",
        6.3922,
        45.6615,
        "Secteur de pause. Vérifiez la station et ses disponibilités dans Pause essence.",
        "On a comparé les autonomies avant de repartir vers le Beaufortain.",
        "Bon point de regroupement pour les deux départs.",
    ),
    (
        "food",
        "Marché de Thônes",
        6.3249,
        45.8817,
        "Arrêt gourmand de la dernière étape des Aravis.",
        "La tomme est arrivée entière à Chambéry !",
        "On prévoit une sacoche vide la prochaine fois.",
    ),
    (
        "view",
        "Col du Granier",
        5.9161,
        45.4651,
        "Panorama sur le bassin de Chambéry et les Belledonnes.",
        "Très belle lumière au retour de Chartreuse.",
        "J’ai retrouvé ce point dans mes cols repérés.",
    ),
    (
        "road",
        "Les gorges de l’Arly",
        6.5164,
        45.8140,
        "Secteur de liaison entre le Val d’Arly et la Tarentaise.",
        "Je propose de prolonger la boucle jusqu’à Flumet.",
        "J’ai ajouté un arrêt photo dans le roadbook du week-end.",
    ),
    (
        "parking",
        "Esplanade du lac · Aix-les-Bains",
        5.8893,
        45.6948,
        "Point de regroupement du vendredi soir.",
        "On a accueilli les nouveaux ici avant la balade.",
        "Je prendrai les chasubles pour les deux groupes.",
    ),
    (
        "food",
        "Place de l’Église · Beaufort",
        6.5730,
        45.7175,
        "Halte du dimanche côté Beaufortain.",
        "Déjeuner à douze après la grimpée, très bon souvenir.",
        "Je ramène le dernier tirage des photos la prochaine fois.",
    ),
]


def places(db, now, member_count, media):
    for i, (category, name, lon, lat, note, first, second) in enumerate(PLACES):
        tag = f"place-{i}"
        verified = i % 4 != 3
        official = category == "club"
        author = 0 if official else (i * 3) % member_count
        db.add(
            "club_places",
            dict(
                association=db.ref("club"),
                author=db.ref(f"u{author}"),
                category=category,
                name=name,
                lon=lon,
                lat=lat,
                note=note,
                revision=2 if verified else 1,
                verified_at=now - timedelta(days=5 + i) if verified else None,
                verifier=db.ref("u0") if verified else None,
                address=("Chambéry · secteur des Halles" if i == 0 else "Saint-Jean-de-Maurienne · centre")
                if official
                else "",
                hours=("Jeudi, de 19 h à 21 h" if i == 0 else "Sur rendez-vous avec le groupe")
                if official
                else "",
                is_primary=i == 0,
            ),
            tag,
        )
        for j, comment in enumerate((first, second)):
            photo = media.get(tag) if j == 0 else None
            if photo and i in (2, 3, 4):
                source = ("galibier", "grave", "alpages")[i - 2]
                credit = db.media["photos"][source][3]
                if credit:
                    comment += "\n" + credit
            db.add(
                "club_place_posts",
                dict(
                    place=db.ref(tag),
                    author=db.ref(f"u{(i * 3 + j + 1) % member_count}"),
                    created=now - timedelta(days=2 * i + 8 - 7 * j, minutes=5 * i),
                    comment=comment,
                    photo=photo,
                    is_cover=bool(photo and official),
                ),
            )


def trip_groups(event):
    first = event["begin"].astimezone(PARIS).date()
    span = (event["finish"].astimezone(PARIS).date() - first).days + 1
    slug = event["slug"]
    if slug == "trip":
        groups = [
            ("Des Bauges aux rives d’Annecy", [1, 2, 3], "Pique-nique au bout du lac", "Annecy", "Lac", 2),
            ("Le Val d’Arly et les Aravis", [4, 5], "Table du marché à Flumet", "Cluses", "Arve", 2),
            ("Retour par Thônes", [6, 7], "Déjeuner savoyard à Thônes", None, None, 1),
        ]
    else:
        groups = [("Corniche d’Or", [1], "Goûter à Théoule-sur-Mer", "Mandelieu", "Port", 3)]
        if span == 3:
            groups.append(("Journée au port", [], "Déjeuner sur les quais", "Mandelieu", "Port", 2))
        groups.append(("Retour par les Adrets", [2], "Café du départ", None, None, 1))
    steps = [step for _, routes, *_ in groups for step in routes]
    if steps != list(range(1, len(event["routes"]) + 1)) or len(groups) != span:
        raise ValueError(f"Incorrect itinerary for {slug}")
    return groups


def trip(db, event):
    """Match TripStore's guest identifier: participation id + exact UTC join milliseconds."""
    groups = trip_groups(event)
    slug = event["slug"]
    first = event["begin"].astimezone(PARIS).date()
    guests = [
        db.concat(db.ref(f"p{slug}.{i}"), "-", str(millis(event["joins"][i]))) for i in event["members"]
    ]
    days = []
    total_weight = sum(group[-1] for group in groups)
    for i, (title, steps, meal, town, wing, weight) in enumerate(groups):
        date = first + timedelta(days=i)
        start = event["begin"] if i == 0 else paris_at(date, 9)
        end = event["finish"] if not town else paris_at(date, 19, 30)
        meal_hour = 16 if slug == "live" and not i else 9 if slug == "live" and not town else 12
        budget = (
            event["budget"] * weight // total_weight
            if town
            else event["budget"] - sum(d["budget"] for d in days)
        )
        bookings = [
            dict(
                kind="food",
                name=meal,
                at=millis(paris_at(date, meal_hour, 30)),
                confirmed=i < 2,
                note="Réservation du groupe.",
            )
        ]
        rooms = []
        if town:
            bookings.append(
                dict(
                    kind="stay",
                    name=f"Gîte du club · {town}",
                    confirmed=i == 0,
                    at=millis(paris_at(date, 18)),
                    note="Remise des clés au responsable du groupe.",
                )
            )
            rooms = [
                dict(name=f"{wing} {k // 2 + 1:02d}", guests=guests[k : k + 2])
                for k in range(0, len(guests), 2)
            ]
        if i == 1 and town:
            bookings.append(
                dict(
                    kind="other",
                    name="Projection des photos de la traversée",
                    at=millis(paris_at(date, 19)),
                    confirmed=True,
                )
            )
        days.append(
            dict(
                date=date.isoformat(),
                title=title,
                start=millis(start),
                finish=millis(end),
                offset=int(start.astimezone(PARIS).utcoffset().total_seconds() // 60),
                endOffset=int(end.astimezone(PARIS).utcoffset().total_seconds() // 60),
                steps=[db.ref(f"s{slug}.{n}") for n in steps],
                rooms=rooms,
                bookings=bookings,
                budget=budget,
            )
        )
    db.add("event_trips", dict(event=db.ref(slug), revision=len(days), days=days))


def tally(question, votes):
    """Same ordering as PollQuestion.tally, including passenger and cost tiebreakers."""
    slots, rides = question["slots"], question["rides"]
    scores = []
    for option in range(len(slots) * len(rides)):
        matching = [v for v in votes.values() if option in v["picks"]]
        scores.append(dict(id=option, members=len(matching), guests=sum(v["passenger"] for v in matching)))
    scores.sort(
        key=lambda s: (
            -s["members"] - s["guests"],
            -s["members"],
            rides[s["id"] // len(slots)]["cost"],
            slots[s["id"] % len(slots)]["start"],
            s["id"],
        )
    )
    return dict(responses=len(votes), scores=scores)


def polls(db, now, member_count, vote):
    # Proposals are in local time even across a daylight-saving transition.
    day = now.astimezone(PARIS).date()
    saturday = day + timedelta(days=(5 - day.weekday()) % 7 + 7)

    def slot(index, duration=6):
        begin = paris_at(saturday + timedelta(days=index), 9, 30)
        return dict(start=millis(begin), finish=millis(begin + timedelta(hours=duration)))

    def poll(tag, owner, title, note, slots, rides, closed=False, converted=False, answered=False):
        question = dict(
            title=title,
            note=note,
            slots=slots,
            rides=[dict(destination=dest, level=level, cost=cost) for dest, level, cost in rides],
        )
        votes = {}
        for u in range(0 if answered else 1, min(member_count, 18 + len(slots))):
            limit = (4500, 2200, 3000, 2600, 5800, 3500)[u % 6]
            picks = [
                i
                for i in range(len(slots) * len(rides))
                if rides[i // len(slots)][2] <= limit and (u * 3 + u // 3 + 2 * i) % 7 < 4
            ]
            votes[u] = dict(
                picks=picks, maxCost=limit if picks else None, passenger=bool(picks) and u % 5 == 2
            )
        if converted:
            # Finalization erases individual ballots. The selected score reflects the booked crew.
            pilots = [u for u in vote["members"] if u not in vote["pax"]]
            votes = {
                u: dict(
                    picks=[0] + ([1] if i % 2 else []) + ([2] if i % 3 == 1 else []),
                    passenger=u in vote["pax"].values(),
                )
                for i, u in enumerate(pilots)
            }
        db.add(
            "ride_polls",
            dict(
                association=db.ref("club"),
                author=db.ref(f"u{owner}"),
                question=question,
                last_start=max(s["start"] for s in slots),
                revision=len(votes) + int(closed),
                final_tally=tally(question, votes) if closed else None,
                selected=0 if converted else None,
                event=db.ref("vote") if converted else None,
            ),
            tag,
        )
        if not closed:
            for u, answer in votes.items():
                db.add("ride_poll_answers", dict(poll=db.ref(tag), member=db.ref(f"u{u}"), answer=answer))

    def vote_slot(days):
        def stamp(field):
            return millis(vote[field].astimezone(PARIS) + timedelta(days=days))

        return dict(start=stamp("begin"), finish=stamp("finish"))

    poll(
        "poll-lac",
        vote["owner"],
        vote["title"],
        "Le tour du lac a remporté le vote du club.",
        [vote_slot(0), vote_slot(7)],
        [
            ("Rives du lac du Bourget", "easy", round(vote["budget"] / len(vote["members"]))),
            ("Vignobles de Chignin", "moderate", 2550),
        ],
        closed=True,
        converted=True,
    )
    poll(
        "poll-archives",
        0,
        "Les petites routes de la vallée",
        "On garde ces idées pour une prochaine sortie.",
        [slot(-42), slot(-41)],
        [("Les Échelles", "easy", 1750), ("Pont-de-Beauvoisin", "easy", 2100)],
        closed=True,
    )
    poll(
        "poll-weekend",
        2,
        "Un dimanche entre deux lacs",
        "Précisez les dates où vous pouvez rouler en duo.",
        [slot(22), slot(29)],
        [("Annecy par les rives", "easy", 1950), ("Aiguebelette", "moderate", 2450)],
        answered=True,
    )
    poll(
        "poll-club",
        0,
        "Le grand pique-nique du club",
        "Votez pour le parcours et la date. Repas compris dans l’estimation.",
        [slot(14), slot(15), slot(21)],
        [
            ("Le Bourget-du-Lac", "easy", 1800),
            ("La Combe de Savoie", "easy", 2050),
            ("Avant-pays savoyard", "moderate", 2550),
        ],
    )
    poll(
        "poll-decouverte",
        7,
        "Quel itinéraire pour les nouveaux ?",
        "Un groupe tranquille et un groupe régulier au programme.",
        [slot(0, 4), slot(1, 4), slot(7, 4)],
        [
            ("Port de Chanaz", "easy", 1500),
            ("Chautagne", "moderate", 2350),
            ("Les bords du Rhône", "easy", 2000),
        ],
    )


def inbox(db, now, members, events):
    """Inbox rows only. Never enqueue delivery or change notification preferences."""
    items = []

    def notice(e, kind, creation):
        if creation > now or creation < e["created"]:
            return
        event_id = db.ref(e["slug"])
        info = dict(notification_id=0, id=event_id, name=e["title"])
        reminder = None
        if kind in ("recap", "day", "hour"):
            at = millis(e["finish"] if kind == "recap" else e["begin"])
            info.update(type="RideReminderNotification", kind=kind, at=at)
            reminder = db.concat(kind + "/", event_id, "/", str(at))
        elif kind == "join":
            info["type"] = "AddedToEventNotification"
        else:
            info.update(
                type="NewEventNotification" if kind == "club" else "UpdateEventNotification",
                start=e["begin"].astimezone(UTC).isoformat().replace("+00:00", "Z"),
                owner_id=db.ref(f"u{e['owner']}"),
                owner_name=members[e["owner"]],
            )
        items.append(dict(user=db.ref("u0"), creation=creation, data=info, reminder_key=reminder))

    finished = sorted(
        (e for e in events if e["finish"] < now and 0 in e["members"] and e["status"] in (2, 4, 5)),
        key=lambda e: e["finish"],
    )
    for e in finished[-5:]:
        notice(e, "recap", e["finish"])
    for e in events:
        if e["status"] not in (2, 5) or e["finish"] <= now:
            continue
        if e["owner"] != 0:
            notice(e, "club", e["created"])
        if 0 not in e["members"]:
            continue
        if e["owner"] != 0:
            notice(e, "join", e["joins"][0])
        if e["slug"] == "duo" and e["owner"] != 0:
            notice(e, "changes", max(e["joins"][0], now - timedelta(minutes=55)))
        notice(e, "day", e["begin"] - timedelta(days=1))
        notice(e, "hour", e["begin"] - timedelta(hours=1))

    # No receipt is needed for an in-app notice with no push.
    for i, row in enumerate(sorted(items, key=lambda n: n["creation"])):
        db.add("notifications", dict(**row, seen=i < len(items) - 4))


def allocate(db, people, payer, amount, mode):
    """Same cent rounding as ExpenseSharing.allocate, with stable user ordering."""
    if mode == "budget":
        return None
    ids = sorted(people)
    base, rest = divmod(amount, len(ids))
    amounts = [base + int(i < rest) for i in range(len(ids))]
    if mode == "custom":
        # One extra dessert, one smaller plate. Total and all shares remain positive.
        extra = min(420, amounts[-1] // 3)
        amounts[0] += extra
        amounts[-1] -= extra
    return dict(
        payer=db.ref(f"u{payer}"),
        mode=mode,
        shares=[dict(user=db.ref(f"u{u}"), amount=cents) for u, cents in zip(ids, amounts)],
    )


def expenses(db, events, now):
    # The receipt is rendered from the actual expense. Only public trip titles,
    # amounts and dates are sent to the local image renderer.
    rows, proofs = [], []
    breaks = [
        ("Café de départ", "Boissons chaudes et croissants", 485),
        ("Panier du marché", "Pain de campagne, fromage et fruits", 1120),
        ("Goûter du retour", "Tarte aux myrtilles et jus de pomme", 730),
        ("Pause en terrasse", "Cafés et limonades du groupe", 415),
        ("Petit déjeuner", "Formules du matin", 675),
        ("Pique-nique partagé", "Paniers réservés avant le départ", 1350),
    ]
    tables = [
        ("Déjeuner en terrasse", "Plat du jour et café", 1840),
        ("Table de l’auberge", "Menus du groupe et suppléments", 2430),
        ("Halte à la ferme", "Assiettes de pays et desserts", 2090),
        ("Repas au relais", "Deux services pour les groupes de rythme", 1980),
    ]
    for n, event in enumerate(sorted(events, key=lambda e: e["begin"])):
        slug, people = event["slug"], event["members"]
        if event["status"] in (1, 3) or len(people) < 2 or not event["budget"]:
            continue
        date = event["begin"].astimezone(PARIS).date()
        if slug == "trip":
            # Deposits are the only expenses incurred before the ride.
            paid = min(event["budget"] // 5, 2450 * len(people))
            payment = max([event["created"], *event["joins"].values()]).astimezone(PARIS).date()
            parts = [
                (
                    "Acompte du gîte",
                    "Première nuit à Annecy",
                    paid,
                    "equal",
                    event["owner"],
                    people,
                    paris_at(payment + timedelta(days=1), 17, 15),
                )
            ]
        elif event["begin"] >= now or (0 not in people and n % 3 != 0):
            continue
        else:
            leader = 0 if 0 in people else event["owner"]
            second = next(u for u in people if u != leader)
            title, detail, price = breaks[n % len(breaks)]
            coffee = event["begin"] + timedelta(minutes=19 + (n % 6) * 7)
            if slug == "galibier":
                title, detail, price = "Café de La Grave", "Cafés, jus de pomme et tartines", 590
                coffee = paris_at(date, 10, 34)
            elif slug == "lights":
                title, detail, price = "Goûter des lumières", "Chocolats chauds et brioches", 680
            elif slug == "live":
                title, detail, price = "Pause sur la Corniche", "Goûter à Théoule-sur-Mer", 730
                coffee = paris_at(date, 16, 30)
            per_head = event["budget"] // len(people)
            price = min(price, per_head - 100)
            parts = [(title, detail, price * len(people), "equal", second, people, coffee)]
            if slug == "live":
                parts.append(
                    (
                        "Nuit à Mandelieu",
                        "Chambres doubles au port",
                        5900 * len(people),
                        "custom",
                        leader,
                        people,
                        paris_at(date, 18),
                    )
                )
            elif event["finish"] <= now:
                title, detail, price = tables[n % len(tables)]
                if slug == "galibier":
                    title, detail, price = "Déjeuner à Valloire", "Menus et desserts à partager", 2260
                lunch = min(paris_at(date, 12, 45), event["finish"] - timedelta(minutes=5))
                remainder = event["budget"] - parts[0][2]
                if lunch >= paris_at(date, 12) and remainder >= 1400 * len(people):
                    cost = min(price * len(people), remainder - 295)
                    parts.append((title, detail, cost, "custom", leader, people, lunch))
                    remainder -= cost
                if (n % 3 == 1 or slug == "galibier") and remainder >= 850:
                    parts.append(
                        (
                            "Panier supplémentaire",
                            "Sandwich réservé pour le retour",
                            850,
                            "individual",
                            second,
                            [leader],
                            event["finish"] - timedelta(minutes=2),
                        )
                    )
                    remainder -= 850
                if (n % 4 == 0 or slug == "galibier") and remainder >= 640:
                    parts.append(
                        (
                            "Fournitures du club",
                            "Impression des carnets de route",
                            640,
                            "budget",
                            None,
                            [],
                            event["begin"],
                        )
                    )
        for index, (name, note, amount, mode, payer, guests, paid_at) in enumerate(parts):
            if paid_at > min(now, event["finish"]):
                continue
            row = dict(
                name=name,
                description=note,
                date=paid_at,
                event=db.ref(slug),
                amount=amount,
                split=allocate(db, guests, payer, amount, mode),
            )
            if index == 0 or slug == "galibier":
                proofs.append(
                    (
                        len(rows),
                        dict(
                            name=name,
                            description=note,
                            date=paid_at.astimezone(PARIS).strftime("%d/%m/%Y · %H h %M"),
                            amount=amount,
                            title=event["title"],
                            code=f"HB–{n + 1:03d}–{index + 1:02d}",
                        ),
                    )
                )
            rows.append(row)

    if proofs:
        rendered = subprocess.run(
            ["node", str(Path(__file__).with_name("extras_media.mjs").resolve())],
            cwd=Path(__file__).resolve().parents[2],
            input=json.dumps([item for _, item in proofs]),
            capture_output=True,
            check=True,
            text=True,
        )
        for (i, info), encoded in zip(proofs, json.loads(rendered.stdout), strict=True):
            image = base64.b64decode(encoded, validate=True)
            rows[i]["proof"] = db.file("receipts/" + info["code"].replace("–", "-") + ".jpg", image)
    for row in rows:
        db.add("expenses", row)


def populate(db, now: datetime, members: list[str], events: list[dict]):
    by_slug = {e["slug"]: e for e in events}
    garage(db, now, len(members), db.media["bikes"])
    places(db, now, len(members), db.media["places"])
    polls(db, now, len(members), by_slug["vote"])
    trip(db, by_slug["trip"])
    trip(db, by_slug["live"])
    expenses(db, events, now)
    inbox(db, now, members, events)
    # The invitation demonstrates past usage without admitting a new account.
    db.add(
        "invitations",
        dict(
            association=db.ref("club"),
            creator=db.ref("u0"),
            status=-1,
            role=1,
            creation=now - timedelta(days=93),
            expiration=now - timedelta(days=63),
            uses=6,
            max_uses=6,
            label="Accueil des nouveaux · groupe de Chambéry",
        ),
    )
