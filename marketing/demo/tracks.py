"""Public road geometries, editable itineraries and synthetic GPS for the campaign.

No live service or device is queried. See data/README.md for sources and licences.
"""

import json
import math
from bisect import bisect_left
from datetime import datetime, timedelta, timezone
from functools import lru_cache
from pathlib import Path

HERE = Path(__file__).resolve().parent
STUDIO = HERE.parents[1] / "packages/app/tool/studio/data"

# Distances on the source line, in km. Stops are snapped to *vertices* of that
# line, including the three places where the campaign shows a photo.
OISANS = [
    (13.2, "Lac du Chambon", "via", 0),
    (28.75, "La Grave", "pause", 15),
    (39.7, "Col du Lautaret", "via", 0),
]
GALIBIER = OISANS + [
    (45.1, "Belvédère du Galibier", "view", 10),
    (49.7, "Versant savoyard", "view", 5),
    (63.9, "Valloire · Point carburant", "fuel", 0),
]
STOPS = {
    "galibier": GALIBIER,
    "alpages": GALIBIER
    + [(74.8, "Col du Télégraphe", "view", 10), (96.9, "Saint-Jean-de-Maurienne", "food", 45)],
    "grave": OISANS[:-1]
    + [
        (39.7, "Col du Lautaret", "food", 40),
        (54.5, "Vallée de la Guisane", "view", 10),
        (67.8, "Briançon", "via", 0),
    ],
    "lac": [(12.1, "Talloires · La baie", "view", 10), (14.7, "Angon", "via", 0)],
    "annecy": [(9.3, "Menthon-Saint-Bernard", "via", 0), (22, "Col de la Forclaz", "view", 15)],
    "duingt": [(6.5, "Duingt · Le château sur le lac", "view", 10)],
    "aravis": [(30, "La Clusaz", "pause", 10), (39.9, "Col des Aravis", "view", 15)],
    "chalets": [(12.2, "Megève", "pause", 10)],
    "colombiere": [(19.3, "Col de la Colombière", "view", 15)],
    "roselend": [
        (15.4, "Beaufort", "pause", 10),
        (32, "Le lac de Roselend", "view", 15),
        (42.4, "Cormet de Roselend", "via", 0),
    ],
    "vanoise": [
        (19.7, "Haute Tarentaise", "via", 0),
        (49, "Col de l’Iseran", "view", 15),
        (67, "Bonneval-sur-Arc", "food", 40),
    ],
    "bourne": [(15.6, "Les gorges de la Bourne", "view", 10)],
    "vercors": [(11.5, "Lans-en-Vercors", "pause", 10), (16.8, "Plateau du Vercors", "via", 0)],
    "porte": [(17.2, "Col de Porte", "view", 10)],
    "granier": [(12, "Les Entremonts", "pause", 10), (22.1, "Col du Granier", "view", 10)],
    "valensole": [(13.6, "Les champs du plateau", "view", 15)],
    "verdon": [(16.1, "Corniche du Verdon", "view", 10), (28.3, "La Palud-sur-Verdon", "food", 40)],
    "esterel": [(10.5, "Baie d’Agay", "pause", 10), (18, "Roches rouges", "view", 10)],
    "adrets": [(16.4, "Massif de l’Estérel", "view", 10)],
    "bourget": [(14.5, "Le Bourget-du-Lac", "pause", 10)],
    "chautagne": [
        (3.1, "Aix-les-Bains · Point carburant", "fuel", 5),
        (10.5, "Rive est du lac", "view", 10),
        (18.5, "Chautagne", "via", 0),
    ],
    "chat": [(17.4, "Avant-pays savoyard", "via", 0), (27, "Les rives du Bourget", "view", 10)],
    "lumieres": [(6.1, "Centre de Chambéry", "pause", 5)],
    "vignes": [(5.7, "Au pied du Granier", "via", 0), (9.8, "Les vignes d’Apremont", "view", 10)],
    "bauges": [(7.5, "Les coteaux des Bauges", "view", 5)],
    "revard": [(23.6, "Le Revard", "view", 15), (30, "La Féclaz", "via", 0)],
    "traversee": [(19, "Col de Plainpalais", "view", 10), (33.6, "Le Châtelard", "food", 30)],
    "arly": [(10.4, "Faverges", "pause", 5), (22.4, "Gorges de l’Arly", "via", 0)],
    "montblanc": [(19.1, "Combloux", "view", 15), (28, "Megève", "pause", 10)],
    "prealpes": [
        (22.1, "Annecy", "food", 40),
        (44.8, "Les Bauges", "pause", 10),
        (69.5, "Col de Plainpalais", "view", 10),
    ],
    "quais": [(7.8, "Rive sud du Bourget", "view", 5)],
    "avantpays": [(14.2, "Le Bourget-du-Lac", "pause", 10), (16.7, "Mont du Chat", "via", 0)],
}


def _xy(a, b):
    return ((b[0] - a[0]) * 111195 * math.cos(math.radians((a[1] + b[1]) / 2)), (b[1] - a[1]) * 111195)


def _distances(coords):
    meters = [0.0]
    for a, b in zip(coords, coords[1:]):
        meters.append(meters[-1] + math.hypot(*_xy(a, b)))
    return meters


def _stats(coords, meters):
    heights = [p[2] for p in coords]
    up = sum(max(b - a, 0) for a, b in zip(heights, heights[1:]))
    return dict(
        total_distance=round(meters[-1]),
        min_elevation=min(heights),
        max_elevation=max(heights),
        total_elevation_gain=round(up, 1),
        total_elevation_loss=round(up + heights[0] - heights[-1], 1),
    )


def _feature(coords, properties):
    return dict(type="Feature", properties=properties, geometry=dict(type="LineString", coordinates=coords))


def _decode(deltas):
    x = y = z = 0
    points = []
    for dx, dy, dz in zip(deltas[::3], deltas[1::3], deltas[2::3]):
        x, y, z = x + dx, y + dy, z + dz
        points.append([x / 1e6, y / 1e6, z / 10])
    return points


def routes(start=None):
    """Return all itineraries. The editor uses lon/lat pairs and epoch millis."""
    start = start or datetime(2026, 7, 18, 7, 30, tzinfo=timezone.utc)
    if start.tzinfo is None:
        raise ValueError("An aware departure time is required")
    rows = json.loads((HERE / "data/roads.json").read_text(encoding="utf-8"))
    for slug, route in rows.items():
        deltas = route.pop("xyz")
        coords = (
            _decode(deltas)
            if slug != "galibier"
            else json.loads((STUDIO / "galibier.json").read_text(encoding="utf-8"))
        )
        meters = _distances(coords)
        lo = 0
        stats = _stats(coords, meters)
        mountain = stats["max_elevation"] > 900
        speed = 8.3 if slug == "lumieres" else 11.6 if mountain else 12.4
        steps = (
            [(0, route["city"], "via", 0)] + STOPS[slug] + [(meters[-1] / 1000, route["end_city"], "via", 0)]
        )
        stops, sections = [], []
        for km, name, kind, pause in steps:
            i = min(len(coords) - 1, bisect_left(meters, km * 1000))
            stops.append(dict(point=coords[i][:2], name=name, kind=kind, pause=pause))
            if i:
                length = round(meters[i]) - round(meters[lo])
                sections.append(dict(end=i, meters=length, seconds=round(length / speed)))
            lo = i
        doc = dict(
            name=route["name"],
            profile="scenic" if mountain else "winding",
            start=int(start.timestamp() * 1000),
            avoidHighways=True,
            avoidTolls=True,
            stops=stops,
        )
        book = dict(
            version=1,
            doc=doc,
            sections=sections,
            junctions=route.pop("junctions"),
            relief=True,
            alternatives=False,
        )
        credit = "© contributeurs OpenStreetMap · " + (
            "Valhalla" if route["source"] == "Valhalla" else "OSRM · Mapzen"
        )
        props = dict(
            name=route["name"], roadbook=book, rawAltitude=[p[2] for p in coords], attribution=credit
        )
        pauses = [s["pause"] for s in stops]
        route.update(
            slug=slug,
            stats=stats,
            coords=coords,
            file=_feature([p[:2] for p in coords], props),
            seconds=sum(s["seconds"] for s in sections) + 60 * sum(pauses),
            pauses=",".join(map(str, pauses)),
        )
    return rows


def _samples(coords, pauses):
    # The roadbook stays at full resolution. The GPS trace keeps every pause
    # and samples bends more densely than straights, without jitter off-road.
    points = [coords[0]]
    stops = {}
    for i, point in enumerate(coords[1:], 1):
        a = points[-1]
        x, y = _xy(a, point)
        length = math.hypot(x, y)
        if i not in pauses and length < 52:
            dx, dy = _xy(point, coords[i + 1])
            delta = abs(math.atan2(x * dy - y * dx, x * dx + y * dy))
            if length < 14 or delta < 0.15:
                continue
        steps = math.ceil(length / 85)
        for k in range(1, steps):
            points.append([round(u + (v - u) * k / steps, n) for u, v, n in zip(a, point, (6, 6, 1))])
        points.append(point)
        if pauses.get(i):
            stops[len(points) - 1] = pauses[i]
    return points, stops


def _bends(points, stops, distances):
    # Same 20 m samples, direction changes and 12 sectors as RoadProfile.kt.
    counts = dict(left=0, right=0, hairpins=0, sectors=[0] * 12)
    angle = straight = last = 0

    def finish():
        nonlocal angle, straight
        if abs(angle) >= 35:
            counts["left" if angle > 0 else "right"] += 1
            counts["hairpins"] += int(abs(angle) >= 135)
            counts["sectors"][min(11, int(last * 12 / distances[-1]))] += 1
        angle = straight = 0

    heading = None
    x = y = pending = 0.0
    for i, (a, b) in enumerate(zip(points, points[1:])):
        if i in stops:
            finish()
            heading = None
            x = y = pending = 0.0
        dx, dy = _xy(a, b)
        length = math.hypot(dx, dy)
        offset = 0.0
        while offset < length:
            part = min(20 - pending, length - offset)
            x += dx * part / length
            y += dy * part / length
            pending += part
            offset += part
            if pending < 19.99999:
                continue
            if math.hypot(x, y) < 10:
                finish()
                heading = None
            else:
                new = math.degrees(math.atan2(y, x))
                if heading is not None:
                    change = (new - heading + 540) % 360 - 180
                    if abs(change) < 5:
                        straight += 1
                        if straight >= 2:
                            finish()
                    else:
                        if change * angle < 0:
                            finish()
                        straight = 0
                        angle += change
                        last = distances[i] + offset - 20
                heading = new
            x = y = pending = 0.0
    finish()
    return counts


@lru_cache(maxsize=32)
def _prepare(coords, pauses):
    points, stops = _samples(list(map(list, coords)), dict(pauses))
    distances = _distances(points)
    headings = [math.atan2(*_xy(a, b)) for a, b in zip(points, points[1:])]
    headings.insert(0, headings[0])
    turns = [
        abs((a - b + math.pi) % (2 * math.pi) - math.pi)
        for a, b in zip(headings, headings[1:] + headings[-1:])
    ]
    # Curvature and the approach to a town influence the simulated pace.
    speeds = []
    for i, m in enumerate(distances):
        bend = max(turns[max(0, i - 2) : i + 3])
        cruise = 9 if min(m, distances[-1] - m) < 950 else 16
        speeds.append(max(5.0, cruise + math.sin(m / 770) - min(10, bend * 10)))
    return points, stops, distances, headings, speeds, _bends(points, stops, distances)


def recording(route, start, rider, duration):
    """Simulate a ride of exactly duration seconds. Rider 0 is the presenter."""
    if start.tzinfo is None or duration <= 0:
        raise ValueError("An aware UTC date and positive ride duration are required")
    book = route["file"]["properties"]["roadbook"]
    pauses = tuple((s["end"], p["pause"] * 60) for s, p in zip(book["sections"], book["doc"]["stops"][1:]))
    points, stops, distances, headings, cruise, bends = _prepare(tuple(map(tuple, route["coords"])), pauses)
    # Preserve the route and endpoints for synchronised film replay. Change the
    # pace locally instead of shifting the coordinates of other motorcycles.
    times = [0.0]
    for i in range(1, len(points)):
        pace = 1 + 0.055 * math.sin(distances[i] / 820 + rider * 1.7)
        times.append(times[-1] + (distances[i] - distances[i - 1]) * 2 / ((cruise[i - 1] + cruise[i]) * pace))
    pause_scale = min(1, 0.40 * duration / max(1, sum(stops.values())))
    dwell = {i: round(s * pause_scale) for i, s in stops.items()}
    moving = duration - sum(dwell.values())
    start = start.astimezone(timezone.utc)
    elapsed = [0]
    line = [points[0]]
    cum = [0]
    speeds = [0.0]
    g = [0.0]
    azimuth = [round(math.degrees(headings[0]) % 360, 1)]
    delay = 0

    for i, point in enumerate(points[1:], 1):
        target = round(times[i] * moving / times[-1] * 1000) + delay
        dt = (target - elapsed[-1]) / 1000
        speed = (distances[i] - distances[i - 1]) / dt
        turn = headings[i] - headings[i - 1]
        acceleration = math.hypot(speed * math.cos(turn) - speeds[-1], speed * math.sin(turn)) / dt
        line.append(point)
        elapsed.append(target)
        speeds.append(round(speed, 2))
        # Soft saturation avoids an identical acceleration peak for every rider.
        g.append(round(0.62 * math.tanh(acceleration / (9.81 * 0.62)), 3))
        azimuth.append(round(math.degrees(headings[i]) % 360, 1))
        cum.append(round(distances[i], 1))
        # A long stop is a sequence of stationary samples (not a GPS outage).
        if i in dwell:
            delay += dwell[i] * 1000
            for seconds in range(0, dwell[i], 20):
                line.append(point)
                elapsed.append(target + min(seconds + 20, dwell[i]) * 1000)
                speeds.append(0.0)
                g.append(0.0)
                cum.append(cum[-1])
                azimuth.append(azimuth[-1])

    stats = _stats(line, distances)
    stats.update(
        total_time=duration,
        avg_speed=round(distances[-1] / duration, 4),
        max_speed=max(speeds),
        avg_g_force=round(sum(g) / len(g), 4),
        max_g_force=max(g),
    )
    # Companion playback consumes coordinates and dates. The presenter's file
    # also powers the individual telemetry plots.
    props = dict(
        coordTimes=[
            (start + timedelta(milliseconds=t)).isoformat(timespec="milliseconds").replace("+00:00", "Z")
            for t in elapsed
        ],
        speed=speeds,
        cumulativeDistanceM=cum,
        gForce=g,
        attribution=route["file"]["properties"]["attribution"],
        summary=dict(
            pointCount=len(line),
            totalTimeSeconds=duration,
            totalDistanceMeters=stats["total_distance"],
            averageSpeedMps=stats["avg_speed"],
            maxSpeedMps=stats["max_speed"],
            totalElevationGainM=stats["total_elevation_gain"],
            totalElevationLossM=stats["total_elevation_loss"],
            minElevationM=stats["min_elevation"],
            maxElevationM=stats["max_elevation"],
            averageGForce=stats["avg_g_force"],
            maxGForce=stats["max_g_force"],
        ),
    )
    if rider == 0:
        props.update(
            rawAltitude=[p[2] for p in line],
            headingDeg=azimuth,
            dtSeconds=[0] + [(b - a) / 1000 for a, b in zip(elapsed, elapsed[1:])],
            segmentDistanceM=[0] + [round(b - a, 1) for a, b in zip(cum, cum[1:])],
            elevationDeltaM=[0] + [round(b[2] - a[2], 1) for a, b in zip(line, line[1:])],
            linearAccelerationMps2=[round(n * 9.81, 2) for n in g],
            accuracyM=[round(4.5 + math.sin(d / 390), 1) for d in cum],
        )
    count = min(1024, len(points))
    shape = [
        [round(value, 5) for value in points[i * (len(points) - 1) // (count - 1)][:2]] for i in range(count)
    ]
    return dict(
        file=_feature(line, props),
        stats=stats,
        outline=dict(id=0, lines=[shape]),
        profile=dict(
            **bends,
            moving=moving,
            stopped=duration - moving,
            pauses=sum(s >= 60 for s in dwell.values()),
            unknown=0,
        ),
    )
