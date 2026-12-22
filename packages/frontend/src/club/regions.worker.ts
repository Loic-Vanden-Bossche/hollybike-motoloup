// The same bundled atlas and crossing tolerances as the Flutter journal.
// A worker keeps the polygon tests and decompression off the UI thread.
import atlas from "../../../app/assets/ride_map/atlas.json.gz?url";
type XY = number[];
type Region = [string, number[][]];
type Data = {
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
	return {
		name,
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
self.onmessage = async ({ data: lines }: MessageEvent<XY[][]>) => {
	try {
		const bytes = await fetch(atlas);
		const data: Data = await new Response(bytes.body!.pipeThrough(new DecompressionStream("gzip"))).json();
		const departments = new Set<string>(),
			countries = new Set<string>(),
			passes = new Map<string, string>();
		const areas = [...data.departments, ...data.countries].map(region);
		for (const line of lines) {
			const xs = line.map(p => p[0]),
				ys = line.map(p => p[1]),
				west = Math.min(...xs),
				east = Math.max(...xs),
				south = Math.min(...ys),
				north = Math.max(...ys);
			const french = new Set<number>();
			areas.forEach((area, i) => {
				const local = i < data.departments.length;
				if (
					!local && area.name === "France" ||
					area.west > east ||
					area.east < west ||
					area.south > north ||
					area.north < south
				) {
					return;
				}
				let hits = 0;
				line.forEach((point, index) => {
					if ((local || !french.has(index)) && area.contains(point)) {
						hits++;
						if (local) {
							french.add(index);
						}
					}
				});
				if (hits >= 2) {
					if (local) {
						departments.add(area.name);
						countries.add("France");
					} else {
						countries.add(area.name);
					}
				}
			});
			for (const [
				id,
				name,
				x,
				y,
			] of data.passes) {
				if (
					!passes.has(id) &&
					x >= west - 0.03 &&
					x <= east + 0.03 &&
					y >= south - 0.03 &&
					y <= north + 0.03 &&
					crosses(line, x, y)
				) {
					passes.set(id, name);
				}
			}
		}
		self.postMessage({
			departments: [...departments].sort(),
			countries: [...countries].sort(),
			passes: [...passes.values()].sort(),
		});
	} catch {
		self.postMessage(null);
	}
};
