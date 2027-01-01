import {
	useEffect, useRef, useState,
} from "preact/hooks";
import { useTheme } from "../theme/context";
import type { MapView } from "../journey/trackCanvas";
import type {
	Lines, Point,
} from "./model";

function frame(lines: Lines, places: Point[]) {
	let w = 180,
		s = 90,
		e = -180,
		n = -90;
	for (const line of [...lines, places]) {
		for (const [x, y] of line) {
			w = Math.min(w, x);
			e = Math.max(e, x);
			s = Math.min(s, y);
			n = Math.max(n, y);
		}
	}
	if (w > e) { return; }
	const ratio = Math.max(0.08, Math.cos((s + n) * Math.PI / 360));
	const scale = Math.min(532 / Math.max(0.002, (e - w) * ratio), 216 / Math.max(0.002, n - s));
	return {
		bounds: [
			w,
			s,
			e,
			n,
		] as [number, number, number, number],
		project: ([x, y]: Point) =>
			[300 + (x - (e + w) / 2) * scale * ratio, 140 - (y - (s + n) / 2) * scale].map(Math.round),
	};
}
type Props = {
	current?: Lines;
	others?: Lines;
	places?: Point[];
	focus?: Point;
	title: string;
	still?: boolean;
	alternate?: string;
	onPick?: (point: Point) => void;
};
function update(map: MapView, props: Props) {
	map.getSource("route").setData({
		type: "MultiLineString",
		coordinates: props.current ?? [],
	});
	map.getSource("alternatives").setData({
		type: "MultiLineString",
		coordinates: props.others ?? [],
	});
	map.getSource("landmarks").setData({
		type: "MultiPoint",
		coordinates: props.places ?? [],
	});
	map.getSource("highlight").setData({
		type: "MultiPoint",
		coordinates: props.focus ? [props.focus] : [],
	});
}
export function Comparison(props: Props) {
	const {
		current = [], others = [], places = [], title, alternate, focus,
	} = props;
	const container = useRef<HTMLDivElement>(null);
	const layer = useRef<MapView | null>(null);
	const last = useRef(props);
	last.current = props;
	const [offline, fail] = useState(false);
	const {
		dark, palette,
	} = useTheme();
	const fit = frame([...current, ...others], places);
	const extent = fit?.bounds.join(",");
	useEffect(() => {
		if (!fit || props.still || offline || !container.current) { return; }
		const node = container.current;
		const request = new AbortController();
		const bad = () => {
			if (!request.signal.aborted) { fail(true); }
		};
		import("../journey/trackCanvas")
			.then(({ showTrack }) =>
				showTrack(node, {
					bounds: fit.bounds,
					segments: current,
				}, dark, palette.maps, request.signal, bad, (map) => {
					try {
						map.addSource("alternatives", {
							type: "geojson",
							data: {
								type: "MultiLineString",
								coordinates: [],
							},
						});
						map.addLayer(
							{
								id: "alternatives",
								type: "line",
								source: "alternatives",
								paint: {
									"line-width": 4,
									"line-color": palette.charts.sapphire,
									"line-dasharray": [2, 1.6],
								},
							},
							"routeShade",
						);
						for (const id of ["landmarks", "highlight"]) {
							map.addSource(id, {
								type: "geojson",
								data: {
									type: "MultiPoint",
									coordinates: [],
								},
							});
							map.addLayer({
								id,
								type: "circle",
								source: id,
								paint: {
									"circle-radius": id === "highlight" ? 11 : 6,
									"circle-color": id === "highlight" ? palette.charts.copper : palette.charts.teal,
									"circle-stroke-width": 2,
									"circle-stroke-color": palette.charts.mantle,
								},
							});
						}
						map.on("click", ({ lngLat }) => last.current.onPick?.([lngLat.lng, lngLat.lat]));
						layer.current = map;
						update(map, last.current);
					} catch {
						bad();
					}
				}))
			.catch(bad);
		return () => {
			request.abort();
			layer.current = null;
		};
	}, [
		extent,
		props.still,
		dark,
		palette,
		offline,
	]);
	useEffect(() => {
		if (layer.current) { update(layer.current, props); }
	}, [
		current,
		others,
		places,
		focus,
	]);
	useEffect(() => {
		if (focus) {
			layer.current?.easeTo({
				center: focus,
				duration: 0,
			});
		}
	}, [focus?.join()]);
	if (!fit) { return <p className="hb-sub">Aucun tracé disponible.</p>; }
	return (
		<figure className="hb-list">
			{ props.still || offline ?
				<svg className="rounded-2xl bg-base w-full" viewBox="0 0 600 280" role="img" aria-label="Aperçu des tracés">
					{ [...others, ...current].map((line, i) =>
						<polyline
							key={i}
							points={line
								.filter((_, k) => k % Math.max(1, Math.ceil(line.length / 1800)) === 0 || k === line.length - 1)
								.map(p => fit.project(p).join())
								.join(" ")}
							fill="none"
							stroke="currentColor"
							strokeLinejoin="round"
							strokeLinecap="round"
							className={i < others.length ? "text-sapphire" : "text-teal"}
							strokeDasharray={i < others.length ? "8 7" : undefined}
							strokeWidth={i < others.length ? 3 : 5}
						/>) }
					{ places.map((point, i) =>
						<g key={i} transform={`translate(${fit.project(point).join()})`}>
							<circle r="13" fill="rgb(var(--color-teal))" stroke="rgb(var(--color-base))" strokeWidth="2" />
							<text textAnchor="middle" y="5" fontSize="14" fontWeight="bold" fill="rgb(var(--color-mantle))">
								{ i + 1 }
							</text>
						</g>) }
					{ focus &&
						<circle
							r="10"
							transform={`translate(${fit.project(focus).join()})`}
							fill="rgb(var(--color-copper))"
							stroke="rgb(var(--color-mantle))"
							strokeWidth="3"
						/> }
				</svg> :
				<div
					className="relative overflow-hidden rounded-2xl bg-base"
					style={{ height: "clamp(15rem, 34dvh, 27rem)" }}
				>
					<div className="absolute inset-0" ref={container} aria-label={title} />
				</div> }
			<figcaption className="hb-row text-xs font-semibold">
				<span className="hb-row text-teal">
					<i className="w-6 border-t-2" />
					{ title }
				</span>
				{ !!others.length &&
					<span className="hb-row text-sapphire">
						<i className="w-6 border-t-2 border-dashed" />
						{ alternate ?? "Autres tracés" }
					</span> }
				{ !props.still && offline &&
					<button type="button" className="underline" onClick={() => fail(false)}>
						Aperçu · Réessayer la carte
					</button> }
			</figcaption>
		</figure>
	);
}
