import { blend } from "../../../app/assets/ride_map/club_palette.js";
import type { MapColors } from "./palette";

// Only the bundled HollyBike mark is recolored. Preserve the paths, animation
// and reduced-motion behavior, with a still version for favicons and QR codes.
export function markUrl(source: string, colors?: MapColors, still = false) {
	const svg = still ? source.replace(/<style>[\s\S]*?<\/style>/, "") : source;
	if (!colors) { return `data:image/svg+xml,${encodeURIComponent(svg)}`; }
	const palette: Record<string, string> = {
		"#104650": blend(colors.base, colors.accent, 0.18),
		"#09212d": colors.base,
		"#83ffe0": colors.accent,
		"#16b9a2": blend(colors.accent, colors.action, 0.65),
		"#55e1c3": colors.accent,
		"#ff994f": colors.action,
		"#effffc": colors.ink,
		"#f1fffb": colors.ink,
		"#092530": colors.base,
	};
	const painted = svg.replace(/#[\da-f]{6}/g, hex => palette[hex] ?? hex);
	return `data:image/svg+xml,${encodeURIComponent(painted)}`;
}

// Same luminance weights and highlight colors as the mobile helmet.
export function helmetMatrix(colors: MapColors, dark: boolean) {
	const shadow = dark ? colors.base : colors.ink;
	const light = blend(colors.accent, dark ? colors.ink : colors.surface, dark ? 0.45 : 0.74);
	function row(index: number) {
		const channel = (hex: string) => parseInt(hex.slice(index, index + 2), 16) / 255;
		const low = channel(shadow);
		const span = channel(light) - low;
		return `${0.2126 * span} ${0.7152 * span} ${0.0722 * span} 0 ${low}`;
	}
	return `${row(1)} ${row(3)} ${row(5)} 0 0 0 1 0`;
}

// PreviewCanvas.kt draws the trail in teal and the finish in orange, with
// much lower saturation for streets and relief. SVG clamps each pass to 0..1.
// Extract two disjoint masks from G-R, and use only luminance elsewhere.
export function previewMatrices(colors: MapColors, sourceDark: boolean) {
	const threshold = 64;
	const trail = 255 / ((sourceDark ? 225 - 85 : 105 - 0) - threshold);
	const finish = 255 / ((sourceDark ? 255 - 150 : 176 - 68) - threshold);
	const masks = `
		${-trail} ${trail} 0 0 ${-threshold * trail / 255}
		${finish} ${-finish} 0 0 ${-threshold * finish / 255}
		${sourceDark ? ".2126 .7152 .0722 0 0" : "-.2126 -.7152 -.0722 0 1"}
		0 0 0 1 0`;
	// Keep the total weight at or below 1 to avoid introducing another hue.
	const balance = "1 0 0 0 0  0 1 0 0 0  -1 -1 1 0 0  0 0 0 1 0";
	function row(index: number) {
		const channel = (hex: string) => parseInt(hex.slice(index, index + 2), 16) / 255;
		const base = channel(colors.base);
		return `${channel(colors.accent) - base} ${channel(colors.action) - base} ${channel(colors.ink) - base} 0 ${base}`;
	}
	return {
		masks,
		balance,
		inks: `${row(1)} ${row(3)} ${row(5)} 0 0 0 1 0`,
	};
}

export function sourceFor(candidates: (string | undefined)[], failed: string[]) {
	return candidates.find(url => url && !failed.includes(url));
}
