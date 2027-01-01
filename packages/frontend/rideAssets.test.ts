import { expect, test } from "bun:test";
import { rideAssets } from "./rideAssets";
import { rideToolPath } from "./src/club/rideToolPath";
import { clubTheme, themes } from "./src/theme/palette";

test("the production bundle contains each embedded tool and its local dependencies", () => {
	const files = new Map<string, Buffer>();
	const { generateBundle } = rideAssets();
	if (typeof generateBundle !== "function") {
		throw Error("Missing ride tools build hook");
	}
	Reflect.apply(generateBundle, {
		emitFile(asset: { fileName: string; source: Buffer }) {
			files.set(asset.fileName, asset.source);
		},
	}, []);
	for (const name of ["club_brand", "roadbook", "fuel", "index", "rider", "weather", "radar"]) {
		const path = rideToolPath.slice(1) + name + ".html";
		const html = files.get(path)?.toString() ?? "";
		expect(html).toContain("<script");
		expect(html).toContain('src="' + (name === "index" ? "motion" : name) + '.js"');
		for (const [, ref] of html.matchAll(/(?:src|href)=["']([^"']+\.(?:css|js))["']/gi)) {
			const url = new URL(ref, "https://local.test/" + path);
			if (url.hostname === "local.test") {
				expect(files.has(url.pathname.slice(1)), path + " needs " + ref).toBe(true);
			}
		}
	}
	for (const [path, content] of files) {
		expect(path).toStartWith("assets/");
		if (!path.endsWith(".css")) continue;
		for (const [, ref] of content.toString().matchAll(/url\(["']?([^"')]+\.ttf)/g)) {
			const font = new URL(ref, "https://local.test/" + path);
			expect(files.has(font.pathname.slice(1)), path + " needs " + ref).toBe(true);
		}
	}
	expect(files.get("assets/fonts/Inter-Variable.ttf")?.length).toBeGreaterThan(0);
	const base = rideToolPath.slice(1);
	const brands = files.get(base + "fuel_brands.js")!.toString();
	const badges = [...brands.matchAll(/\badd\(['"]([^'"]+\.[a-z]+)['"]/gi)];
	expect(badges.length).toBeGreaterThan(0);
	for (const [, file] of badges) {
		expect(files.get(base + "fuel_brands/" + file)?.length, file).toBeGreaterThan(0);
	}
});

test("club palettes also tint panels, navigation and charts", () => {
	for (const dark of [false, true]) {
		const original = dark ? themes.night : themes.day;
		expect(clubTheme(dark)).toBe(original);
		expect(clubTheme(dark, { style: null })).toBe(original);
		const palette = clubTheme(dark, {
			day: { accent: "#8d4558", action: "#99563f" },
			night: { accent: "#bb8f9b", action: "#c38e7c" },
		});
		expect(palette.variables["--color-base"]).not.toBe(original.variables["--color-base"]);
		expect(palette.variables["--color-mantle"]).not.toBe(original.variables["--color-mantle"]);
		expect(palette.charts.teal).toBe(dark ? "#bb8f9b" : "#8d4558");
		expect(palette.charts.copper).toBe(dark ? "#c38e7c" : "#99563f");

		for (const style of ["roadbook", "modern"]) {
			const preset = { accent: "#101112", action: "#ffda1a" };
			const oldBrand = { style, day: preset, night: preset };
			expect(clubTheme(dark, oldBrand)).toBe(original);
			expect(clubTheme(dark, { ...oldBrand, action: "bad" })).toBe(original);
			expect(clubTheme(dark, {
				...oldBrand, accent: "#8d4558", action: "#aa6046",
			})).toEqual(palette);
		}
	}
});

test("the browser and Android studio share Chrome tones and one-color fallback", () => {
    const palette = clubTheme(true, { night: { accent: "#939ca7", action: "#939aa5" } });
    expect(palette.charts.teal).toBe("#66a9fa");
    expect(palette.charts.copper).toBe("#97baf2");
    expect(palette.charts.base).toBe("#0d1b2d");
    expect(clubTheme(false, { day: { action: "#431493" } }).charts.teal).toBe("#431493");
    expect(clubTheme(true, { night: { accent: "#f076ce" } }).charts.copper).toBe("#f076ce");
    expect(clubTheme(true, { night: { accent: "invalid" } })).toBe(themes.night);
});
