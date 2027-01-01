import type {
	GeoJSON, Position,
} from "geojson";
import {
	useEffect, useRef, useState,
} from "preact/hooks";
import { useTheme } from "../theme/context.tsx";
import { Button } from "../components/Button/Button.tsx";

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
			if (!Number.isFinite(x) || !Number.isFinite(y) || Math.abs(x) > 180 || Math.abs(y) > 90) { throw new Error("Coordonnées invalides"); }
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
	const canvas = useRef<HTMLDivElement>(null);
	const [route, setRoute] = useState<ReturnType<typeof track>>();
	const [error, setError] = useState(false);
	const [fallback, setFallback] = useState(false);
	const [retry, setRetry] = useState(0);

	useEffect(() => {
		const controller = new AbortController();
		setRoute(undefined);
		setError(false);
		setFallback(false);
		if (file) {
			fetch(file, { signal: controller.signal }).then(async (res) => {
				if (!res.ok) { throw new Error("Fichier indisponible"); }
				const result = track(await res.json());
				if (!controller.signal.aborted) { setRoute(result); }
			}).catch(() => { if (!controller.signal.aborted) { setError(true); } });
		}
		return () => controller.abort();
	}, [file, retry]);

	useEffect(() => {
		const container = canvas.current;
		if (!container || !route || fallback) { return; }
		const controller = new AbortController();
		const fail = () => { if (!controller.signal.aborted) { setFallback(true); } };
		import("./trackCanvas.ts").then(({ showTrack }) =>
			showTrack(container, route, dark, palette.maps, controller.signal, fail)).catch(fail);
		return () => controller.abort();
	}, [
		route,
		dark,
		palette,
		fallback,
	]);

	if (!route) {
		return (
			<div role={"status"} className={"ui-glass-panel grid justify-items-center gap-4 py-10"}>
				{ loading || file && !error ? "Chargement du tracé…" : "Tracé indisponible" }
				{ error && <Button tone={"secondary"} onClick={() => setRetry(n => n + 1)}>Réessayer</Button> }
			</div>
		);
	}

	return (
		<div className={"ui-glass-panel overflow-hidden relative min-h-80 grow"}>
			{ fallback ?
				<TrackPreview coordinates={route.segments} retry={() => setFallback(false)}/> :
				<div
					ref={canvas} style={{
						position: "absolute",
						inset: 0,
					}} aria-label={"Carte du trajet"}
				/> }
		</div>
	);
}

export function TrackPreview({
	coordinates, retry,
}: {
	coordinates: Position[][];
	retry: () => void;
}) {
	const {
		segments, point,
	} = track({
		type: "MultiLineString",
		coordinates,
	});
	const last = segments[segments.length - 1];
	return (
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
			<Button tone={"secondary"} onClick={retry}>Réessayer la carte</Button>
		</div>
	);
}
