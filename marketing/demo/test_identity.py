"""Contrats des médias diffusés par le club et des miniatures des roadbooks."""

import json
import struct
import subprocess
import unittest
from datetime import datetime, timezone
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
        cls.events = [
            dict(
                slug=slug,
                title=title,
                city=city,
                end_city=end,
                km=65.1,
                begin=datetime(2026, 7, 17, 7, 30, tzinfo=timezone.utc),
            )
            for slug, title, city, end in (
                ("galibier", "La route du Galibier", "La Grave", "Valloire"),
                ("live", "Deux jours sur la Corniche d’Or", "Saint-Raphaël", "Mandelieu"),
                ("lacs", "Les rives du Bourget", "Chambéry", "Chambéry"),
            )
        ]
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
            self.assertTrue(32 <= len(image) <= 175000)
            self.assertTrue(image.startswith((b"\x89PNG", b"\xff\xd8")))

    def test_credit_and_portrait_bindings(self):
        avatars, photos = self.media["avatars"], self.media["photos"]
        self.assertEqual(set(avatars), set(range(1, len(MEMBERS))))
        self.assertEqual(len(set(avatars.values())), len(avatars))
        for i, first in enumerate(identity.RIDERS):
            self.assertEqual(MEMBERS[i + 1].split()[0], first)
            self.assertEqual(avatars[i + 1], photos[f"rider{i}"][0])
            self.assertIn("CC0", photos[f"rider{i}"][3])
        for i, key in enumerate(("galibier", "grave", "alpages"), 2):
            data, width, height, credit = photos[key]
            self.assertEqual(data, self.media["places"][f"place-{i}"])
            self.assertEqual(width, 960)
            self.assertGreater(height, 500)
            self.assertIn(credit.split(" · ")[0], self.media["brand"]["about"])
            self.assertIn("CC BY", credit)

    def test_event_art_and_storage_budgets(self):
        photos, covers = self.media["photos"], self.media["covers"]
        self.assertEqual(covers["galibier"], photos["galibier"][0])
        self.assertEqual(len(set(covers.values())), len(self.events))
        for event in self.events:
            card = photos["carte-" + event["slug"]]
            self.assertEqual(card[1:3], (1200, 800))
            self.assertNotEqual(card[0], covers[event["slug"]])
        self.assertEqual(set(self.media["bikes"]), {"b0", "archive", "spare"})
        self.assertEqual(len(self.media["places"]), len(identity.PLACES))
        for images in (self.media["bikes"], self.media["places"]):
            for image in images.values():
                self.assertTrue(image.startswith(b"\xff\xd8") and image.endswith(b"\xff\xd9"))
                self.assertLessEqual(len(image), 196608)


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
