"""Contrats des médias diffusés par le club et des miniatures des roadbooks."""

import json
import struct
import subprocess
import unittest
from pathlib import Path
from tempfile import TemporaryDirectory

if __package__:
    from . import identity
    from .programme import MEMBERS
else:
    import identity
    from programme import MEMBERS


class IdentityTest(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        from datetime import datetime

        if __package__:
            from .programme import programme
            from .tracks import routes
        else:
            from programme import programme
            from tracks import routes
        cls.events = programme(routes(), datetime.fromisoformat("2026-12-27T02:21:40Z"))
        cls.media = identity.render(MEMBERS, cls.events)

    def test_club_studio_contract(self):
        brand = self.media["brand"]
        self.assertLessEqual(len(brand["tagline"]), 80)
        self.assertLessEqual(len(brand["about"]), 600)
        self.assertNotIn("@", json.dumps(brand))
        self.assertEqual(brand["day"], {"accent": "#2b7363", "action": "#965733"})
        self.assertEqual(brand["night"], {"accent": brand["accent"], "action": brand["action"]})
        self.assertEqual(set(brand["images"]), {"darkLogo", "cover", "eventCover"})
        self.assertEqual(set(brand["images"].values()), set(self.media["assets"]))
        for image in [self.media["logo"], *self.media["assets"].values()]:
            self.assertTrue(32 <= len(image) <= 1000000)
            self.assertTrue(image.startswith((b"\x89PNG", b"\xff\xd8")))

    def test_credit_and_portrait_bindings(self):
        avatars = self.media["avatars"]
        self.assertEqual(set(avatars), set(range(1, len(MEMBERS))))
        self.assertEqual(len(set(avatars.values())), len(avatars))
        for i, first in enumerate(identity.RIDERS):
            self.assertEqual(MEMBERS[i + 1].split()[0], first)
            self.assertEqual(avatars[i + 1], (identity.MEDIA / f"rider{i}.jpg").read_bytes())
        sources = self.media["sources"]
        for i, key in self.media["portraits"].items():
            record = sources[key]
            self.assertTrue(record["license"].startswith("CC0"))
            self.assertLess(record["published"], "2022")
            self.assertTrue(avatars[i].startswith(b"\xff\xd8"))
        for key, entry in sources.items():
            with self.subTest(key=key):
                self.assertTrue(entry.get("date") or entry.get("published"))
                self.assertTrue(entry["source"].startswith("https://"))
                self.assertIn("creativecommons.org/", entry["licenseUrl"])
                self.assertTrue(entry["author"])

    def test_real_covers_and_souvenirs(self):
        photos, covers = self.media["photos"], self.media["covers"]
        self.assertEqual(covers["galibier"], photos["studio-galibier"][0])
        self.assertEqual(len(set(covers.values())), len(self.events))
        for slug, (key, first, second) in self.media["scenes"].items():
            self.assertNotEqual(covers[slug], photos[first][0])
            self.assertNotEqual(covers[slug], photos[second][0])
            self.assertIn(key, self.media["sources"])
        for key, (data, width, height) in photos.items():
            with self.subTest(key=key):
                self.assertGreaterEqual(max(width, height), 1200)
                self.assertTrue(data.startswith(b"\xff\xd8"))
                self.assertLessEqual(len(data), 1000000)
        self.assertEqual(len(self.media["bikes"]), len(MEMBERS) + 2)
        self.assertEqual(len(self.media["places"]), len(identity.PLACES))
        for images in (self.media["bikes"], self.media["places"]):
            for key, image in images.items():
                self.assertTrue(image.startswith(b"\xff\xd8") and image.endswith(b"\xff\xd9"))
                self.assertLessEqual(len(image), 196608)
                source = self.media["sources"][key]
                if not source["license"].startswith("CC0"):
                    self.assertIn(source["licenseUrl"].encode(), image)

    def test_photo_selection_survives_other_editions(self):
        if __package__:
            from .programme import programme
            from .tracks import routes
        else:
            from programme import programme
            from tracks import routes
        from datetime import datetime

        roads = routes()
        for month in range(1, 13):
            stamp = datetime.fromisoformat(f"2027-{month:02}-09T10:00:00Z")
            events = programme(roads, stamp)
            photos = identity.scenes.selections(events)
            self.assertEqual(len(photos), len(events))
            for keys in photos.values():
                self.assertEqual(len(keys), 3)
                for key in keys:
                    self.assertIn(key, self.media["sources"])


class PreviewTest(unittest.TestCase):
    def test_route_and_loop_day_night(self):
        points = [[5.9, 45.6, 270], [6.1, 45.7, 510], [6, 45.9, 440]]
        data = {
            "lac": dict(city="Chambéry", end_city="Annecy", coords=points, km=46),
            "tour": dict(city="Chambéry", end_city="Chambéry", coords=points + points[:1], km=92),
        }
        cache = identity.MARKETING / ".cache"
        cache.mkdir(exist_ok=True)
        with TemporaryDirectory(dir=cache) as folder:
            command = ["node", str(Path(__file__).with_name("previews.mjs")), folder]
            subprocess.run(command, input=json.dumps(data), text=True, check=True)
            generated = {p.name: p.read_bytes() for p in Path(folder).iterdir()}
            self.assertEqual(set(generated), {"tour.png", "tour-light.png", "lac.png", "lac-light.png"})
            self.assertEqual(len(set(generated.values())), 4)
            for image in generated.values():
                self.assertEqual(image[:4], b"\x89PNG")
                self.assertEqual(struct.unpack(">II", image[16:24]), (1000, 600))
            for invalid in [{"../other": data["lac"]}, {"bad": dict(data["tour"], coords=points[:1])}]:
                result = subprocess.run(command, input=json.dumps(invalid), text=True, capture_output=True)
                self.assertNotEqual(result.returncode, 0)
