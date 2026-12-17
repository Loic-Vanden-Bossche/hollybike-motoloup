import mark from "./holly-mark.svg";

export function Brand() {
	return (
		<span className={"brand"}>
			<img src={mark} width={64} height={64} alt={""}/>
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
