"""Contract checks for the same roadbooks opened by Android and the web."""

import json
import shutil
import subprocess
import unittest
from datetime import datetime, timedelta, timezone

if __package__:
    from .tracks import HERE, STUDIO, recording, routes
else:
    from tracks import HERE, STUDIO, recording, routes

START = datetime(2026, 7, 17, 7, 30, tzinfo=timezone.utc)


class CampaignTrackTest(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.routes = routes(START)

    def test_campaign_geometry_and_low_altitude_variant(self):
        self.assertEqual(len(self.routes), 32)
        galibier = self.routes["galibier"]
        self.assertEqual(galibier["coords"], json.loads((STUDIO / "galibier.json").read_text()))
        for slug, km in [("galibier", 65.1), ("grave", 89.2), ("alpages", 112.4)]:
            distance = self.routes[slug]["stats"]["total_distance"] / 1000
            self.assertAlmostEqual(distance, km, delta=1.5)
        lake = self.routes["lac"]
        self.assertLess(lake["stats"]["max_elevation"], 600)
        self.assertEqual(lake["coords"][-1][:2], self.routes["duingt"]["coords"][0][:2])

    @unittest.skipUnless(shutil.which("node"), "Node is required to exercise the app's roadbook reader")
    def test_actual_roadbook_reader(self):
        module = HERE.parents[1] / "packages/app/assets/ride_map/roadbook_plan.js"
        js = """
        const reader = require(process.argv[1]);
        const assert = require('node:assert/strict');
        const entries = JSON.parse(require('node:fs').readFileSync(0,'utf-8'));
        for (const [file, duration, distance] of entries) {
            const trip = reader.read(file);
            assert.equal(trip.line.length, file.geometry.coordinates.length);
            assert.equal(trip.sections.reduce((t,s)=>t+s.meters,0), distance);
            assert.equal(trip.schedule.at(-1).departure - trip.doc.start, duration*1000);
            assert.match(reader.gpx(trip), /<trkpt/);
        }
        """
        data = [[r["file"], r["seconds"], r["stats"]["total_distance"]] for r in self.routes.values()]
        subprocess.run(["node", "-e", js, str(module)], input=json.dumps(data), text=True, check=True)

    def test_recorded_rides_replay_from_start_to_finish(self):
        for slug, route in self.routes.items():
            with self.subTest(slug):
                seconds = route["seconds"]
                ride = recording(route, START, 0, seconds)
                line = ride["file"]["geometry"]["coordinates"]
                props = ride["file"]["properties"]
                profile = ride["profile"]
                self.assertEqual([line[0], line[-1]], [route["coords"][0], route["coords"][-1]])
                self.assertLessEqual(len(ride["outline"]["lines"][0]), 1024)
                self.assertLess(
                    abs(1 - ride["stats"]["total_distance"] / route["stats"]["total_distance"]), 0.01
                )
                for k, values in props.items():
                    if isinstance(values, list):
                        self.assertEqual(len(values), len(line), k)
                stamps = [datetime.fromisoformat(t.replace("Z", "+00:00")) for t in props["coordTimes"]]
                self.assertEqual(stamps[0], START)
                self.assertEqual(stamps[-1], START + timedelta(seconds=seconds))
                self.assertTrue(all(0 < (b - a).total_seconds() <= 30 for a, b in zip(stamps, stamps[1:])))
                self.assertEqual(sum(profile["sectors"]), profile["left"] + profile["right"])
                self.assertEqual(len(profile["sectors"]), 12)
                self.assertEqual(profile["stopped"] + profile["moving"], seconds)
                self.assertEqual(profile["pauses"], sum(int(p) > 0 for p in route["pauses"].split(",")))
                self.assertEqual(ride["stats"]["max_speed"], max(props["speed"]))
                self.assertLess(ride["stats"]["max_speed"], 25)
                self.assertEqual(ride["stats"]["total_distance"], round(props["cumulativeDistanceM"][-1]))

    def test_synchronised_companions_and_photo_stops(self):
        route = self.routes["galibier"]
        owner, other = (recording(route, START, i, route["seconds"])["file"] for i in [0, 7])
        self.assertEqual(owner["geometry"], other["geometry"])
        a, b = owner["properties"], other["properties"]
        self.assertNotEqual(a["coordTimes"], b["coordTimes"])
        self.assertTrue(
            all(
                abs(
                    (
                        datetime.fromisoformat(x.replace("Z", "+00:00"))
                        - datetime.fromisoformat(y.replace("Z", "+00:00"))
                    ).total_seconds()
                )
                < 50
                for x, y in zip(a["coordTimes"], b["coordTimes"])
            )
        )
        stops = [d for i, d in enumerate(a["cumulativeDistanceM"]) if a["speed"][i] == 0]
        for km in (28.75, 45.1, 49.7):
            self.assertLess(min(abs(d - km * 1000) for d in stops), 150)


if __name__ == "__main__":
    unittest.main()
