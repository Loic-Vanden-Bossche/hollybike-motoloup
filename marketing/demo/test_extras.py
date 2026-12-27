"""Offline checks against the same programme and routes used to publish the campaign."""

import unittest
from collections import Counter, defaultdict
from datetime import datetime, timezone

import extras
from programme import MEMBERS, PARIS, programme
from tracks import routes


class Collection:
    """Keep symbolic references so tests can inspect links without a database."""

    def __init__(self):
        self.rows = defaultdict(list)
        self.records = {}
        self.files = {}
        self.media = dict(
            bikes={key: b"bike" for key in ("b0", "spare", "archive")},
            places={f"place-{i}": b"picture" for i in range(len(extras.PLACES))},
            photos={name: (b"", 0, 0, "source") for name in ("grave", "galibier", "alpages")},
        )

    def add(self, table, row, tag=None):
        self.rows[table].append(row)
        if tag is not None:
            if tag in self.records:
                raise ValueError(f"duplicate {tag}")
            self.records[tag] = row

    def file(self, key, data):
        if key in self.files:
            raise ValueError(f"duplicate {key}")
        self.files[key] = data
        return key

    @staticmethod
    def ref(tag):
        return tag

    @staticmethod
    def concat(*parts):
        return "".join(parts)


class CampaignExtrasTest(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.now = datetime(2026, 12, 27, 8, 15, tzinfo=timezone.utc)
        cls.routes = routes()
        events = programme(cls.routes, cls.now)
        cls.events = {e["slug"]: e for e in events}
        cls.db = Collection()
        extras.populate(cls.db, cls.now, MEMBERS, events)
        cls.rows = cls.db.rows

    def test_garage(self):
        active = Counter(b["owner"] for b in self.rows["rider_bikes"] if b["active"])
        self.assertEqual(active, {f"u{i}": 1 for i in range(len(MEMBERS))})
        self.assertTrue(self.db.records["archive"]["archived"])
        self.assertFalse(self.db.records["spare"]["active"])
        maintenance = self.rows["rider_maintenance"]
        self.assertEqual(
            {m["entry"]["kind"] for m in maintenance},
            {"service", "oil", "brakes", "tires", "chain", "insurance", "inspection"},
        )
        for row in maintenance:
            bike = self.db.records[row["bike"]]
            entry = row["entry"]
            if entry["done"]:
                self.assertLessEqual(entry["date"], self.now.date().isoformat())
                self.assertLessEqual(entry["km"], bike["odometer_km"])
            else:
                self.assertIsNone(entry["cents"])
                self.assertIsNone(row["invoice"])
            if row["invoice_type"] == "pdf":
                doc = row["invoice"]
                self.assertTrue(doc.startswith(b"%PDF-"))
                self.assertIn(b"SANS VALEUR COMPTABLE", doc)
                self.assertTrue(doc.endswith(b"%%EOF\n"))
                xref = int(doc.split(b"startxref\n")[-1].splitlines()[0])
                self.assertEqual(doc[xref : xref + 4], b"xref")

    def test_club_locations_and_photos(self):
        self.assertEqual(sum(p["is_primary"] for p in self.rows["club_places"]), 1)
        self.assertEqual(
            {p["category"] for p in self.rows["club_places"]},
            {"food", "fuel", "road", "club", "stay", "workshop", "view", "picnic", "parking"},
        )
        for p in self.rows["club_places"]:
            if p["category"] != "club":
                self.assertFalse(p["address"] or p["hours"] or p["is_primary"])
        for p in self.rows["club_place_posts"]:
            self.assertLessEqual(len(p["comment"]), 600)
            if p["is_cover"]:
                self.assertTrue(p["photo"])
                self.assertEqual(self.db.records[p["place"]]["category"], "club")

    def test_polls_votes_and_closed_tallies(self):
        for row in self.rows["ride_poll_answers"]:
            poll = self.db.records[row["poll"]]
            self.assertIsNone(poll["final_tally"])
            slots, rides = poll["question"]["slots"], poll["question"]["rides"]
            vote = row["answer"]
            if not vote["picks"]:
                self.assertIsNone(vote["maxCost"])
                self.assertFalse(vote["passenger"])
            for i in vote["picks"]:
                self.assertGreater(slots[i % len(slots)]["start"], extras.millis(self.now))
                self.assertLessEqual(rides[i // len(slots)]["cost"], vote["maxCost"])
        poll = next(p for p in self.rows["ride_polls"] if p["event"])
        event = self.events[poll["event"]]
        winner = poll["final_tally"]["scores"][0]
        self.assertEqual(winner["id"], poll["selected"])
        self.assertEqual(winner["guests"] + winner["members"], len(event["members"]))
        self.assertEqual(poll["question"]["slots"][0]["start"], extras.millis(event["begin"]))

    def test_trips_rooms_bookings_and_offsets(self):
        for now in (self.now, datetime(2027, 3, 28, 19, 25, tzinfo=timezone.utc)):
            for event in programme(self.routes, now):
                if event["slug"] not in ("live", "trip"):
                    continue
                db = Collection()
                extras.trip(db, event)
                days = db.rows["event_trips"][0]["days"]
                self.assertEqual(sum(day["budget"] for day in days), event["budget"])
                self.assertEqual(
                    [s for day in days for s in day["steps"]],
                    [f"s{event['slug']}.{i + 1}" for i in range(len(event["routes"]))],
                )
                guests = {
                    f"p{event['slug']}.{u}-{extras.millis(event['joins'][u])}" for u in event["members"]
                }
                for day in days:
                    self.assertLess(day["start"], day["finish"])
                    self.assertGreaterEqual(day["start"], extras.millis(event["begin"]))
                    self.assertLessEqual(day["finish"], extras.millis(event["finish"]))
                    for field, stamp in (("offset", "start"), ("endOffset", "finish")):
                        wall = datetime.fromtimestamp(day[stamp] / 1000, PARIS)
                        self.assertEqual(day[field], wall.utcoffset().total_seconds() // 60)
                        self.assertEqual(day["date"], wall.date().isoformat())
                    for b in day["bookings"]:
                        self.assertTrue(day["start"] <= b["at"] <= day["finish"])
                    beds = [g for room in day["rooms"] for g in room["guests"]]
                    self.assertCountEqual(beds, guests if day != days[-1] else [])

    def test_balanced_expenses_and_receipts(self):
        amounts = Counter()
        modes = set()
        for row in self.rows["expenses"]:
            event = self.events[row["event"]]
            amounts[row["event"]] += row["amount"]
            self.assertLessEqual(row["date"], min(event["finish"], self.now))
            self.assertGreaterEqual(row["date"], max(event["joins"].values()))
            members = {f"u{i}" for i in event["members"]}
            split = row["split"]
            modes.add(split["mode"] if split else "budget")
            if split:
                self.assertIn(split["payer"], members)
                self.assertEqual(sum(s["amount"] for s in split["shares"]), row["amount"])
                for s in split["shares"]:
                    self.assertIn(s["user"], members)
                    self.assertGreater(s["amount"], 0)
            if row.get("proof"):
                image = self.db.files[row["proof"]]
                self.assertTrue(image.startswith(b"\xff\xd8") and image.endswith(b"\xff\xd9"))
        self.assertEqual(modes, {"equal", "individual", "custom", "budget"})
        self.assertTrue(self.db.files)
        for slug, total in amounts.items():
            self.assertLessEqual(total, self.events[slug]["budget"])

    def test_inbox_only(self):
        notices = self.rows["notifications"]
        self.assertEqual(sum(not n["seen"] for n in notices), 4)
        self.assertNotIn("notification_outbox", self.rows)
        self.assertNotIn("notification_preferences", self.rows)
        self.assertTrue(
            all(i["status"] == -1 and i["expiration"] < self.now for i in self.rows["invitations"])
        )
        for row in notices:
            self.assertEqual(row["user"], "u0")
            self.assertLessEqual(row["creation"], self.now)
            data = row["data"]
            self.assertEqual(data["name"], self.events[data["id"]]["title"])
            self.assertNotEqual(data.get("owner_name"), MEMBERS[0])
            if row["reminder_key"]:
                self.assertEqual(row["reminder_key"], f"{data['kind']}/{data['id']}/{data['at']}")


if __name__ == "__main__":
    unittest.main()
