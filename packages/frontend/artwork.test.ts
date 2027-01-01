import { expect, test } from "bun:test";
import { helmetMatrix, markUrl, previewMatrices, sourceFor } from "./src/theme/artwork";
import { clubTheme } from "./src/theme/palette";

const brand = {
	day: { accent: "#42128a", action: "#92053e" },
	night: { accent: "#d59cff", action: "#ff619f" },
};

test("the built-in mark follows the club palette, animations are optional", async () => {
	const mark = await Bun.file(new URL("./src/theme/holly-mark.svg", import.meta.url)).text();
	const source = (url: string) => decodeURIComponent(url.slice(url.indexOf(",") + 1));
	expect(source(markUrl(mark))).toBe(mark);
	for (const colors of Object.values(clubTheme(true, brand).maps!)) {
		const svg = source(markUrl(mark, colors));
		expect(svg).toContain("prefers-reduced-motion");
		const icon = source(markUrl(mark, colors, true));
		expect(icon).not.toContain("<style>");
		for (const image of [svg, icon]) {
			expect(image).toContain(colors.accent);
			expect(image).toContain(colors.action);
			for (const paint of mark.match(/#[\da-f]{6}/g)!) expect(image).not.toContain(paint);
		}
	}
});

test("the helmet keeps its luminance and uses club shadows and highlights in both modes", () => {
	const rgb = (hex: string) => hex.match(/[\da-f]{2}/gi)!.map(c => parseInt(c, 16));
	for (const dark of [true, false]) {
		const colors = clubTheme(dark, brand).maps![dark ? "dark" : "light"];
		const matrix = helmetMatrix(colors, dark).split(" ").map(Number);
		const convert = (pixel: string) => [0, 5, 10, 15].map(offset =>
			Math.round([...rgb(pixel), 255].reduce((sum, value, j) => sum + matrix[offset + j] * value, 0)));
		const weight = dark ? 0.45 : 0.74;
		const shadow = rgb(dark ? colors.base : colors.ink);
		const highlight = rgb(dark ? colors.ink : colors.surface)
			.map((v, i) => Math.round(rgb(colors.accent)[i] * (1 - weight) + v * weight));
		expect(convert("#000000ff")).toEqual([...shadow, 255]);
		expect(convert("#ffffffff")).toEqual([...highlight, 255]);
		expect(convert("#00ff0080")).toEqual([...highlight.map((v, i) => Math.round(shadow[i] + 0.7152 * (v - shadow[i]))), 128]);
	}
});

test("both PreviewCanvas bitmaps use the current route and arrival inks even when one is unavailable", () => {
	const rgb = (hex: string) => hex.match(/[\da-f]{2}/gi)!.map(c => parseInt(c, 16));
	for (const colors of Object.values(clubTheme(false, brand).maps!)) {
		for (const dark of [true, false]) {
			const matrices = Object.values(previewMatrices(colors, dark)).map(values => values.trim().split(/\s+/).map(Number));
			const convert = (pixel: string) => matrices.reduce((rgba, matrix) => [0, 5, 10, 15].map(offset =>
				Math.max(0, Math.min(255, [...rgba, 255].reduce((sum, value, j) => sum + matrix[offset + j] * value, 0)))),
			[...rgb(pixel), 255]).map(Math.round);
			const background = convert(dark ? "#142c3b" : "#e2ede4");
			const neutral = convert(dark ? "#282828" : "#eaeaea");
			expect(background.every((value, i) => Math.abs(value - neutral[i]) <= 2)).toBe(true);
			expect(convert(dark ? "#55e1c3" : "#00695f")).toEqual([...rgb(colors.accent), 255]);
			expect(convert(dark ? "#ff9657" : "#b04416")).toEqual([...rgb(colors.action), 255]);
			expect(convert(dark ? "#000000" : "#ffffff")).toEqual([...rgb(colors.base), 255]);
			expect(convert(dark ? "#ffffff" : "#000000")).toEqual([...rgb(colors.ink), 255]);
		}
	}
});

test("a missing or failed upload falls back to the next available image without retry loops", () => {
	const candidates = ["user", "club", "club", undefined];
	expect(sourceFor(candidates, [])).toBe("user");
	expect(sourceFor(candidates, ["user"])).toBe("club");
	expect(sourceFor(candidates, ["user", "club"])).toBeUndefined();
	expect(sourceFor([undefined, ""], [])).toBeUndefined();
	expect(sourceFor(["replacement"], ["user"])).toBe("replacement");
});
