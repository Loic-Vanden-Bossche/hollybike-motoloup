export function Brand() {
	return (
		<span className={"brand"}>
			<svg viewBox={"0 0 48 48"} aria-hidden={"true"}>
				<rect width={48} height={48} rx={15} fill={"currentColor"}/>
				<circle cx={34} cy={13} r={4} fill={"#ffbd67"}/>
				<path d={"M6 32L19 12L27 25L31 20L42 35H29L19 20L11 32Z"} fill={"var(--on-action)"}/>
			</svg>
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
