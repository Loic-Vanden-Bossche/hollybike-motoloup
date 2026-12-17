import Map, {
	Layer, Source,
} from "react-map-gl/mapbox";
import "mapbox-gl/dist/mapbox-gl.css";
import {
	useEffect, useState,
} from "preact/hooks";
import type { GeoJSONSourceSpecification } from "mapbox-gl";
import { useTheme } from "../theme/context.tsx";
import { Button } from "../components/Button/Button.tsx";

type GeoJSON = Exclude<GeoJSONSourceSpecification["data"], string | undefined>;
type Position = number[];

const accessToken = import.meta.env.VITE_MAPBOX_KEY;

function lines(data: GeoJSON | null): Position[][] {
	switch (data?.type) {
		case "FeatureCollection": return data.features.flatMap(lines);
		case "Feature": return lines(data.geometry);
		case "GeometryCollection": return data.geometries.flatMap(lines);
		case "MultiLineString": return data.coordinates;
		case "LineString": return [data.coordinates];
		default: return [];
	}
}

// Use the same coordinates for fitting the map and for the schematic preview.
function track(data: GeoJSON) {
	const segments = lines(data).filter(line => line.length > 1);
	let west = Infinity, south = Infinity, east = -Infinity, north = -Infinity;
	for (const segment of segments) {
		for (const [x, y] of segment) {
			if (!Number.isFinite(x) || !Number.isFinite(y)) { throw new Error("Coordonnées invalides"); }
			west = Math.min(west, x);
			south = Math.min(south, y);
			east = Math.max(east, x);
			north = Math.max(north, y);
		}
	}
	if (!segments.length) { throw new Error("Tracé vide"); }
	const ratio = Math.cos((south + north) * Math.PI / 360);
	const scale = Math.min(780 / ((east - west) * ratio), 360 / (north - south), 1e8);
	const point = ([x, y]: Position) => ({
		cx: 450 + (x - (west + east) / 2) * ratio * scale,
		cy: 240 - (y - (south + north) / 2) * scale,
	});
	const bounds: [number, number, number, number] = [
		west,
		south,
		east,
		north,
	];
	return {
		data,
		bounds,
		segments,
		point,
	};
}

export function TrackMap({
	file, loading,
}: {
	file?: string,
	loading: boolean
}) {
	const {
		dark, palette,
	} = useTheme();
	const [route, setRoute] = useState<ReturnType<typeof track>>();
	const [error, setError] = useState(false);
	const [fallback, setFallback] = useState(!accessToken);
	const [retry, setRetry] = useState(0);

	useEffect(() => {
		const controller = new AbortController();
		setRoute(undefined);
		setError(false);
		setFallback(!accessToken);
		if (file) {
			fetch(file, { signal: controller.signal }).then(async (res) => {
				if (!res.ok) { throw new Error("Fichier indisponible"); }
				const result = track(await res.json());
				if (!controller.signal.aborted) { setRoute(result); }
			}).catch(() => { if (!controller.signal.aborted) { setError(true); } });
		}
		return () => controller.abort();
	}, [file, retry]);

	if (!route) {
		return (
			<div role={"status"} className={"ui-glass-panel grid justify-items-center gap-4 py-10"}>
				{ loading || file && !error ? "Chargement du tracé…" : "Tracé indisponible" }
				{ error && <Button tone={"secondary"} onClick={() => setRetry(n => n + 1)}>Réessayer</Button> }
			</div>
		);
	}

	const {
		segments, point,
	} = route;
	const last = segments[segments.length - 1];
	return (
		<div className={"ui-glass-panel overflow-hidden relative min-h-80 grow"}>
			{ fallback ?
				<div className={"grid place-items-center py-6"}>
					<svg className={"w-full max-h-[58dvh] text-blue"} viewBox={"0 0 900 480"} role={"img"} aria-label={"Aperçu du tracé"}>
						{ segments.map((segment, i) =>
							<polyline
								key={i} className={"ride-line"} pathLength="1" stroke={"currentColor"} strokeLinecap={"round"} strokeLinejoin={"round"}
								strokeWidth={7} fill={"none"} points={segment.map((p) => {
									const {
										cx, cy,
									} = point(p);
									return `${cx.toFixed(1)},${cy.toFixed(1)}`;
								}).join(" ")}
							/>) }
						<circle {...point(segments[0][0])} r={13} fill={"currentColor"}/>
						<circle {...point(last[last.length - 1])} r={11} fill={"rgb(var(--color-copper))"} stroke={"rgb(var(--color-mantle))"} strokeWidth={4}/>
					</svg>
					<p className={"text-sm text-subtext-0 text-center px-3"}>Aperçu du tracé · fond de carte indisponible</p>
				</div> :
				<Map
					key={file} initialViewState={{
						bounds: route.bounds,
						fitBoundsOptions: {
							padding: 46,
							maxZoom: 16,
						},
					}}
					style={{
						position: "absolute",
						inset: 0,
					}}
					mapLib={import("mapbox-gl")}
					mapStyle={`mapbox://styles/mapbox/navigation-${dark ? "night" : "day"}-v1`}
					mapboxAccessToken={accessToken}
					onLoad={(e) => { e.target.setLanguage("fr"); }}
					onError={(e) => { if (!("sourceId" in e)) { setFallback(true); } }}
				>
					<Source id="tracks" type="geojson" data={route.data}>
						<Layer
							id="track" type="line" layout={{
								"line-join": "round",
								"line-cap": "round",
							}} paint={{
								"line-color": palette.charts.sapphire,
								"line-width": 5,
							}}
						/>
					</Source>
				</Map> }
		</div>
	);
}
