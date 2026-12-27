import {
	Atlas, outing, Trace,
} from "./riderProgress";

type XY = number[];
type Region = [string, number[][]];
export type AtlasData = {
	passes: [string, string, number, number][];
	countries: Region[];
	departments: Region[]
};
function region([name, rings]: Region) {
	let west = Infinity,
		south = Infinity,
		east = -Infinity,
		north = -Infinity;
	const paths = rings.map((ring) => {
		let x = 0,
			y = 0;
		const path: XY[] = [];
		for (let i = 0; i < ring.length; i += 2) {
			x += ring[i];
			y += ring[i + 1];
			const a = x / 10000,
				b = y / 10000;
			west = Math.min(a, west);
			east = Math.max(a, east);
			south = Math.min(b, south);
			north = Math.max(b, north);
			path.push([a, b]);
		}
		return path;
	});
	function contains([x, y]: XY) {
		if (x < west || x > east || y < south || y > north) {
			return false;
		}
		let inside = false;
		for (const path of paths) {
			let a = path[path.length - 1];
			for (const b of path) {
				if (a[1] > y !== b[1] > y && x < (b[0] - a[0]) * (y - a[1]) / (b[1] - a[1]) + a[0]) {
					inside = !inside;
				}
				a = b;
			}
		}
		return inside;
	}
	// A centre can fall inside an enclave or offshore. Use the widest
	// interior span through the centre latitude, just as on the phone.
	function label() {
		const x = (east + west) / 2, y = (south + north) / 2;
		if (contains([x, y])) { return [x, y]; }
		const cuts: number[] = [];
		for (const path of paths) {
			let a = path[path.length - 1];
			for (const b of path) {
				if (a[1] > y !== b[1] > y) {
					cuts.push((b[0] - a[0]) * (y - a[1]) / (b[1] - a[1]) + a[0]);
				}
				a = b;
			}
		}
		cuts.sort((a, b) => a - b);
		let width = 0, middle = x;
		for (let i = 1; i < cuts.length; i += 2) {
			if (cuts[i] - cuts[i - 1] > width) {
				width = cuts[i] - cuts[i - 1];
				middle = (cuts[i] + cuts[i - 1]) / 2;
			}
		}
		return [middle, y];
	}
	return {
		name,
		label,
		size: (east - west) * (north - south),
		contains,
		west,
		south,
		east,
		north,
	};
}
function crosses(line: XY[], lon: number, lat: number) {
	const k = 111320 * Math.cos(lat * Math.PI / 180);
	return line.some((b, i) => {
		if (!i) {
			return false;
		}
		const a = line[i - 1];
		const x = (a[0] - lon) * k,
			y = (a[1] - lat) * 111320;
		if (Math.abs(x) > 2200 || Math.abs(y) > 2200) {
			return false;
		}
		const u = (b[0] - a[0]) * k,
			v = (b[1] - a[1]) * 111320,
			m = u * u + v * v;
		if (!m || m > 4000000) {
			return false;
		}
		const t = Math.min(1, Math.max(0, -(x * u + y * v) / m));
		return !(i === 1 && !t || i === line.length - 1 && t === 1) && Math.hypot(x + t * u, y + t * v) <= 180;
	});
}
type Area = ReturnType<typeof region>;
function paper(rows: Region[], areas: Area[]) {
	const largest = new Map<string, Area>();
	const neighbours = new Map<string, Set<string>>();
	for (const area of areas) {
		if (area.size > (largest.get(area.name)?.size ?? -1)) { largest.set(area.name, area); }
		const nearby = neighbours.get(area.name) ?? new Set<string>();
		for (const b of areas) {
			if (area.name !== b.name && area.west <= b.east && area.east >= b.west && area.north >= b.south && area.south <= b.north) {
				nearby.add(b.name);
			}
		}
		neighbours.set(area.name, nearby);
	}
	const polygons: Atlas["polygons"] = rows.map(([name, rings], i) =>
		largest.get(name) === areas[i] ? [
			name,
			rings,
			areas[i].label(),
		] : [name, rings]);
	// Assign the most constrained department first, balancing the five inks.
	const tones: Record<string, number> = {};
	const counts: number[] = Array(5).fill(0);
	const remaining = new Map([...neighbours.keys()].map(name => [name, new Set(counts.keys())]));
	while (remaining.size) {
		const name = [...remaining.keys()].reduce((a, b) => {
			const diff = remaining.get(a)!.size - remaining.get(b)!.size;
			if (diff) { return diff < 0 ? a : b; }
			return neighbours.get(a)!.size >= neighbours.get(b)!.size ? a : b;
		});
		const choices = [...remaining.get(name)!];
		const tone = choices.length ? choices.reduce((a, b) => counts[a] <= counts[b] ? a : b) : 0;
		tones[name] = tone;
		counts[tone]++;
		remaining.delete(name);
		for (const other of neighbours.get(name)!) { remaining.get(other)?.delete(tone); }
	}
	return {
		polygons,
		tones,
	};
}

export type AtlasTrace = Trace & { event?: number | null };
export function scanAtlas(data: AtlasData, traces: AtlasTrace[]): Atlas {
	const departments = new Set<string>(), countries = new Set<string>();
	const passes = new Map<string, string>();
	const passRides = new Map<string, Set<string>>();
	const visits: string[][] = [], passPoints: Atlas["passPoints"] = [];
	const domestic = data.departments.map(region);
	const areas = domestic.concat(data.countries.map(region).filter(area => area.name !== "France"));
	const byRide = new Map<string, {
		departments: Set<string>;
		countries: Set<string>;
		passes: Set<string>
	}>();
	for (const [index, trace] of traces.entries()) {
		const ride = outing(trace);
		const places = byRide.get(ride) ?? {
			departments: new Set<string>(),
			countries: new Set<string>(),
			passes: new Set<string>(),
		};
		byRide.set(ride, places);
		const visited = new Set<string>(), crossed = new Set<string>();
		for (const line of trace.lines) {
			const xs = line.map(p => p[0]), ys = line.map(p => p[1]);
			const west = Math.min(...xs), east = Math.max(...xs), south = Math.min(...ys), north = Math.max(...ys);
			const french = new Set<number>();
			areas.forEach((area, i) => {
				const local = i < domestic.length;
				if (area.west > east || area.east < west || area.south > north || area.north < south) {
					return;
				}
				let hits = 0;
				line.forEach((point, index) => {
					if ((local || !french.has(index)) && area.contains(point)) {
						hits++;
						if (local) { french.add(index); }
					}
				});
				if (hits >= 2) {
					if (local) {
						departments.add(area.name);
						visited.add(area.name);
						places.departments.add(area.name);
					}
					const country = local ? "France" : area.name;
					places.countries.add(country);
					countries.add(country);
				}
			});
			for (const [
				,
				name,
				x,
				y,
			] of data.passes) {
				if (x < west - 0.03 || x > east + 0.03 || y < south - 0.03 || y > north + 0.03) { continue; }
				const key = `${name}/${x}/${y}`;
				if (crossed.has(key) || !crosses(line, x, y)) { continue; }
				crossed.add(key);
				passes.set(key, name);
				places.passes.add(key);
				const rides = passRides.get(key) ?? new Set<string>();
				rides.add(ride);
				passRides.set(key, rides);
				passPoints.push([
					index,
					name,
					x,
					y,
				]);
			}
		}
		visits.push([...visited]);
	}
	const rides = [...byRide.values()];
	return {
		...paper(data.departments, domestic),
		departments: [...departments].sort(),
		countries: [...countries].sort(),
		passes: [...passes.values()].sort(),
		visits,
		passPoints,
		charted: traces.length,
		rideCountries: Math.max(0, ...rides.map(r => r.countries.size)),
		rideDepartments: Math.max(0, ...rides.map(r => r.departments.size)),
		ridePasses: Math.max(0, ...rides.map(r => r.passes.size)),
		passReturns: Math.max(0, ...[...passRides.values()].map(visits => visits.size)),
	};
}
