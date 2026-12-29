import { expect, test } from "bun:test";
import { readdirSync, readFileSync } from "node:fs";
import { views } from "./src/guide/views";
import { articles, byId, searchArticles } from "./src/guide/catalog";
import { sections } from "./src/guide/model";

test("each article has illustrated steps with real, in-bounds references and packaged images", () => {
	expect(Object.keys(views).sort()).toEqual(articles.map(item => item.id).sort());
	const folder = new URL("./public/assets/guide/", import.meta.url);
	const files = new Set<string>();
	for (const item of articles) {
		const examples = views[item.id];
		expect(examples.length, item.id).toBeGreaterThan(0);
		for (const { image, title, pins } of examples) {
			expect(image).toMatch(/^[a-z0-9-]+$/);
			files.add(image + ".webp");
			expect(title.trim().length).toBeGreaterThan(0);
			expect(pins.length).toBeGreaterThan(0);
			expect(new Set(pins.map(pin => pin[0])).size, image).toBe(pins.length);
			for (const [step, x, y, width, height, hint] of pins) {
				expect(Number.isInteger(step) && !!item.steps[step - 1], item.id).toBe(true);
				expect(x >= 0 && y >= 0 && width > 0 && height > 0 && x + width <= 100 && y + height <= 100, image).toBe(true);
				expect(hint.trim().length).toBeGreaterThan(0);
			}
		}
	}
	expect(readdirSync(folder).sort()).toEqual([...files].sort());
	for (const file of files) {
		expect(readFileSync(new URL(file, folder)).toString("ascii", 8, 12), file).toBe("WEBP");
	}
});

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
		["Android Auto sans réseau", "moto-auto-hors-ligne"],
		["tester la couverture", "cols-couverture"],
		["retour sur ses pas", "cols-detour"],
		["passage bloqué", "cols-detour"],
		["enregistrement interrompu", "journal-gps"],
		["reprendre l’envoi", "journal-reprise"],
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

test("workshop searches lead to the corresponding web instructions", () => {
	for (const [phrase, id] of [
		["fixer heure de retour", "web-boucle"],
		["collections privées", "web-collections"],
		["comparer les créneaux", "web-creneaux"],
		["proposer une variante", "web-contributions"],
		["signaler travaux", "web-observations"],
		["simuler la journée", "web-repetition"],
		["publier une version", "web-historique"],
		["prévu et réalisé", "web-prevu"],
	]) {
		expect(searchArticles(phrase, "web")[0]?.id, phrase).toBe(id);
	}
});

test("sports season searches lead to the corresponding web instructions", () => {
	for (const [phrase, id] of [
		["planifier ma semaine", "calendrier"],
		["noter mon ressenti", "bilan"],
		["importer un fichier FIT", "fit"],
		["comparer deux passages", "ascensions"],
		["transférer une pièce", "composants"],
		["recharges autonomie", "consommation"],
		["choisir ma séance", "club"],
		["défi coopératif", "defis"],
		["récit de saison", "recit"],
	]) {
		expect(searchArticles(phrase, "web")[0]?.id, phrase).toBe("web-saison-" + id);
	}
});

test("voyage searches lead to instructions for each platform", () => {
	for (const [phrase, id] of [
		["répartir une longue trace", "etapes"],
		["choisir mes étapes", "choix"],
		["proposer une place", "reservations"],
		["matériel commun", "bagages"],
		["ravitaillement", "autonomie"],
		["ajouter une liaison", "liaison"],
		["calculer à rebours", "horaires"],
		["prévenir un proche", "proche"],
		["répartir un repas", "prestation"],
		["déclarer un envoi", "comptes"],
		["réutiliser un voyage", "modele"],
	]) {
		expect(searchArticles(phrase, "web")[0]?.id, phrase).toBe("web-voyage-" + id);
	}
	for (const [phrase, id] of [
		["répartir une longue trace", "grand-trip-split"],
		["rejoindre le voyage", "grand-trip-participation"],
		["proposer une place", "grand-trip-service"],
		["matériel commun", "grand-trip-gear"],
		["halte de repli", "grand-trip-water"],
		["ajouter une liaison", "grand-trip-link"],
		["calculer à rebours", "grand-trip-clock"],
		["mes documents", "voyage-dossier"],
		["prévenir un proche", "grand-trip-family"],
		["répartir selon les présences", "voyage-prestation"],
		["confirmer la réception", "voyage-reglements"],
		["réutiliser un voyage", "grand-trip-model"],
	]) {
		expect(searchArticles(phrase, "android")[0]?.id, phrase).toBe(id);
	}
});
