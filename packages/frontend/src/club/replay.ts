import type { Line } from "./routePlan";
import { nearby } from "./routePlan";
import type { TEventParticipation } from "../types/TEventParticipation";
import type { TEventImage } from "../types/TEventImage";
import type { TList } from "../types/TList";
import { api } from "../utils/useApi";
import { picture } from "./shared";
import type {
	Point, Screen,
} from "./mapBridge";

type Photo = TEventImage & {
	position?: {
		latitude: number;
		longitude: number
	}
};
async function pages<T>(path: string, signal: AbortSignal) {
	const list: T[] = [];
	for (let i = 0; ; i++) {
		const { data } = await api<TList<T>>(`${path }&page=${ i }&per_page=50`, { signal });
		if (!data || !data.data.length) { break; }
		list.push(...data.data);
		if (i + 1 >= data.total_page) { break; }
	}
	return list;
}
async function timed(url: string, signal: AbortSignal) {
	const result = await fetch(url, {
		signal,
		credentials: "omit",
		referrerPolicy: "no-referrer",
	});
	if (!result.ok) { throw Error(); }
	const data = await result.json();
	const feature = data.features?.find((f: any) => f.geometry?.type === "LineString") ?? data;
	const stamps = feature.properties?.coordTimes;
	if (!Array.isArray(stamps)) { return []; }
	const path: Point[] = [];
	for (const [i, [lon, lat]] of feature.geometry.coordinates.entries()) {
		const time = Date.parse(stamps[i]);
		if (
			Number.isFinite(time) &&
			Number.isFinite(lon) &&
			Number.isFinite(lat) &&
			(!path.length || path[path.length - 1][2] < time)
		) {
			path.push([
				lon,
				lat,
				time,
			]);
		}
	}
	return path.length > 1 ? path : [];
}
export function attachMemories(frame: Screen, points: Point[], event: number, step: number) {
	const media = new Map<string, string>();
	const ctl = new AbortController();
	const { signal } = ctl;
	frame.addEventListener("pagehide", () => ctl.abort(), { once: true });
	const send = (data: object) => {
		if (!signal.aborted) { frame.syncMemories(data); }
	};
	const root = `/events/${ event}`;
	async function prepare() {
		const [
			photos,
			geo,
			members,
		] = await Promise.all([
			pages<Photo>(`/events/images?id_event=eq:${ event}`, signal),
			api<Photo[]>(`${root }/images/geolocated`, { signal }),
			pages<TEventParticipation>(`${root }/participations?sort=username.asc`, signal),
		]);
		if (signal.aborted) { return; }
		const album = new Map(photos.map(p => [p.id, p]));
		const notices = (geo.data ?? []).map((p) => {
			album.set(p.id, p);
			return {
				kind: "photo",
				place: String(p.id),
				points: [[p.position!.longitude, p.position!.latitude]],
				start: 0,
				updated: 0,
				details: "",
			};
		});
		const stops = new Map(nearby(points, notices, 0, 1).map(({
			notice, at,
		}) => [notice.place, at / points[points.length - 1][2]]));
		send({
			photos: Array.from(album.values(), (p) => {
				const key = `p${ p.id}`;
				media.set(key, p.url);
				return {
					key,
					stop: stops.get(String(p.id)) ?? null,
				};
			}),
			people: members.map((m) => {
				const { id } = m.user;
				const file = m.stepJourneys?.find(s => s.stepId === step)?.journey?.file;
				if (file) { media.set(`t${ id}`, file); }
				if (m.user.profile_picture) { media.set(`a${ id}`, m.user.profile_picture); }
				return {
					name: m.user.username,
					id,
					avatar: !!m.user.profile_picture,
					deferred: !!file,
				};
			}),
			loaded: true,
		});
	}
	frame.rideMemory = async (key) => {
		if (!key) {
			try {
				await prepare();
			} catch {
				send({ loaded: true });
			}
			return;
		}
		const url = media.get(key);
		if (!url) { return; }
		if (key.startsWith("t")) {
			const path = await timed(url, signal).catch(() => []);
			send({
				id: Number(key.slice(1)),
				path,
			});
			return;
		}
		try {
			const res = await fetch(url, {
				signal,
				credentials: "omit",
				referrerPolicy: "no-referrer",
			});
			if (!res.ok) { throw Error(); }
			const blob = await res.blob();
			send({
				key,
				image: await picture(new File([blob], "photo", { type: blob.type })),
			});
		} catch {
			send({
				key,
				image: null,
			});
		}
	};
}
export function replayTrack({
	feature, points,
}: Line) {
	const coords = feature.geometry?.coordinates;
	const metrics = [];
	if (coords?.length === points.length && coords.every((p: Point) => Number.isFinite(p[2]))) {
		let j = 1;
		const values = Array.from({ length: 241 }, (_, i) => {
			const d = points[points.length - 1][2] * i / 240;
			while (j < points.length - 1 && points[j][2] < d) { j++; }
			const f = (d - points[j - 1][2]) / (points[j][2] - points[j - 1][2]);
			return coords[j - 1][2] * (1 - f) + coords[j][2] * f;
		});
		metrics.push({
			label: "Altitude",
			unit: "m",
			palette: 0,
			values,
		});
	}
	return {
		points,
		metrics,
	};
}
