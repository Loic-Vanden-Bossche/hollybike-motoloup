import { readFileSync, readdirSync } from "node:fs";
import { fileURLToPath } from "node:url";
import type { Plugin } from "vite";

// The editors use classic scripts and relative URLs. Only ship their closed set of dependencies.
export function rideAssets(): Plugin {
	const root = fileURLToPath(new URL("../app/assets/ride_map/", import.meta.url));
	const files = new Map<string, string>();
	const add = (name: string) => files.set("/assets/ride-tools/maps/" + name, root + name);
	for (const name of ["index", "roadbook", "fuel", "rider", "weather", "radar", "club_brand"]) {
		add(name + ".html");
		for (const [, asset] of readFileSync(root + name + ".html", "utf8").matchAll(
			/(?:href|src)="([a-z0-9_-]+\.(?:css|js))"/g,
		))
			add(asset);
	}
	add("maplibre-license.txt");
	add("Oswald-Bold.ttf");
	add("Oswald-OFL.txt");
	files.set("/assets/fonts/Inter-Variable.ttf", fileURLToPath(new URL("../app/fonts/Inter-Variable.ttf", import.meta.url)));
	for (const name of readdirSync(root + "fuel_brands")) {
		if (/^[a-z0-9_-]+\.(svg|png)$/i.test(name)) add("fuel_brands/" + name);
	}
	const mime: Record<string, string> = {
		js: "application/javascript",
		css: "text/css",
		html: "text/html",
		png: "image/png",
		svg: "image/svg+xml",
		txt: "text/plain",
		ttf: "font/ttf",
	};
	return {
		name: "hollybike-ride-tools",
		configureServer(server) {
			server.middlewares.use((req, res, next) => {
				const file = files.get(req.url?.split("?")[0] ?? "");
				if (!file) return next();
				res.setHeader("Content-Type", mime[file.split(".").pop()!] || "application/octet-stream");
				res.end(readFileSync(file));
			});
		},
		generateBundle() {
			for (const [path, file] of files)
				this.emitFile({ type: "asset", fileName: path.slice(1), source: readFileSync(file) });
		},
	};
}
