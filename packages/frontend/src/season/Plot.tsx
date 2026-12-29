import { shown } from "./model";

export type Curve = {
	name: string;
	points: {
		x: number;
		y?: number | null;
	}[];
};

// Missing observations terminate the stroke, even if a later sensor reconnects.
export function Plot({
	curves,
	label,
	unit,
	start,
	end,
}: {
	curves: Curve[];
	label: string;
	unit: string;
	start: string;
	end: string;
}) {
	const points = curves.flatMap(c => c.points);
	const values = points.map(p => p.y).filter((y): y is number => y != null);
	if (!values.length) {
		return <p>Non mesuré</p>;
	}
	const min = Math.min(...values),
		max = Math.max(...values);
	const from = Math.min(...points.map(p => p.x)),
		to = Math.max(...points.map(p => p.x));
	const x = (value: number) => 10 + (value - from) * 720 / Math.max(1, to - from);
	const y = (value: number) => max === min ? 95 : 170 - (value - min) * 150 / (max - min);
	return (
		<figure className="hb-item">
			<figcaption className="hb-between">
				<strong>{ label }</strong>
				<small>
					{ shown(min, unit) } – { shown(max, unit) }
				</small>
			</figcaption>
			<svg viewBox="0 0 740 190" role="img" aria-label={label} className="w-full">
				{ [
					20,
					70,
					120,
					170,
				].map(row =>
					<path key={row} d={`M10 ${row}H730`} stroke="currentColor" opacity={0.14} />) }
				{ curves.map((curve, i) => {
					let connected = false;
					const commands = curve.points.map((p) => {
						if (p.y == null) {
							connected = false;
							return "";
						}
						const cmd = connected ? "L" : "M";
						connected = true;
						const pos = `${x(p.x).toFixed(2)} ${y(p.y).toFixed(2)}`;
						return cmd === "M" ? `M${pos}l0.01 0` : `L${pos}`;
					});
					return (
						<path
							key={i}
							d={commands.join("")}
							stroke="currentColor"
							fill="none"
							strokeWidth="3"
							strokeLinecap="round"
							strokeLinejoin="round"
							strokeDasharray={i ? "7 6" : undefined}
							className={i ? "text-peach" : "text-teal"}
						/>
					);
				}) }
			</svg>
			<div className="hb-between">
				<small>{ start }</small>
				<small>{ end }</small>
			</div>
			{ curves.map((curve, i) =>
				<div key={i} className={i ? "text-peach" : "text-teal"}>
					<span aria-hidden="true" className={`inline-block w-6 align-middle border-t-2 ${i ? "border-dashed" : "border-solid"}`} /> { curve.name }
				</div>) }
		</figure>
	);
}
