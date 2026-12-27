import { expect, test } from "bun:test";
import { reviveApiValue } from "./src/utils/apiDates";

const day = "2026-01-02";
const instant = day + "T08:30:45.123456789+01:00";

test("date-like profile fields, labels and descriptions remain editable text", () => {
	const fields = ["name", "about", "tagline", "username", "role", "label", "title", "description", "note", "model", "brand", "author", "body", "destination"];
	for (const text of [day, instant]) {
		const record = Object.fromEntries(fields.map(key => [key, text]));
		expect(JSON.parse(JSON.stringify(record), reviveApiValue)).toEqual(record);
	}
});

test("dates and instants still deserialize in nested records", () => {
	const fields = ["joinedDateTime", "start_date_time", "end_date_time", "create_date_time", "update_date_time", "created_at", "last_login", "expiration", "creation"];
	const record = { date: day, ...Object.fromEntries(fields.map(key => [key, instant])) };
	const [parsed] = JSON.parse(JSON.stringify([record]), reviveApiValue);
	expect(parsed.date.toISOString()).toBe(day + "T00:00:00.000Z");
	for (const key of fields) {
		expect(parsed[key].toISOString()).toBe(day + "T07:30:45.123Z");
	}
	expect(reviveApiValue("date", null)).toBeNull();
	expect(reviveApiValue("date", 42)).toBe(42);
});
