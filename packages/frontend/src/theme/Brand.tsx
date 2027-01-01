import { useEffect } from "preact/hooks";
import mark from "./holly-mark.svg?raw";
import { useTheme } from "./context";
import { markUrl } from "./artwork";
import type { MapColors } from "./palette";

export function stillMark(colors: MapColors) {
	return markUrl(mark, colors, true);
}

// Mounted only in the signed-in workspace. Public pages keep the site icon.
export function useClubFavicon() {
	const {
		dark, palette,
	} = useTheme();
	const colors = palette.maps?.[dark ? "dark" : "light"];
	useEffect(() => {
		if (!colors) { return; }
		const icon = document.createElement("link");
		icon.rel = "icon";
		icon.type = "image/svg+xml";
		icon.href = stillMark(colors);
		document.head.appendChild(icon);
		return () => icon.remove();
	}, [colors]);
}

export function Brand() {
	const {
		dark, palette,
	} = useTheme();
	return (
		<span className={"brand"}>
			<img src={markUrl(mark, palette.maps?.[dark ? "dark" : "light"])} width={64} height={64} alt={""}/>
			Holly<span>Bike</span>
		</span>
	);
}

// Contour lines stay behind the glass, away from controls and data.
export function Contours() {
	return (
		<svg className={"contours"} viewBox={"0 0 600 420"} fill={"none"} stroke={"currentColor"} aria-hidden={"true"}>
			{ Array.from({ length: 19 }, (_, i) =>
				<path key={i} transform={`translate(${i * 13},${-i * 9})`} d={"M-40 270C110 290 24 98 214 136S342 381 506 268S532 42 690 76"}/>) }
		</svg>
	);
}
