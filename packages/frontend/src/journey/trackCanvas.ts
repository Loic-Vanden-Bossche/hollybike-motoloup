import type {
	ClubMaps, MapColors,
} from "../theme/palette";
import type {
	GeoJSON, Position,
} from "geojson";
import rendererUrl from "../../../app/assets/ride_map/maplibre-gl.js?url";
import styleUrl from "../../../app/assets/ride_map/cartography.js?url";
import terrainUrl from "./terrain.txt?url&no-inline";
import licenseUrl from "../../../app/assets/ride_map/maplibre-license.txt?url&no-inline";
import "../../../app/assets/ride_map/maplibre-gl.css";

// The same pinned distribution and cartography ship inside Android's WebView.
// Load the classic scripts only when a journey is opened, once per document.
export type MapView = {
	addSource(id: string, source: object): void;
	addLayer(layer: object, before?: string): void;
	getSource(id: string): { setData(data: GeoJSON): void };
	easeTo(settings: object): void;
	on(event: "click", handler: (e: {
		lngLat: {
			lng: number;
			lat: number
		}
	}) => void): void;
	on(event: string, handler: (e: { sourceId?: string }) => void): void,
	addImage(name: string, image: ImageData, options?: { pixelRatio: number }): void,
	remove(): void
};

declare const maplibregl: { Map: new (options: Record<string, unknown>) => MapView };
declare function setRideClub(colors: MapColors | undefined, root: HTMLElement, light: boolean): void;
declare function rideStyle(light: boolean, points: Position[]): { sources: { route: { data: GeoJSON }}};
declare function ripples(): ImageData;

const scripts = new Map<string, Promise<void>>();
function loadScript(url: string) {
	const pending = scripts.get(url);
	if (pending) { return pending; }
	const promise = new Promise<void>((resolve, reject) => {
		const script = document.createElement("script");
		script.src = url;
		script.onload = () => resolve();
		script.onerror = () => {
			scripts.delete(url);
			script.remove();
			reject(new Error("Moteur de carte indisponible"));
		};
		document.head.append(script);
	});
	scripts.set(url, promise);
	return promise;
}

export async function showTrack(
	container: HTMLElement,
	track: {
		bounds: [number, number, number, number],
		segments: Position[][]
	},
	dark: boolean,
	maps: ClubMaps | undefined,
	signal: AbortSignal,
	onFailure: () => void,
	onReady?: (map: MapView) => void,
) {
	await Promise.all([loadScript(rendererUrl), loadScript(styleUrl)]);
	if (signal.aborted) { return; }
	setRideClub(dark ? maps?.dark : maps?.light, container, !dark);
	const style = rideStyle(!dark, []);
	style.sources.route.data = {
		type: "MultiLineString",
		coordinates: track.segments,
	};
	const map = new maplibregl.Map({
		container,
		style,
		bounds: track.bounds,
		fitBoundsOptions: {
			padding: 46,
			maxZoom: 16,
		},
		maxZoom: 18,
		renderWorldCopies: false,
		attributionControl: {
			compact: true,
			customAttribution: [`<a href="${licenseUrl}" target="_blank" rel="noopener">MapLibre</a>`, `<a href="${terrainUrl}" target="_blank" rel="noopener">Relief © Mapzen</a>`],
		},
	});
	const timeout = window.setTimeout(onFailure, 20000);
	signal.addEventListener("abort", () => {
		window.clearTimeout(timeout);
		map.remove();
	}, { once: true });
	map.on("style.load", () => {
		map.addImage("ripples", ripples(), { pixelRatio: 2 });
		map.addImage("clearance", new ImageData(16, 16));
	});
	map.on("load", () => {
		window.clearTimeout(timeout);
		if (!signal.aborted) { onReady?.(map); }
	});
	map.on("error", ({ sourceId }) => {
		// Optional elevation tiles must not take down the base map.
		if (!signal.aborted && sourceId !== "shading") { onFailure(); }
	});
}
