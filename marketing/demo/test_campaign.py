"""Vérification hors ligne des scénarios, des références et des protections d'import."""

import hashlib
import json
import struct
import unittest
from datetime import datetime
from pathlib import Path
from tempfile import TemporaryDirectory

if __package__:
    from . import build, install
else:
    import build
    import install


class ScenarioTest(unittest.TestCase):
    def test_calendar_and_presenter(self):
        for stamp in ("2026-12-27T02:21:40Z", "2027-03-28T00:05:00Z", "2027-10-31T21:00:00Z"):
            now = datetime.fromisoformat(stamp)
            routes = build.tracks.routes(start=now)
            items = build.programme(routes, now)
            events = {e["slug"]: e for e in items}
            self.assertEqual(len(events), len(items))
            self.assertGreaterEqual(len(events), 45)
            self.assertEqual([e["slug"] for e in items if e["begin"] <= now < e["finish"]], ["live"])
            self.assertEqual(events["queue"]["owner"], 0)
            self.assertNotIn(0, events["full"]["members"])
            self.assertLess(events["galibier"]["finish"], now)
            self.assertGreater(events["sommet"]["begin"], now)
            trip = events["trip"]
            for slug, day, hour in (("traversee", 2, 8), ("aravis", 3, 9), ("colombiere", 4, 9)):
                start = build.departure(routes, trip, slug).astimezone(build.PARIS)
                self.assertEqual((start.month, start.day, start.hour), (7, day, hour))
            for e in items:
                self.assertLessEqual(len(e["members"]), e["limit"])
                self.assertFalse(set(e["pax"]) & set(e["pax"].values()))
                if 0 in e["members"]:
                    self.assertNotIn(0, e["pax"])


class PreviewTest(unittest.TestCase):
    def test_api_maps_for_every_roadbook(self):
        catalog = json.loads((build.MAPS / "index.json").read_text())
        routes = build.tracks.routes()
        self.assertEqual(set(catalog), set(routes))
        hashes = set()
        for slug, route in routes.items():
            with self.subTest(slug=slug):
                pair = build.map_pair(slug, route["file"]["geometry"], catalog)
                self.assertEqual(list(pair), [slug + ".png", slug + "-light.png"])
                for image in pair.values():
                    self.assertEqual(image[:8], b"\x89PNG\r\n\x1a\n")
                    self.assertEqual(struct.unpack(">II", image[16:24]), (1000, 600))
                    hashes.add(hashlib.sha256(image).hexdigest())
        self.assertEqual(len(hashes), 64)

    def test_stale_geometry_or_swapped_themes_cannot_ship(self):
        catalog = json.loads((build.MAPS / "index.json").read_text())
        shape = build.tracks.routes()["lac"]["file"]["geometry"]
        for slug in ("../lac", "galibier"):
            with self.assertRaises(ValueError):
                build.map_pair(slug, shape, catalog)
        row = catalog["lac"]
        row["dark"], row["light"] = row["light"], row["dark"]
        with self.assertRaises(ValueError):
            build.map_pair("lac", shape, catalog)


class InstallerTest(unittest.TestCase):
    def setUp(self):
        self.state = dict(club=8, owner=77, revision=2, next={t: 101 for t in install.PK})

    def test_empty_target_and_known_sequences_required(self):
        self.assertEqual(install.checked_snapshot(lambda _: json.dumps(self.state)), self.state)
        with self.assertRaises(ValueError):
            install.checked_snapshot(lambda _: "")
        self.state["next"]["users"] = None
        with self.assertRaises(ValueError):
            install.checked_snapshot(lambda _: json.dumps(self.state))
        self.assertNotIn("DELETE ", install.snapshot())

    def test_opaque_ids_and_no_unresolved_members(self):
        refs = dict(guest=173)
        key = build.Campaign.concat(build.Campaign.ref("guest"), "-", "12345")
        self.assertEqual(install.resolve(key, refs), "173-12345")
        with self.assertRaises(KeyError):
            install.resolve(build.Campaign.ref("other"), refs)
        self.assertEqual(install.quote("Côte d'Or"), "'Côte d''Or'")

    def test_media_integrity_and_preview_pair(self):
        with TemporaryDirectory() as tmp:
            root = Path(tmp)
            prefix = "galibier-20261227-022140"
            names = [prefix + "/" + s + ".png" for s in ("dark", "light")]
            files = {}
            for name in names:
                file = root / "media" / name
                file.parent.mkdir(parents=True, exist_ok=True)
                file.write_bytes(name.encode())
                files[name] = hashlib.sha256(file.read_bytes()).hexdigest()
            fixture = dict(
                version=1,
                prefix=prefix,
                files=files,
                previews={"road": names},
                rows=[["journeys", {"name": "Col"}, "road"]],
            )
            (root / "campaign.json").write_text(json.dumps(fixture))
            data, plan = install.prepare(root, self.state)
            preview = data["rows"][0][1]["preview_image"]
            self.assertTrue(preview.startswith("j/101/route-v3-"))
            self.assertEqual(set(plan["files"]), {preview, preview + "-light"})
            install.stage(root, plan)
            self.assertEqual(json.loads((root / "plan.json").read_text()), plan)
            fixture["previewFormat"] = "map-v3"
            (root / "campaign.json").write_text(json.dumps(fixture))
            mapped, plan = install.prepare(root, self.state)
            key = mapped["rows"][0][1]["preview_image"]
            self.assertTrue(key.startswith("j/101/map-v3-"))
            self.assertEqual(plan["files"], {key: names[0], key + "-light": names[1]})
            (root / "media" / names[1]).write_bytes(b"new light")
            files[names[1]] = hashlib.sha256(b"new light").hexdigest()
            (root / "campaign.json").write_text(json.dumps(fixture))
            updated, _ = install.prepare(root, self.state)
            self.assertNotEqual(updated["rows"][0][1]["preview_image"], key)
            (root / "media" / names[0]).write_bytes(b"broken")
            with self.assertRaises(ValueError):
                install.prepare(root, self.state)
