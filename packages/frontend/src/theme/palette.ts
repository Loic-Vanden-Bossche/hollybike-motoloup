import type { ClubBrand } from "../types/TAssociation";

// Virage. The Tailwind "blue" utilities are the historical action colour.
const day = {
	base: "#eff5f4",
	mantle: "#ffffff",
	crust: "#e0ebea",
	text: "#132e36",
	"subtext-1": "#364f58",
	"subtext-0": "#48616a",
	"overlay-2": "#597179",
	"overlay-1": "#708990",
	"overlay-0": "#859ca2",
	"surface-2": "#9db4b7",
	"surface-1": "#b6c9ca",
	"surface-0": "#d7e4e3",
	copper: "#b04416",
	teal: "#00695f",
	sapphire: "#215fad",
	yellow: "#a45108",
	red: "#bc3049",
	green: "#277447",
	lavender: "#4967ad",
	mauve: "#72569e",
	sky: "#126f94",
	maroon: "#a43f5c",
	pink: "#b53f78",
	flamingo: "#a94e37",
	rosewater: "#a34f45",
};

const night: typeof day = {
	base: "#0a151c",
	mantle: "#13252e",
	crust: "#060f15",
	text: "#ecf7f6",
	"subtext-1": "#c8dedd",
	"subtext-0": "#a7bfc3",
	"overlay-2": "#93abb2",
	"overlay-1": "#79949e",
	"overlay-0": "#64818d",
	"surface-2": "#496572",
	"surface-1": "#354e59",
	"surface-0": "#243b45",
	copper: "#ff9456",
	teal: "#55e1c3",
	sapphire: "#90bfff",
	yellow: "#ffc071",
	red: "#ff899a",
	green: "#81dda1",
	lavender: "#adbeff",
	mauve: "#c5afff",
	sky: "#78d3fc",
	maroon: "#ff9aae",
	pink: "#ffadd9",
	flamingo: "#ffb59b",
	rosewater: "#ffc4bc",
};

function makeTheme(palette: typeof day) {
	const colors = {
		...palette,
		blue: palette.teal,
		peach: palette.yellow,
		marron: palette.maroon,
	};
	const variables = Object.fromEntries(Object.entries(colors).map(([name, hex]) => [`--color-${name}`, hex.slice(1).match(/../g)!.map(pair => parseInt(pair, 16)).join(", ")]));
	return {
		variables,
		charts: {
			...colors,
			text: colors["subtext-1"],
			textStrong: colors.text,
			axisLine: `${colors["surface-2"] }88`,
			splitLine: `${colors["surface-2"] }40`,
			tooltipBg: colors.mantle,
			tooltipBorder: colors["surface-2"],
			tooltipText: colors.text,
			surface: colors["surface-1"],
		},
	};
}

const hex = /^#[a-f0-9]{6}$/i;

// A 2.9.1 server with a style set sends its own palette, including preset colors
// the club never chose. Rebuild only explicit colors as in the shared studio.
function legacyTint(seed: string | undefined, dark: boolean) {
	if (!seed || !hex.test(seed)) { return undefined; }
	const rgb = seed.slice(1).match(/../g)!.map(pair => parseInt(pair, 16));
	for (let step = 0; step <= 100; step++) {
		const channels = rgb.map(c => Math.round(c + ((dark ? 255 : 0) - c) * step / 100));
		const [
			r,
			g,
			b,
		] = channels.map(c => c / 255).map(v => v <= 0.04045 ? v / 12.92 : ((v + 0.055) / 1.055) ** 2.4);
		const luminance = 0.2126 * r + 0.7152 * g + 0.0722 * b;
		if (dark ? luminance >= 0.32 : luminance <= 0.14) {
			return `#${ channels.map(c => c.toString(16).padStart(2, "0")).join("")}`;
		}
	}
}

export function clubTheme(dark: boolean, brand?: ClubBrand) {
	const colors = brand?.style ? {
		accent: legacyTint(brand.accent, dark),
		action: legacyTint(brand.action, dark),
	} : dark ? brand?.night : brand?.day;
	if (!colors?.accent && !colors?.action) { return dark ? themes.night : themes.day; }
	const base = dark ? night : day;
	return makeTheme({
		...base,
		teal: colors.accent && hex.test(colors.accent) ? colors.accent : base.teal,
		copper: colors.action && hex.test(colors.action) ? colors.action : base.copper,
	});
}

export const themes = {
	day: makeTheme(day),
	night: makeTheme(night),
};
