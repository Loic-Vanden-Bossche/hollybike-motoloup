import {
	useEffect, useState,
} from "preact/hooks";
import {
	readLine, Step,
} from "../../club/routePlan";
import {
	Branch, label, letter,
} from "./model";

type Path = {
	id: number;
	points: number[][];
};

// Fit all approaches once so switching branches never changes the scale.
function projection(paths: Path[]) {
	let west = 180, east = -180, south = 90, north = -90;
	for (const { points } of paths) {
		for (const [x, y] of points) {
			west = Math.min(west, x);
			east = Math.max(east, x);
			north = Math.max(north, y);
			south = Math.min(south, y);
		}
	}
	const ratio = Math.cos((north + south) * Math.PI / 360);
	const zoom = Math.min(496 / ((east - west) * ratio), 194 / (north - south), 1e8);
	return ([x, y]: number[]) => [280 + (x - (west + east) / 2) * ratio * zoom, 130 - (y - (south + north) / 2) * zoom].map(Math.round);
}

export function DepartureMap({
	branches, steps, common, active,
}: {
	branches: Branch[];
	steps: Step[];
	common?: number | null;
	active?: number;
}) {
	const [paths, setPaths] = useState<Path[]>();
	const ids = Array.from(new Set([...branches.map(b => b.step), ...common ? [common] : []]));
	const files = JSON.stringify(ids.map(id => steps.find(s => s.id === id)?.journey.file));
	useEffect(() => {
		const controller = new AbortController();
		setPaths(undefined);
		async function load() {
			const results: Path[] = [];
			// Limit downloads and don’t keep the full geometry of every stage in memory.
			for (const id of ids) {
				if (controller.signal.aborted) { return; }
				const step = steps.find(s => s.id === id);
				if (!step?.journey.file) { continue; }
				try {
					const { points } = await readLine(step, controller.signal);
					const interval = Math.ceil(points.length / 900);
					results.push({
						id,
						points: points.filter((_, i) => i % interval === 0 || i === points.length - 1),
					});
				} catch { /* Leave a missing track visible in the legend. */ }
			}
			if (!controller.signal.aborted) { setPaths(results); }
		}
		void load();
		return () => controller.abort();
	}, [ids.join(), files]);
	if (!paths) { return <small role="status">Chargement des tracés…</small>; }
	if (!paths.length) { return <small>Tracés indisponibles. Retrouvez les horaires ci-dessous.</small>; }
	const xy = projection(paths);
	const current = branches.find(b => b.id === active);
	const missing = ids.filter(id => !paths.some(p => p.id === id));
	const ordered = [...paths].sort((a, b) => Number(a.id === current?.step) - Number(b.id === current?.step));
	const starts = new Map<string, Branch[]>();
	for (const branch of branches) {
		const path = paths.find(p => p.id === branch.step);
		if (!path) { continue; }
		const key = xy(path.points[0]).join();
		starts.set(key, [...starts.get(key) ?? [], branch]);
	}
	return (
		<figure className="hb-list">
			<svg viewBox="0 0 560 260" role="img" aria-label="Tracés des départs et de l’étape commune" className="rounded-2xl bg-base w-full">
				{ ordered.map(path =>
					<polyline
						key={path.id} fill="none" stroke="currentColor" strokeLinejoin="round" strokeLinecap="round"
						className={path.id === current?.step ? "text-teal" : path.id === common ? "text-copper" : "text-sapphire"}
						strokeDasharray={path.id === common ? "8 7" : undefined}
						strokeWidth={path.id === current?.step ? 5 : 3.5}
						points={path.points.map(p => xy(p).join()).join(" ")}
					/>) }
				{ Array.from(starts).map(([key, group]) =>
					<g key={key} transform={`translate(${key})`}>
						<title>{ group.map(label).join(" · ") }</title>
						<circle r="19" fill="currentColor" className={group.includes(current!) ? "text-teal" : "text-sapphire"}/>
						<text textAnchor="middle" y="6" fill="rgb(var(--color-mantle))" fontWeight="bold" fontSize="18">
							{ group.length <= 2 ? group.map(b => letter(b.id)).join(" ") : group.length }
						</text>
					</g>) }
			</svg>
			<figcaption className="hb-sub">
				Aperçu des départs{ common && " · Étape commune en pointillés" }
				{ missing.length > 0 && ` · ${missing.length} tracé(s) indisponible(s)` }
			</figcaption>
		</figure>
	);
}
