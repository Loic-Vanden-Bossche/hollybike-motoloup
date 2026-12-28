import { expect, test } from "bun:test";
import { articles, byId, searchArticles } from "./src/guide/catalog";
import { sections } from "./src/guide/model";

test("every help topic leads to complete pages with stable ids and valid cross-references", () => {
	expect(byId.size).toBe(articles.length);
	for (const section of Object.keys(sections)) {
		expect(searchArticles("", undefined, section).length).toBeGreaterThan(0);
	}
	for (const item of articles) {
		expect(item.id).toMatch(/^[a-z0-9]+(-[a-z0-9]+)*$/);
		expect(item.steps.length).toBeGreaterThanOrEqual(3);
		for (const line of [item.title, item.intro, ...item.steps, item.tip ?? "OK"]) {
			expect(line.trim().length).toBeGreaterThan(0);
			expect(line.split("**").length % 2).toBe(1);
		}
		expect(item.related?.length ?? 0).toBeGreaterThan(0);
		for (const related of item.related ?? []) {
			expect(related).not.toBe(item.id);
			expect(byId.has(related)).toBe(true);
		}
		if (item.action) {
			expect(item.action.to).toMatch(/^\/(?:[a-z]+\/?)*$/);
			expect(item.platform).toBe("web");
			if (item.action.to !== "/account") {
				expect(["admin", "root"]).toContain(item.audience);
			}
		}
	}
});

test("common questions, apostrophes, accents and partial keywords", () => {
	for (const [phrase, id] of [
		["Comment rejoindre un club ?", "rejoindre"],
		["je ne reçois pas les notifications", "alertes"],
		["Je n’arrive pas à me connecter", "acces"],
		["Android AUTO", "moto-auto"],
		["ecran eteint", "moto-voix"],
		["Exporter un GPX", "moto-export"],
		["liste d'attente", "attente"],
		["station-service", "moto-essence"],
		["garage", "moto-garage"],
		["personnaliser", "web-identite"],
		["changer mon nom", "profil"],
		["meteo", "moto-meteo"],
	]) {
		expect(searchArticles(phrase)[0]?.id, phrase).toBe(id);
	}
	expect(searchArticles("   ")).toEqual(articles);
	expect(searchArticles("zzzzzzz")).toEqual([]);
});

test("search and filters separate tools without hiding other roles", () => {
	expect(searchArticles("meteo", "web")[0].id).toBe("web-meteo");
	expect(searchArticles("invitation", "android").every(a => a.platform === "android")).toBe(true);
	expect(searchArticles("", "web").some(a => a.audience === "root")).toBe(true);
	expect(searchArticles("", "android", "gestion")).toEqual([]);
});
