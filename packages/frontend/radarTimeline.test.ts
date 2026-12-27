import { expect, test } from "bun:test";
import { radarTimeline } from "./src/club/radarTimeline";

const now = 1700000000;
const host = "https://tilecache.rainviewer.com";
const frame = (age: number) => ({ time: now - age, path: "/v2/radar/" + (now - age) });

test("radar history is sorted and deduplicated over the latest two hours", () => {
	const past = [frame(0), null, frame(-121), frame(7201), frame(7200), frame(0), frame(600)];
	expect(radarTimeline({ host, radar: { past } }, now)).toEqual([frame(7200), frame(600), frame(0)]);
});

test("the web radar refuses stale observations, untrusted hosts and malformed paths", () => {
	for (const past of [[], [frame(2701)], [{ ...frame(0), path: "/v2/radar/../other" }]]) {
		expect(() => radarTimeline({ host, radar: { past } }, now)).toThrow();
	}
	expect(() => radarTimeline({ host: "https://example.org", radar: { past: [frame(0)] } }, now)).toThrow();
});
