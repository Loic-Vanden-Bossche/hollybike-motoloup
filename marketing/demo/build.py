"""Generate a portable, synthetic campaign, without an account, database or network."""

import argparse
import base64
import hashlib
import json
import re
from collections import Counter
from datetime import datetime, timedelta
from pathlib import Path

if __package__:
    from . import extras, guide, identity, tracks
    from .programme import DAY, MEMBERS, PARIS, ROLES, UTC, programme
else:
    import extras
    import guide
    import identity
    import tracks
    from programme import DAY, MEMBERS, PARIS, ROLES, UTC, programme

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / "output" / "club"


def encode(value):
    if isinstance(value, datetime):
        return value.astimezone(UTC).isoformat(timespec="milliseconds")
    if isinstance(value, bytes):
        return {"$binary": base64.b64encode(value).decode()}
    raise TypeError(type(value).__name__)


def packed(value):
    return json.dumps(
        value, ensure_ascii=False, default=encode, separators=(",", ":"), allow_nan=False
    ).encode()


class Campaign:
    def __init__(self, folder, now, media):
        self.folder, self.now, self.media = folder, now, media
        self.prefix = "galibier-" + now.strftime("%Y%m%d-%H%M%S")
        self.rows, self.files, self.positions, self.previews = [], {}, {}, {}
        self.photographs = {}
        self.brand = media["brand"].copy()
        self.brand["images"] = {
            slot: self.photo(path, media["assets"][path], media["clubShots"][slot])
            if slot in media["clubShots"]
            else self.file(path, media["assets"][path])
            for slot, path in self.brand["images"].items()
        }
        self.logo = self.file("club/logo.png", media["logo"])

    @staticmethod
    def ref(tag):
        return {"$ref": tag}

    @staticmethod
    def concat(*values):
        return {"$concat": list(values)}

    def file(self, path, data):
        if not re.fullmatch(r"[a-zA-Z0-9._/-]+", path) or ".." in path or not data:
            raise ValueError(f"Invalid campaign file {path}")
        key = self.prefix + "/" + path
        digest = hashlib.sha256(data).hexdigest()
        if key in self.files and self.files[key] != digest:
            raise ValueError(f"Duplicate campaign file {path}")
        f = self.folder / "media" / key
        f.parent.mkdir(parents=True, exist_ok=True)
        f.write_bytes(data)
        self.files[key] = digest
        return key

    def photo(self, path, data, source):
        key = self.file("photos/" + path, data)
        self.photographs[key] = source
        return key

    def add(self, table, values, tag=None):
        self.rows.append([table, values, tag])
        return self.ref(tag) if tag else None

    def position(self, xyz, city, county, created, name=None):
        lon, lat, height = xyz[:3]
        key = (lat, lon)
        if key not in self.positions:
            self.positions[key] = self.add(
                "positions",
                dict(
                    latitude=lat,
                    longitude=lon,
                    altitude=height,
                    place_type="locality",
                    place_name=name or city,
                    city_name=city,
                    country_name="France",
                    county_name=county,
                    state_name="Provence-Alpes-Côte d’Azur"
                    if county in ("Alpes-Maritimes", "Var", "Hautes-Alpes", "Alpes-de-Haute-Provence")
                    else "Auvergne-Rhône-Alpes",
                    create_date_time=created,
                ),
                "pos" + str(len(self.positions)),
            )
        return self.positions[key]


def riders(db):
    for i, name in enumerate(MEMBERS[1:], 1):
        db.add(
            "users",
            dict(
                email=f"pilote-{i:02}@galibier.example.invalid",
                username=name,
                association=db.ref("club"),
                role=ROLES.get(i),
                status=1,
                scope=1,
                last_login=db.now - timedelta(minutes=43 * i * i),
                profile_picture=db.photo(
                    f"portraits/{i}.jpg", db.media["avatars"][i], db.media["portraits"][i]
                ),
            ),
            f"u{i}",
        )


def departure(routes, event, slug):
    """Start each roadbook after the preceding legs of that day only."""
    legs = event["routes"]
    start = event["begin"]
    if event["slug"] in ("trip", "live"):
        for day, (_, steps, *_) in enumerate(extras.trip_groups(event)):
            if legs.index(slug) + 1 in steps:
                legs = [legs[n - 1] for n in steps]
                if day:
                    start = extras.paris_at(start.astimezone(PARIS).date() + day * DAY, 9)
                break
    offset = sum(routes[s]["seconds"] + 1200 for s in legs[: legs.index(slug)])
    return start + timedelta(seconds=offset)


MAPS = Path(__file__).with_name("data") / "maps"


def map_pair(slug, geometry, catalog):
    """Use only the original JourneyPreview PNGs for this exact route, regardless of departure date."""
    expected = catalog.get(slug)
    shape = json.dumps(geometry, sort_keys=True, separators=(",", ":"), allow_nan=False).encode()
    if not expected or hashlib.sha256(shape).hexdigest() != expected["geometry"]:
        raise ValueError(f"Cartes à régénérer pour le tracé {slug}")
    pair = {}
    for theme, suffix in (("dark", ""), ("light", "-light")):
        filename = slug + suffix + ".png"
        image = (MAPS / filename).read_bytes()
        if hashlib.sha256(image).hexdigest() != expected[theme]:
            raise ValueError(f"Carte modifiée ou incorrecte : {filename}")
        pair[filename] = image
    return pair


def library(db, routes, events):
    catalog = json.loads((MAPS / "index.json").read_text())
    for i, (slug, r) in enumerate(routes.items()):
        uses = [e for e in events if slug in e["routes"]]
        first = min((e["created"] for e in uses), default=db.now - 40 * DAY) - DAY
        planned = next((e for e in uses if e["begin"] > db.now and e["status"] == 2), None)
        if planned:
            itinerary = r["file"]["properties"]["roadbook"]["doc"]
            itinerary["start"] = extras.millis(departure(routes, planned, slug))
        start = db.position(r["coords"][0], r["city"], r["county"], first)
        end = db.position(r["coords"][-1], r["end_city"], r["end_county"], first)
        tag = "route-" + slug
        pair = map_pair(slug, r["file"]["geometry"], catalog)
        db.previews[tag] = [db.file("previews/" + name, image) for name, image in pair.items()]
        db.add(
            "journeys",
            dict(
                name=r["name"],
                created_at=first,
                association=db.ref("club"),
                creator=db.ref("u" + str([0, 7, 2, 4, 0, 8][i % 6])),
                start=start,
                end=end,
                destination=end,
                file=db.file("roadbooks/" + slug + ".geojson", packed(r["file"])),
                **r["stats"],
            ),
            tag,
        )


def groups(db, e):
    slug, members, pax = e["slug"], e["members"], e["pax"]
    live = slug == "live"
    drivers = [u for u in members if u not in pax]
    bands = min(3, max(1, len(drivers) // 4))
    for n, u in enumerate(members):
        tag = f"p{slug}.{u}"
        film = e["status"] == 4 and u not in (27, 33)
        db.add(
            "event_participations",
            dict(
                user=db.ref(f"u{u}"),
                event=db.ref(slug),
                role=2 if u in (0, e["owner"]) else 1,
                is_joined=True,
                joined_date_time=e["joins"][u],
                is_images_public=u != 33,
                film_photos=film,
                film_track=film and u not in (14, 20),
                film_credit=film and u != 14,
            ),
            tag,
        )
        if e["status"] in (1, 3):
            continue
        lead = pax.get(u, u)
        band = drivers.index(lead) % bands
        team = drivers[band::bands]
        duty = "lead" if u == team[0] else "sweep" if u == team[-1] else "rider"
        signal = {1: "pause", 3: "ok", 5: "fuel", 7: "meet"}.get(u) if live else None
        late = live and u == 8
        ride = dict(
            participation=db.ref(tag),
            pace=["easy", "steady", "brisk"][band],
            duty=duty,
            pilot=db.ref(f"p{slug}.{lead}") if lead != u else None,
            attendance="late"
            if late
            else "here"
            if live and u not in (0, 16) or e["status"] == 4
            else "pending",
            arrival=extras.millis(db.now + timedelta(minutes=18)) if late else None,
            signal=signal,
            reported=extras.millis(db.now) - 13000 * u if signal else None,
            seat_open=slug in ("cafe", "duo", "vote", "live")
            and u not in pax
            and u not in pax.values()
            and u != 0
            and duty == "rider"
            and n % 2 == 1,
        )
        db.add("event_ride_members", ride)
        if live and lead == u and u != 0:
            fuel, full = extras.fuel(u)
            db.add(
                "fuel_range_shares",
                dict(
                    participation=db.ref(tag),
                    step=db.ref(f"s{slug}.2"),
                    reach_m=min(full, 16300 if u == 5 else 64000 + (u * 19000) % 180000),
                    full_m=full,
                    fuel=fuel,
                    shared_at=db.now - timedelta(minutes=n + 1),
                ),
            )
    if slug in ("queue", "full"):
        waiting = [u for u in range(1, len(MEMBERS)) if u not in members]
        for j, u in enumerate(waiting[: 4 if slug == "queue" else 2]):
            db.add("event_waitlist", dict(event=db.ref(slug), member=db.ref(f"u{u}"), priority=j == 1))


def outing(db, routes, e):
    slug, legs, count = e["slug"], e["routes"], e["limit"]
    changed = min(db.now - timedelta(hours=2), e["finish"])
    published = e["status"] != 1
    description = e["description"] + "\n\nHollyBike · Sortie fictive pour la démonstration."
    db.add(
        "events",
        dict(
            name=e["title"],
            association=db.ref("club"),
            owner=db.ref(f"u{e['owner']}"),
            description=description,
            image=db.photo("covers/" + slug + ".jpg", db.media["covers"][slug], db.media["scenes"][slug][0]),
            status=e["status"],
            start_date_time=e["begin"],
            end_date_time=e["finish"],
            create_date_time=e["created"],
            update_date_time=changed,
            budget=e["budget"] or None,
            people_limit=count if published else None,
            bike_limit=count - len(e["pax"]) if published else None,
            offer_minutes=60,
        ),
        slug,
    )
    for i, r in enumerate(legs, 1):
        db.add(
            "event_journey_steps",
            dict(
                event=db.ref(slug),
                journey=db.ref("route-" + r),
                position=i,
                name=routes[r]["name"],
                pause_minutes=routes[r]["pauses"],
                is_current=i == e["current"],
                create_date_time=e["created"],
                update_date_time=changed,
            ),
            f"s{slug}.{i}",
        )
    groups(db, e)


def album(db, e, r, i, series):
    slug = e["slug"]
    _, first, second = db.media["scenes"][slug]
    photos = [(first, 0.07, None)]
    if slug == "galibier":
        photos += [
            ("1641431", 0.18, None),
            ("studio-grave", 0.44, 28750),
            ("studio-galibier", 0.7, 45100),
            ("studio-alpages", 0.76, 49700),
            ("660299", 0.93, None),
        ]
    elif r["slug"] == "grave":
        photos.append((second, 0.32, 28750))
    elif i == 1:
        portraits = [u for u in series if 1 <= u <= 6]
        if portraits:
            photos.append((second, 0.92, None))
    elif i == len(e["routes"]):
        photos = []
    else:
        return
    if slug == "lights" and i == 1:
        photos.append((first, 0.07, None))
    for n, (name, frac, meters) in enumerate(photos):
        authors = [u for u in series if u not in (27, 33, 14)]
        duplicate = slug == "lights" and n == len(photos) - 1
        u = 0 if 0 in authors and (n == 0 or meters == 45100) else authors[(i + n) % len(authors)]
        if duplicate:
            u = next(x for x in authors if x != 0)
        f = series[u]
        props = f["properties"]
        distances = props["cumulativeDistanceM"]
        candidates = [k for k, s in enumerate(props["speed"]) if s == 0] if meters else range(len(distances))
        k = min(candidates, key=lambda j: abs(distances[j] - (meters or distances[-1] * frac)))
        taken = datetime.fromisoformat(props["coordTimes"][k].replace("Z", "+00:00"))
        city, county = (r["city"], r["county"]) if frac < 0.5 else (r["end_city"], r["end_county"])
        if meters == 28750:
            city, county = "La Grave", "Hautes-Alpes"
        elif meters in (45100, 49700):
            city, county = "Valloire", "Savoie"
        pos = db.position(
            f["geometry"]["coordinates"][k],
            city,
            county,
            taken,
            {28750: "La Grave", 45100: "Col du Galibier", 49700: "Versant de Valloire"}.get(
                meters, r["name"]
            ),
        )
        data, w, h = db.media["photos"][name]
        photo = db.add(
            "event_images",
            dict(
                owner=db.ref(f"u{u}"),
                event=db.ref(slug),
                position=pos,
                path=db.photo(f"albums/{slug}-{i}-{n}.jpg", data, name),
                size=len(data),
                width=w,
                height=h,
                taken_date_time=taken,
                upload_date_time=min(taken + timedelta(minutes=30), db.now),
            ),
            "photo-doublon" if duplicate else None,
        )
        if duplicate:
            reporter = next(a for a in authors if a not in (0, u))
            db.add(
                "moderation_reports",
                dict(
                    association=db.ref("club"),
                    reporter=db.ref(f"u{reporter}"),
                    kind="photo",
                    target=photo,
                    reason="other",
                    created_at=db.now - timedelta(hours=8),
                ),
            )


def logbook(db, routes, e):
    slug = e["slug"]
    if e["status"] != 4 and slug != "live":
        return
    legs = e["routes"][:1] if slug == "live" else e["routes"]
    drivers = [u for u in e["members"] if u not in e["pax"]]
    riders = drivers[:8]
    offset = 300
    for i, leg in enumerate(legs, 1):
        r = routes[leg]
        series = {}
        for n, u in enumerate(riders):
            start = e["begin"] + timedelta(seconds=offset + 7 * n)
            duration = round(r["seconds"] * (1 + ((u * 7 + i * 13) % 11 - 5) / 100))
            result = tracks.recording(r, start, u, duration)
            finish = start + timedelta(seconds=duration)
            if finish > min(e["finish"], db.now):
                raise ValueError("Track ends outside " + slug)
            alias = f"r{slug}.{i}.{u}"
            bike = f"b{u}"
            if u == 0:
                if db.now - e["begin"] > 365 * DAY:
                    bike = "archive"
                elif slug == "vercors" or leg in ("vignes", "quais", "lumieres"):
                    bike = "spare"
            outline = dict(result["outline"], id=db.ref(alias))
            db.add(
                "users_journeys",
                dict(
                    journey=db.file(f"tracks/{slug}-{i}-{u}.geojson", packed(result["file"])),
                    user=db.ref(f"u{u}"),
                    event=db.ref(slug),
                    event_journey_step=db.ref(f"s{slug}.{i}"),
                    name=r["name"],
                    created_at=finish,
                    rider_bike=db.ref(bike),
                    rider_outline=outline,
                    road_profile=result["profile"],
                    **result["stats"],
                ),
                alias,
            )
            db.add(
                "event_participation_step_journeys",
                dict(
                    event_participation=db.ref(f"p{slug}.{u}"),
                    event_journey_step=db.ref(f"s{slug}.{i}"),
                    journey=db.ref(alias),
                    create_date_time=finish,
                    update_date_time=finish,
                ),
            )
            series[u] = result["file"]
        album(db, e, r, i, series)
        offset += round(r["seconds"] * 1.07) + 1200


def generate(folder, now):
    routes = tracks.routes(start=now)
    events = programme(routes, now)
    db = Campaign(folder, now, identity.render(MEMBERS, events))
    riders(db)
    library(db, routes, events)
    for event in events:
        outing(db, routes, event)
    extras.populate(db, now, MEMBERS, events)
    for event in events:
        logbook(db, routes, event)
    # Only credit the photographs actually attached to each event.
    pictures = {tag: [row["image"]] for table, row, tag in db.rows if table == "events"}
    for table, row, tag in db.rows:
        if table == "event_images":
            pictures[row["event"]["$ref"]].append(row["path"])
    for table, row, tag in db.rows:
        if table == "events":
            credits = [db.media["credits"][db.photographs[key]] for key in pictures[tag]]
            if line := " / ".join(dict.fromkeys(filter(None, credits))):
                row["description"] += "\nPhotos · " + line
    model = dict(
        version=1,
        now=now,
        prefix=db.prefix,
        brand=db.brand,
        logo=db.logo,
        rows=db.rows,
        files=db.files,
        previews=db.previews,
        previewFormat="map-v3",
        photographs=db.photographs,
        sources=db.media["sources"],
    )
    (folder / "campaign.json").write_bytes(packed(model))
    counts = Counter(t for t, _, _ in db.rows)
    mine = [row for table, row, _ in db.rows if table == "users_journeys" and row["user"] == db.ref("u0")]
    summary = dict(
        at=now.isoformat(),
        files=len(db.files),
        records=counts,
        rides=len(mine),
        km=round(sum(r["total_distance"] for r in mine) / 1000, 1),
        agenda=[
            dict(
                date=e["begin"].astimezone(PARIS).isoformat(),
                name=e["title"],
                members=len(e["members"]),
                presenter=0 in e["members"],
                km=round(e["km"], 1),
                slug=e["slug"],
            )
            for e in events
        ],
    )
    (folder / "agenda.json").write_text(json.dumps(summary, ensure_ascii=False, indent=2) + "\n")
    guide.generate(folder)
    print(counts, len(db.files), "media,", len(mine), "recordings for presenter,", summary["km"], "km")


if __name__ == "__main__":
    cli = argparse.ArgumentParser(description=__doc__)
    cli.add_argument("--at", type=datetime.fromisoformat, default=datetime.now(UTC))
    args = cli.parse_args()
    if not args.at.tzinfo:
        cli.error("Include a UTC offset or Z in --at")
    now = args.at.astimezone(UTC).replace(microsecond=0)
    folder = OUT / now.strftime("%Y%m%d-%H%M%S-cartes")
    folder.mkdir(parents=True, exist_ok=False)
    generate(folder, now)
    print(folder)
