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

export function clubTheme(dark: boolean, colors?: {
	accent?: string,
	action?: string
}) {
	if (!colors?.accent && !colors?.action) { return dark ? themes.night : themes.day; }
	const base = dark ? night : day;
	const safe = (value: string | undefined, fallback: string) => value && /^#[a-f0-9]{6}$/i.test(value) ? value : fallback;
	return makeTheme({
		...base,
		teal: safe(colors.accent, base.teal),
		copper: safe(colors.action, base.copper),
	});
}

export const themes = {
	day: makeTheme(day),
	night: makeTheme(night),
};
