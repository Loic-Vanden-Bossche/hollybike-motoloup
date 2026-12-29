import { isPublicVisit } from "./src/auth/publicPages";
import { expect, test } from "bun:test";
import {
	afterJoining, agendaPosition, withAgenda, checkpointKey, civilTime, invitationFrom, inviteForRide, minutes, privateCalendar,
} from "./src/portal/model";
import { recipients, seasonCsv } from "./src/portal/renewals";

test("an invite returns to one local ride and keeps only the club proof for signup", () => {
	const search = "?host=remote.example&role=User&association=3&invitation=24&verify=test%2Babc%3D&event=4";
	const link = new URL(inviteForRide("https://remote.example/invite" + search, "https://club.example", 8));
	expect(link.origin).toBe("https://club.example");
	expect(link.pathname).toBe("/invite");
	expect(afterJoining(link.search)).toBe("/balades/8");
	expect(invitationFrom(link.search)).toEqual({ role: "User", association: 3, invitation: 24, verify: "test+abc=" });
	expect(invitationFrom(search.replace("role=User", "role=visitor"))).toBeUndefined();
	expect(invitationFrom("?invitation=0")).toBeUndefined();
	expect(invitationFrom(search.replace("%2B", "+"))?.verify).toBe("test+abc=");
	for (const bad of ["", "-4", "1e9", "2.1", "999999999999999999", "//other.example/"]) {
		expect(afterJoining("?event=" + bad)).toBe("/balades");
	}
});

test("calendar paths stay on the API server", () => {
	const backend = "https://club.example/api";
	expect(privateCalendar("/api/calendars/fixture.ics", backend)).toBe("https://club.example/api/calendars/fixture.ics");
	for (const path of ["/api/../admin", "//other.example", "https://other.example/", "/api/\\other", "/api/#none"]) {
		expect(privateCalendar(path, backend)).toBeUndefined();
	}
});

test("rally drafts are scoped to one backend, account, event, team and post", () => {
	const key = checkpointKey("a", 1, 2, "crew", 3);
	expect(new Set([
		key, checkpointKey("b", 1, 2, "crew", 3), checkpointKey("a", 12, 2, "crew", 3),
		checkpointKey("a", 1, 22, "crew", 3), checkpointKey("a", 1, 2, "crew2", 3),
		checkpointKey("a", 1, 2, "crew", 4),
	]).size).toBe(6);
});

test("an optional return differs from midnight", () => {
	expect(minutes("")).toBeNull();
	expect(civilTime(null)).toBe("");
	for (const time of ["00:00", "07:03", "23:59"]) {
		expect(civilTime(minutes(time))).toBe(time);
	}
});

test("renewal preview excludes opt-outs, non-renewals and unselected members; export escapes spreadsheet formulas", () => {
	const member = { member: 1, sections: [3], name: "Claire", enabled: true, renew: true };
	const members = [
		member, { ...member, name: "=1+2", member: 2, enabled: false },
		{ ...member, member: 3, renew: false }, { ...member, member: 4 },
	];
	expect(recipients(members, [1, 2, 3])).toEqual([member]);
	const csv = seasonCsv({ year: 2027, members, me: 1, admin: true, sections: [{ id: 3, name: 'Les "cols"' }] });
	expect(csv).toContain('"\'=1+2"');
	expect(csv).toContain('"Les ""cols"""');
});

test("returning through a ride or one of its tools preserves only the agenda tab and page", () => {
	const source = new URLSearchParams("onglet=inscriptions&page=2&verify=private&vue=club&step=2");
	const position = agendaPosition(source);
	expect(withAgenda("/balades/6", position)).toBe("/balades/6?onglet=inscriptions&page=2");
	expect(withAgenda("/atelier/6?step=5", position)).toBe("/atelier/6?step=5&onglet=inscriptions&page=2");
	expect(withAgenda("/balades", agendaPosition(new URLSearchParams("onglet=filtres&page=2")))).toBe("/balades?onglet=filtres");
	for (const bad of ["page=0", "page=1e2", "onglet=__proto__&page=-2", "page=999999999", "onglet=//example.invalid"]) {
		expect(withAgenda("/balades", agendaPosition(new URLSearchParams(bad)))).toBe("/balades");
	}
});

test("sharing a collection or arrival never requires a previous member session to remain valid", () => {
	for (const path of ["/proche", "/collection", "/guide/web-filtres", "/difficulty/demo", "/discovery"]) {
		expect(isPublicVisit(path)).toBe(true);
	}
	for (const path of ["/collections", "/balades", "/atelier/6", "/voyage/8", "/garage", "/saison", "/"]) {
		expect(isPublicVisit(path)).toBe(false);
	}
});
