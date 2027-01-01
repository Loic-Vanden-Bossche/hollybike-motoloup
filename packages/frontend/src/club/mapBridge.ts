import type { ClubMaps } from "../theme/palette";
import { activityOf } from "./activities";
import { toast } from "react-toastify";
import {
	api, apiResponseRaw, apiRaw,
} from "../utils/useApi";
import {
	base64, picture, problem,
} from "./shared";

export type Point = number[];
export type Screen = Window & {
	onAddToCollection?: (place: {
		name: string;
		point: Point
	}) => void;
	flutter_inappwebview: { callHandler: (channel: string, command: string, input: any) => Promise<unknown> };
	openRide: (track: object, options: object) => boolean;
	rideMemory: (key?: string) => Promise<void>;
	syncMemories: (data: object) => void;
	openRoadbook: (options: object) => boolean;
	openFuel: (track: { points: Point[] }, options: object) => boolean;
	openWeather: (plan: object, options: object) => boolean;
	fuelPosition: (point: Point | null) => void;
};
export function themeOptions(frame: Window, day: boolean, maps?: ClubMaps) {
	for (const a of frame.document.links) {
		a.target = "_blank";
		a.rel = "noopener noreferrer";
	}
	return {
		day,
		...maps,
		palette: day ? maps?.light : maps?.dark,
		reduced: matchMedia("(prefers-reduced-motion: reduce)").matches,
	};
}

export function stored(key: string) {
	try {
		return JSON.parse(localStorage.getItem(key) ?? "null");
	} catch {
		return null;
	}
}
export function keep(key: string, value: unknown) {
	try {
		localStorage.setItem(key, JSON.stringify(value));
		return true;
	} catch {
		return false;
	}
}
function pickPhoto(camera: boolean) {
	return new Promise<File | undefined>((resolve) => {
		const input = document.createElement("input");
		input.type = "file";
		input.accept = "image/png,image/jpeg,image/webp";
		if (camera) {
			input.capture = "environment";
		}
		input.onchange = () => resolve(input.files?.[0]);
		input.oncancel = () => resolve(undefined);
		input.click();
	});
}

export async function places(data: {
	op: string;
	point?: Point;
	after: number;
	id: number;
	post: number;
	change: object;
	camera: boolean;
}) {
	const url = "/places";
	try {
		if (data.op === "directions") {
			const [lon, lat] = data.point ?? [];
			if (!Number.isFinite(lon) || !Number.isFinite(lat) || Math.abs(lon) > 180 || Math.abs(lat) > 85) {
				return null;
			}
			window.open(`https://www.google.com/maps/dir/?api=1&destination=${lat},${lon}`, "_blank", "noopener,noreferrer");
			return true;
		}
		if (data.op === "locations") {
			const result = await api(`${url}/locations`);
			return result.data ?? { error: problem(result.status) };
		}
		if (data.op === "pick") {
			const file = await pickPhoto(data.camera);
			return file ? { photo: await picture(file) } : { cancelled: true };
		}
		if (data.op === "photo") {
			const response = await apiResponseRaw(`${url}/${Number(data.id)}/photos/${Number(data.post)}`);
			if (!response.ok) {
				return { error: problem(response.status) };
			}
			return await base64(await response.blob());
		}
		const response =
			data.op === "write" ?
				await api(url, {
					method: "POST",
					body: data.change,
				}) :
				await api(data.op === "list" ? `${url}?after=${Number(data.after)}` : `${url}/${Number(data.id)}`);
		return response.status === 204 ? { deleted: true } : response.data ?? { error: problem(response.status) };
	} catch {
		return { error: "Fichier illisible ou connexion interrompue." };
	}
}

// Retain the completed phases if attaching a published route fails.
export function publisher(association: number, event?: number) {
	let pending:
		| {
			file: string;
			id: number;
			uploaded: boolean;
		} |
		undefined;
	return async (feature: {
		properties: {
			name: string;
			activity?: string
		}
	}) => {
		const file = JSON.stringify(feature);
		const { name } = feature.properties;
		if (!pending || pending.file !== file) {
			const created = await api<{ id: number }>("/journeys", {
				method: "POST",
				body: {
					name,
					association,
				},
			});
			if (!created.data) {
				toast.error(problem(created.status));
				return false;
			}
			pending = {
				file,
				id: created.data.id,
				uploaded: false,
			};
		}
		const { id } = pending;
		if (!pending.uploaded) {
			const body = new FormData();
			body.append("file", new Blob([file], { type: "application/geo+json" }), "roadbook.geojson");
			const result = await apiRaw(`/journeys/${id}/file`, undefined, {
				method: "POST",
				body,
			});
			if (result.status !== 200) {
				if ([
					400,
					413,
					415,
					422,
				].includes(result.status)) {
					await api(`/journeys/${id}`, { method: "DELETE" });
					pending = undefined;
				}
				toast.error("Import interrompu. Vérifiez la bibliothèque avant de réessayer.");
				return false;
			}
			pending.uploaded = true;
		}
		if (event) {
			const result = await api(`/events/${event}/journey-steps`, {
				method: "POST",
				body: {
					journey_id: id,
					activity: activityOf(feature.properties.activity),
					name,
				},
			});
			if (result.status !== 200) {
				toast.error("Tracé disponible dans la bibliothèque. Vérifiez les étapes de la sortie.");
				return false;
			}
		}
		return id;
	};
}

export function fuelBridge(
	frame: Screen,
	key: string,
	close: () => void,
	stepId?: number,
	choose?: (place: object) => void,
) {
	const stations = new Map<number, Point>();
	const locate = () => {
		if (!navigator.geolocation) {
			toast.error("Localisation indisponible sur cet appareil.");
			return;
		}
		navigator.geolocation.getCurrentPosition(
			({ coords }) => frame.fuelPosition([coords.longitude, coords.latitude]),
			() => {
				frame.fuelPosition(null);
				toast.info("Position indisponible. Autorisez la localisation ou choisissez une étape.");
			},
			{ timeout: 12000 },
		);
	};
	frame.flutter_inappwebview = {
		callHandler: async (channel, command, data) => {
			if (channel !== "fuel") {
				return null;
			}
			switch (command) {
				case "back":
					return close();
				case "locate":
					return locate();
				case "preferences":
					return keep(key, data);
				case "cached":
					return null;
				case "groupRange":
					return stepId ?
						(
							await api("/fuel/range", {
								method: "POST",
								body: {
									...data,
									stepId,
								},
							})
						).data :
						null;
				case "route":
					return (
						await api("/fuel/route", {
							method: "POST",
							body: data,
						})
					).data;
				case "stations": {
					const result = await api<{
						stations: {
							id: number;
							point: Point;
						}[];
					}>("/fuel/stations", {
						method: "POST",
						body: { centers: data },
					});
					if (result.data) {
						stations.clear();
						for (const s of result.data.stations) {
							stations.set(s.id, s.point);
						}
					}
					return result.data ?? null;
				}
				case "navigate":
				case "pick": {
					const point = stations.get(data.id);
					if (!point) {
						return false;
					}
					if (command === "pick") {
						choose?.({
							name: data.name,
							point,
						});
						return true;
					}
					const target = encodeURIComponent(`${point[1]},${point[0]}`);
					window.open(
						data.app === "waze" ?
							`https://www.waze.com/ul?ll=${target}&navigate=yes` :
							`https://www.google.com/maps/dir/?api=1&travelmode=driving&destination=${target}`,
						"_blank",
						"noopener,noreferrer",
					);
					return true;
				}
				default:
					return null;
			}
		},
	};
	return locate;
}
