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
	expect(files.get(rideToolPath.slice(1) + "Oswald-OFL.txt")?.length).toBeGreaterThan(0);
	expect([...files.keys()].some(path => path.startsWith("assets/ride-tools/maps/fuel_brands/"))).toBe(true);
});

test("the legacy web palette and accent keep their original contrast when switching associations", () => {
	for (const dark of [false, true]) {
		const original = dark ? themes.night : themes.day;
		expect(clubTheme(dark)).toBe(original);
		const legacy = clubTheme(dark, { action: "#449de4" }, "");
		expect(legacy.style).toBeUndefined();
		expect(legacy.variables["--on-copper"]).toBeUndefined();
		expect(legacy.variables["--color-base"]).toBe(original.variables["--color-base"]);
		expect(legacy.charts.copper).toBe("#449de4");
		for (const style of ["roadbook", "modern"] as const) {
			const palette = clubTheme(dark, {
				action: "#ffda1a", onAction: "#101112", accent: dark ? "#fbfafa" : "#101112",
			}, style);
			expect(palette.style).toBe(style);
			expect(palette.charts.base).toBe(dark ? "#101112" : "#f5f2e9");
			expect(palette.charts.mantle).toBe(dark ? "#232425" : "#ffffff");
			expect(palette.variables["--on-copper"]).toBe("#101112");
			expect(palette.variables["--color-copper"]).toBe("255, 218, 26");
			expect(palette.variables["--color-teal"]).toBe(dark ? "251, 250, 250" : "16, 17, 18");
			const invalid = clubTheme(dark, { action: "#030303", onAction: "bad" }, style);
			expect(invalid.charts.copper).toBe("#ffda1a");
			expect(invalid.variables["--on-copper"]).toBe("#101112");
		}
		expect(clubTheme(dark, {}, null)).toBe(original);
		expect(original.variables["--on-copper"]).toBeUndefined();
	}
});
