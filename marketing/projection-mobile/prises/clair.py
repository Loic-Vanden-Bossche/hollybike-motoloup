"""Rejouer les parcours Flutter avec le thème clair de l'application."""

import json
import os
import re
import subprocess
import sys
import tempfile
from pathlib import Path

root = Path(__file__).resolve().parents[3]
sys.path[:0] = [
    str(root / "marketing/presentation/mobile"),
    str(root / "packages/app/tool/presentation"),
]
sys.dont_write_bytecode = True
import extra
import followup
import loop
import pickups
import record

out = root / "marketing/output/projection-mobile/mobile"
app, film = record.app, record.film
plans = {
    "depart": ["agenda", "trip", "directions"],
    "groupe": [
        "group_board_actions",
        "weather_forecast",
        "event/participants_screen",
        "ride_settings",
        "profile_journeys",
    ],
    "libre": ["solo", "offline", "loop", "departure_access"],
    "club": ["agenda", "ride_poll", "ride_group", "trip", "waitlist"],
    "details": ["event/details_spacing"],
    "suite": [
        "expense_sharing",
        "ride_group",
        "trip",
        "ride_poll",
        "maintenance",
        "rider",
        "waitlist",
    ],
    "carnet": [
        "rider",
        "maintenance",
        "ride_debrief",
        "road_check",
        "expense_sharing",
        "event/gallery_layout",
        "event/photo_details",
    ],
}


def light(code):
    return (
        code.replace("HollyTheme.dark", "HollyTheme.light")
        .replace("../stills.dart", "stills.dart")
        .replace("../capture.dart", "capture.dart")
        .replace("presentation-client/raw/mobile", "projection-mobile/mobile")
    )


def relocate(src, folder):
    def dep(m):
        path = m[1]
        if ":" in path:
            return m.group(0)
        ref = (src.parent / path).resolve()
        target = folder / ref.name if ref == film / "capture.dart" else ref
        return f"import '{os.path.relpath(target, folder)}'"

    return re.sub(r"import '([^']+)'", dep, src.read_text())


def shoot(group):
    out.mkdir(exist_ok=True, parents=True)
    with tempfile.TemporaryDirectory(dir=film, prefix="projection_") as tmp:
        folder = Path(tmp)
        camera = (film / "stills.dart").read_text().replace("../../test/", "../../../test/")
        (folder / "stills.dart").write_text(camera)
        (folder / "capture.dart").write_text((film / "capture.dart").read_text())
        paths = []
        names = plans[group]
        tests = record.suites.copy()
        env = dict(os.environ)
        if group == "suite":
            tests = pickups.suites
            (folder / "camera.dart").write_text(
                camera.replace("mobile/shots.txt", "mobile/pickups.txt")
            )
        if group == "depart":
            followup.common(folder)
            tests.update(
                {"directions": "Accueil de la sortie Préparatifs", "trip": "Création, réservation"}
            )
        if group == "libre":
            tests.update(extra.suites)
            tests["loop"] = "the loop shortcut"
            legs = folder / "route.json"
            legs.write_text(json.dumps([loop.route("granier"), loop.route("bauges")]))
            env["RIDER_TRACK_DEMO"] = str(legs)
        for name in names:
            if group == "depart":
                path = folder / f"{name}.dart"
                source = {
                    "agenda": followup.agenda,
                    "trip": followup.booking,
                    "directions": followup.directions,
                }[name]
                path.write_text(source())
            elif group == "suite":
                path = pickups.stage(name, folder)
            elif group == "libre":
                path = (
                    loop.loop_driver(folder) if name == "loop" else app / extra.staged(name, folder)
                )
            elif name == "agenda":
                path = folder / "agenda.dart"
                path.write_text(relocate(app / "test/presentation/agenda.dart", folder))
            else:
                path = record.prepare(name, folder)
            paths.append(path)
        for f in folder.glob("*.dart"):
            code = light(f.read_text())
            if f.name == "details_spacing_test.dart":
                anchor = "=> cacheCampaign(t,const CachedNetworkImageProvider(photo),'previews/lac.png');"
                assert anchor in code
                code = code.replace(
                    anchor,
                    """{
                  await cacheCampaign(t,const CachedNetworkImageProvider(photo),'previews/lac-light.png');
                  await cacheCampaign(t,const CachedNetworkImageProvider('$photo-light'),'previews/lac-light.png');
                }""",
                )
            assert "presentation-client" not in code
            assert not re.search(r"import '[^']+/capture.dart'", code)
            f.write_text(code)
        driver = folder / "session.dart"
        driver.write_text(
            "import 'package:flutter_test/flutter_test.dart';\n"
            + "".join(f"import '{f.name}' as s{i};\n" for i, f in enumerate(paths))
            + "void main(){TestWidgetsFlutterBinding.ensureInitialized();\n"
            + "".join(f"group('suite{i}',s{i}.main);\n" for i in range(len(paths)))
            + "}\n"
        )
        subprocess.run(
            [
                "flock",
                str(root / "marketing/.cache/app.lock"),
                "nice",
                "flutter",
                "test",
                "--no-pub",
                "--concurrency=1",
                "-r",
                "expanded",
                "--name",
                "|".join(f"^suite{i} (?:{tests[name]})" for i, name in enumerate(names)),
                str(driver.relative_to(app)),
            ],
            cwd=app,
            check=True,
            env=env,
        )


if __name__ == "__main__":
    for group in sys.argv[1:] or plans:
        shoot(group)
