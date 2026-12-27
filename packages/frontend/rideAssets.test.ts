import { expect, test } from "bun:test";
import { rideAssets } from "./rideAssets";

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
		const path = "ride-tools/" + name + ".html";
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
	expect(files.get("fonts/Inter-Variable.ttf")?.length).toBeGreaterThan(0);
	expect([...files.keys()].some(path => path.startsWith("ride-tools/fuel_brands/"))).toBe(true);
});
