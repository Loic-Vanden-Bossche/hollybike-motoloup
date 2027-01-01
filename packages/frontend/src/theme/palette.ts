import {
	blend, clubPalette, tint,
} from "../../../app/assets/ride_map/club_palette.js";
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

function makeTheme(palette: typeof day, maps?: ClubMaps) {
	const colors = {
		...palette,
		blue: palette.teal,
		peach: palette.yellow,
		marron: palette.maroon,
	};
	const variables = Object.fromEntries(Object.entries(colors).map(([name, hex]) => [`--color-${name}`, hex.slice(1).match(/../g)!.map(pair => parseInt(pair, 16)).join(", ")]));
	return {
		variables,
		maps,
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

// Legacy servers sent preset colors even for clubs without explicit choices.
function resolve(brand: ClubBrand | undefined, dark: boolean) {
	const seeds = brand?.style ? {
		accent: tint(brand.accent, !dark),
		action: tint(brand.action, !dark),
	} : dark ? brand?.night : brand?.day;
	return clubPalette(seeds, !dark) ?? (brand?.style ? undefined : clubPalette(dark ? brand?.day : brand?.night, !dark));
}

// Only resolved inks go to embedded maps. Replay can change modes independently.
function mapColors(colors: NonNullable<ReturnType<typeof clubPalette>>) {
	return {
		base: colors.base,
		surface: colors.panel,
		ink: colors.ink,
		muted: colors.muted,
		accent: colors.accent,
		action: colors.action,
		accentInk: colors.on,
		actionInk: colors.on,
		alert: colors.action,
		alertInk: colors.on,
	};
}

export type MapColors = ReturnType<typeof mapColors>;
export type ClubMaps = {
	light: MapColors;
	dark: MapColors
};

export function clubTheme(dark: boolean, brand?: ClubBrand) {
	const light = resolve(brand, false);
	const night = resolve(brand, true);
	if (!light || !night) { return dark ? themes.night : themes.day; }
	const {
		base, panel, deep, ink, muted, accent, action, on,
	} = dark ? night : light;
	const mutedAction = blend(action, ink, 0.28);
	const mutedAccent = blend(accent, ink, 0.28);
	const theme = makeTheme({
		base,
		mantle: panel,
		crust: deep,
		text: ink,
		"subtext-1": blend(ink, muted, 0.5),
		"subtext-0": muted,
		"overlay-2": blend(muted, panel, 0.1),
		"overlay-1": blend(muted, panel, 0.24),
		"overlay-0": blend(muted, panel, 0.38),
		"surface-2": blend(panel, accent, 0.38),
		"surface-1": blend(panel, accent, 0.23),
		"surface-0": blend(panel, accent, 0.12),
		teal: accent,
		copper: action,
		sapphire: mutedAction,
		yellow: action,
		red: action,
		green: accent,
		lavender: mutedAccent,
		mauve: action,
		sky: accent,
		maroon: mutedAction,
		pink: blend(accent, action, 0.55),
		flamingo: mutedAction,
		rosewater: mutedAccent,
	}, {
		light: mapColors(light),
		dark: mapColors(night),
	});
	// A solid club colour and a translucent wash need different foregrounds.
	theme.variables["--on-action"] = on;
	theme.variables["--on-accent-tint"] = mutedAccent;
	theme.variables["--on-action-tint"] = mutedAction;
	return theme;
}

export const themes = {
	day: makeTheme(day),
	night: makeTheme(night),
};
