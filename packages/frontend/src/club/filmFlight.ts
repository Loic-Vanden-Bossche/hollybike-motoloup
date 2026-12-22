import type { Point } from "./mapBridge";
import { measured } from "./routePlan";

export const clamp = (x: number) => Math.min(1, Math.max(0, x));
export function ease(x: number) {
	const k = clamp(x);
	return k * k * (3 - 2 * k);
}
export const end = (line: Point[]) => line[line.length - 1][2];
export const world = (x: number, y: number) => [(x + 180) / 360, (1 - Math.asinh(Math.tan(y * Math.PI / 180)) / Math.PI) / 2];
export function lineFrom(raw: string, recorded: boolean) {
	const data = JSON.parse(raw);
	const feature = data.features?.find((f: any) => f.geometry?.type === "LineString") ?? data;
	const line = feature.geometry ?? feature;
	if (line.type !== "LineString") {
		throw Error();
	}
	const coords: Point[] = line.coordinates;
	let points: Point[];
	if (recorded) {
		const times = feature.properties?.coordTimes;
		if (!Array.isArray(times) || times.length !== coords.length || times.length < 2) {
			throw Error();
		}
		let last = -Infinity;
		points = coords.map(([x, y], i) => {
			const time = Date.parse(times[i]);
			if (!Number.isFinite(time) || time < last) {
				throw Error();
			}
			last = time;
			return [
				x,
				y,
				time,
			];
		});
		if (end(points) === points[0][2]) {
			throw Error();
		}
	} else {
		points = measured(coords);
	}
	const stride = Math.ceil(points.length / 1000);
	return points
		.filter((_, i) => !(i % stride) || i === points.length - 1)
		.map(([
			x,
			y,
			d,
		]) => {
			if (!Number.isFinite(x) || !Number.isFinite(y) || Math.abs(y) > 85 || Math.abs(x) > 180) {
				throw Error();
			}
			return [...world(x, y), d];
		});
}

// Use one recording clock for the group. Never fill gaps in GPS reception.
export function at(line: Point[], value: number, recorded = false) {
	if (value < line[0][2] || value > end(line)) {
		return;
	}
	let lo = 1,
		hi = line.length - 1;
	while (lo < hi) {
		const m = lo + hi >> 1;
		if (line[m][2] < value) {
			lo = m + 1;
		} else {
			hi = m;
		}
	}
	const a = line[lo - 1],
		b = line[lo],
		dt = b[2] - a[2];
	if (recorded && dt > 180000 && value !== a[2] && value !== b[2]) {
		return;
	}
	const k = dt ? (value - a[2]) / dt : 1;
	return [a[0] + (b[0] - a[0]) * k, a[1] + (b[1] - a[1]) * k];
}

export function framing(lines: Point[][]) {
	let left = 1,
		right = 0,
		top = 1,
		bottom = 0;
	for (const line of lines) {
		for (const [x, y] of line) {
			left = Math.min(x, left);
			right = Math.max(x, right);
			top = Math.min(y, top);
			bottom = Math.max(y, bottom);
		}
	}
	const x = (left + right) / 2,
		y = (top + bottom) / 2;
	const span = Math.max(0.00005, right - left, bottom - top);
	return {
		x,
		y,
		span,
		meters: 40075017 * span / Math.cosh(Math.PI * (1 - 2 * y)),
	};
}

export function photoStop(routes: Point[][], lon?: number | null, lat?: number | null) {
	if (!routes.length || lon == null || lat == null) {
		return;
	}
	const [x, y] = world(lon, lat);
	let nearest = 350 / 40075017 / Math.cos(lat * Math.PI / 180),
		offset = 0,
		result: number | undefined;
	for (const line of routes) {
		for (let i = 1; i < line.length; i++) {
			const a = line[i - 1],
				b = line[i],
				dx = b[0] - a[0],
				dy = b[1] - a[1];
			if (!dx && !dy) {
				continue;
			}
			const k = clamp(((x - a[0]) * dx + (y - a[1]) * dy) / (dx * dx + dy * dy));
			const d = Math.hypot(x - a[0] - dx * k, y - a[1] - dy * k);
			if (d <= nearest) {
				nearest = d;
				result = offset + a[2] + (b[2] - a[2]) * k;
			}
		}
		offset += end(line);
	}
	return result === undefined ? undefined : result / offset;
}

// Same shot order, durations and pauses as RideFilm on Android.
export function timeline(photos: { stop?: number }[], people: number, hasPath: boolean) {
	const roll = Math.min(14, 6 + Math.floor(people / 4)),
		flight = hasPath ? 16 : 0;
	const seconds = Math.max(30, Math.min(60, 10 + roll + flight + photos.length * (hasPath ? 3 : 5)));
	const recap = seconds - roll - 5;
	const exposure = (recap - 5 - flight) / Math.max(1, photos.length);
	function moment(t: number) {
		let elapsed = Math.max(0, t - 5);
		for (const [i, photo] of photos.entries()) {
			const progress = photo.stop ?? 1;
			const since = elapsed - progress * flight;
			if (since < 0) {
				break;
			}
			if (since < exposure) {
				return {
					progress,
					index: i,
					phase: since / exposure,
				};
			}
			elapsed -= exposure;
		}
		return {
			progress: flight ? clamp(elapsed / flight) : 1,
			index: -1,
			phase: 0,
		};
	}
	return {
		seconds,
		recap,
		roll,
		moment,
	};
}
