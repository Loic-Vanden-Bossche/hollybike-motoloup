import type { Point } from "./mapBridge";
import type { MapColors } from "../theme/palette";
import {
	at, clamp, ease, end, framing, lineFrom, photoStop, timeline,
} from "./filmFlight";
import {
	landscape, project,
} from "./filmTerrain";

export interface Reel {
	title: string;
	start: number;
	cover?: string | null;
	participants: number;
	routes: string[];
	stages?: string[];
	photos: {
		url: string;
		lon?: number;
		lat?: number;
		owner?: number
	}[];
	tracks: string[];
	trackOwners?: number[];
	credits: string[];
	avatars?: (string | null)[];
	revision: string;
}

async function media(url: string, signal: AbortSignal) {
	const target = new URL(url, location.href);
	if (target.origin !== location.origin && target.protocol !== "https:") {
		throw Error();
	}
	const res = await fetch(target, {
		signal,
		referrerPolicy: "no-referrer",
		credentials: "omit",
		cache: "no-store",
	});
	if (!res.ok || Number(res.headers.get("Content-Length")) > 16777216) {
		throw Error();
	}
	const blob = await res.blob();
	if (blob.size > 16777216) {
		throw Error();
	}
	return blob;
}

// Cap simultaneous downloads but keep every participant and the original ordering.
async function load<T>(urls: (string | null)[], signal: AbortSignal, read: (blob: Blob, i: number) => Promise<T>) {
	const result = Array<T | undefined>(urls.length).fill(undefined);
	let next = 0;
	async function worker() {
		while (next < urls.length) {
			signal.throwIfAborted();
			const i = next++,
				url = urls[i];
			if (!url) {
				continue;
			}
			try {
				result[i] = await read(await media(url, signal), i);
			} catch {
				signal.throwIfAborted();
			}
		}
	}
	await Promise.all(Array.from({ length: 3 }, worker));
	return result;
}

type XY = readonly [number, number];

export async function makeFilm(reel: Reel, signal: AbortSignal, artwork?: MapColors) {
	// Freeze the inks for the whole reel. Do not filter the members' photos.
	const paper = artwork?.base ?? "#06121b";
	const title = artwork?.ink ?? "#f3faf9";
	const accent = artwork?.accent ?? "#63ffdc";
	const action = artwork?.action ?? "#ff9a5c";
	const fog = artwork?.muted ?? "#b3cbd2";
	const untraveled = artwork?.muted ?? "#bbe0dc";
	const bitmaps: ImageBitmap[] = [];
	signal.addEventListener("abort", () => bitmaps.forEach(b => b.close()), { once: true });
	const decode = (width: number) => async (blob: Blob) => {
		const image = await createImageBitmap(blob, { resizeWidth: width });
		if (signal.aborted) {
			image.close();
			signal.throwIfAborted();
		}
		bitmaps.push(image);
		return image;
	};
	const routes: Point[][] = [],
		stages: string[] = [],
		tracks: {
			line: Point[];
			owner?: number
		}[] = [];
	let skipped = 0;
	const lines = await load([...reel.routes, ...reel.tracks], signal, async (blob, i) =>
		lineFrom(await blob.text(), i >= reel.routes.length));
	for (const [i, line] of lines.entries()) {
		if (!line) {
			skipped++;
		} else if (i < reel.routes.length) {
			routes.push(line);
			stages.push(reel.stages?.[i] ?? `Étape ${i + 1}`);
		} else {
			tracks.push({
				line,
				owner: reel.trackOwners?.[i - reel.routes.length],
			});
		}
	}
	const total = routes.reduce((n, line) => n + end(line), 0);
	const frame = framing(routes.length ? routes : tracks.map(r => r.line));
	const terrain = routes.length ? landscape(frame, signal).catch(() => undefined) : undefined;
	const selected =
		reel.photos.length <= 10 ?
			reel.photos :
			Array.from({ length: 10 }, (_, i) => reel.photos[Math.round(i * (reel.photos.length - 1) / 9)]);
	const [cover, ...images] = await load([reel.cover ?? null, ...selected.map(p => p.url)], signal, decode(900));
	const avatars = await load(reel.avatars ?? [], signal, decode(112));
	const relief = await terrain;
	signal.throwIfAborted();
	const photos = selected
		.flatMap((p, i) => {
			const image = images[i];
			if (!image) {
				skipped++;
				return [];
			}
			return [
				{
					image,
					owner: p.owner,
					stop: photoStop(routes, p.lon, p.lat),
				},
			];
		})
		.sort((a, b) => (a.stop ?? 2) - (b.stop ?? 2));
	const hero = cover ?? photos[0]?.image;
	const hasPath = !!(routes.length || tracks.length);
	if (!hero && !hasPath) {
		throw Error("Aucun tracé ni photo pour cette sortie. Ajoutez un souvenir dans la galerie.");
	}
	const {
		seconds, recap, roll, moment,
	} = timeline(photos, reel.credits.length, hasPath);
	const first = Math.min(...tracks.map(r => r.line[0][2])),
		last = Math.max(...tracks.map(r => end(r.line)));
	const date = new Date(reel.start).toLocaleDateString("fr-FR", { dateStyle: "long" });
	const group = `${reel.participants} participant${reel.participants === 1 ? "" : "s"}`;
	const local = ([x, y]: Point) => [(x - frame.x) / frame.span, (y - frame.y) / frame.span];
	function cursor(progress: number) {
		let d = progress * total;
		for (const [i, line] of routes.entries()) {
			if (d <= end(line) || i === routes.length - 1) {
				return {
					stage: i,
					point: local(at(line, Math.min(end(line), d))!),
				};
			}
			d -= end(line);
		}
		return {
			stage: 0,
			point: [0, 0],
		};
	}
	function draw(ctx: CanvasRenderingContext2D, t: number) {
		ctx.save();
		ctx.scale(2, 2);
		ctx.lineJoin = ctx.lineCap = "round";
		ctx.textBaseline = "top";
		const {
			progress: p, index, phase,
		} = moment(t);
		const intro = 1 - ease((t - 3.65) / 1.35),
			finish = ease((t - recap + 0.5) / 0.9);
		const credits = ease((t - recap - 4.5) / 0.9),
			mix = ease(phase * 4.5) * ease((1 - phase) * 4.5);
		const km = `${(p * total / 1000).toFixed(1).replace(".", ",")} km`;
		function fill(color: string | CanvasGradient) {
			ctx.fillStyle = color;
			ctx.fillRect(0, 0, 360, 640);
		}
		function wash(top: string, bottom: string, from: number, to: number) {
			const g = ctx.createLinearGradient(0, from, 0, to);
			g.addColorStop(0, top);
			g.addColorStop(1, bottom);
			fill(g);
		}
		function fade(alpha: number, paint: () => void) {
			if (alpha <= 0) {
				return;
			}
			ctx.save();
			ctx.globalAlpha *= alpha;
			paint();
			ctx.restore();
		}
		function text(
			value: string,
			y: number,
			size: number,
			color = title,
			x = 26,
			w = 308,
			center = false,
			weight = 760,
		) {
			ctx.font = `${weight} ${size}px 'Inter Variable', Inter, sans-serif`;
			ctx.textAlign = center ? "center" : "left";
			ctx.fillStyle = color;
			ctx.fillText(value, center ? 180 : x, y, w);
		}
		function dot([x, y]: XY, r: number, color: string) {
			ctx.beginPath();
			ctx.arc(x, y, r, 0, 2 * Math.PI);
			ctx.fillStyle = color;
			ctx.fill();
		}
		function stroke(points: XY[], color: string, width: number) {
			if (!points.length) {
				return;
			}
			ctx.beginPath();
			ctx.moveTo(...points[0]);
			for (let i = 1; i < points.length; i++) {
				ctx.lineTo(...points[i]);
			}
			ctx.strokeStyle = color;
			ctx.lineWidth = width;
			ctx.stroke();
		}
		function photo(image: ImageBitmap, z: number, x = 0, y = 0, w = 360, h = 640) {
			const scale = Math.max(w / image.width, h / image.height) * (1 + z * 0.06);
			const sw = w / scale,
				sh = h / scale;
			ctx.drawImage(image, (image.width - sw) / 2, (image.height - sh) / 2, sw, sh, x, y, w, h);
		}
		function face(i: number, x: number, y: number, r: number, rim = accent) {
			const image = avatars[i];
			ctx.save();
			dot([x, y], r + 2, paper);
			dot([x, y], r + 1, rim);
			dot([x, y], r, artwork?.surface ?? "#10353d");
			ctx.clip();
			if (image) {
				photo(image, 0, x - r, y - r, 2 * r, 2 * r);
			} else {
				ctx.translate(x - 180, 0);
				text(
					(Array.from(reel.credits[i]?.trim() ?? "")[0] ?? "").toUpperCase(),
					y - r * 0.52,
					r,
					rim,
					0,
					r * 2,
					true,
				);
			}
			ctx.restore();
		}
		function cast(y: number) {
			const count = Math.min(reel.credits.length, 5);
			for (let i = 0; i < count; i++) {
				const k = ease((t - 0.12 * i) / 0.6);
				face(i, 40 + i * 22, y + 9 * (1 - k), 10 + 3 * k);
			}
			text(group, y - 7, 13, title, 42 + 22 * count, 290 - count * 22);
		}
		function fly() {
			const angle = -0.39 + 0.86 * p + 0.23 * Math.sin(7 * p) + 0.06 * Math.sin(t * 0.45);
			const follow = (1 - intro) * (1 - finish);
			let x = 0,
				y = 0;
			for (let i = -5; i <= 5; i++) {
				const { point } = cursor(clamp(p + i * 0.009));
				x += point[0] * follow * 0.92 / 11;
				y += point[1] * follow * 0.92 / 11;
			}
			const cam = {
				x,
				y,
				z: (relief?.height(x, y) ?? 0) * follow + intro * 0.042,
				cos: Math.cos(angle),
				sin: Math.sin(angle),
				zoom: 210 + 32 * ease(t / 4) + (total ? (518 + 126 * Math.sin(p * 10)) * follow : 0),
				pitch: 0.76 - 0.18 * follow,
				horizon: 333 - 108 * intro,
			};
			const terrainDrawn = relief?.draw(ctx, cam);
			if (!terrainDrawn) {
				wash(artwork?.surface ?? "#16454d", paper, 0, 640);
				ctx.strokeStyle = artwork ? `${accent}23` : "#53d7c123";
				ctx.lineWidth = 0.65;
				for (let i = 0; i < 38; i++) {
					const v = 55 + i * 13 + 16 * Math.sin(i / 6 + t / 4);
					ctx.beginPath();
					ctx.moveTo(-20, v);
					ctx.bezierCurveTo(105, v - 135, 250, v + 100, 390, v - 82);
					ctx.stroke();
				}
			}
			wash(artwork && !terrainDrawn ? paper : "#081b25", `${paper}00`, 0, 205);
			const pin = (point: Point) => {
				const [u, v] = local(point);
				return project(cam, u, v, relief?.height(u, v) ?? 0);
			};
			let distance = total * p;
			for (const line of routes) {
				const points = line.map(pin);
				stroke(points, artwork ? `${paper}bb` : "#041923bb", 6);
				stroke(points, untraveled, 2.6);
				if (distance >= 0) {
					const tip = pin(at(line, Math.min(distance, end(line)))!);
					const traveled = points.filter((_, i) => line[i][2] <= distance);
					traveled.push(tip);
					stroke(traveled, artwork ? `${accent}45` : "#56ffce45", 9);
					stroke(traveled, accent, 3.8);
					if (distance <= end(line)) {
						dot(tip, 14, artwork ? `${accent}43` : "#56ffce43");
						dot(tip, 7, paper);
						dot(tip, 5, accent);
					}
				}
				distance -= end(line);
			}
			if (total) {
				const line = routes[routes.length - 1];
				dot(pin(line[line.length - 1]), 4, action);
			}
			const active = new Map<number, XY>();
			for (const {
				owner, line,
			} of tracks) {
				if (!total) {
					let trail: XY[] = [];
					for (const [i, v] of line.entries()) {
						if (i && v[2] - line[i - 1][2] > 180000) {
							stroke(trail, `${untraveled}85`, 2);
							trail = [];
						}
						trail.push(pin(v));
					}
					stroke(trail, `${untraveled}85`, 2);
				}
				const pos = at(line, first + (last - first) * p, true);
				if (!pos) {
					continue;
				}
				const q = pin(pos);
				if (q[0] < 17 || q[0] > 343 || q[1] < 220 || q[1] > 483) {
					continue;
				}
				if (owner != null && reel.credits[owner]) {
					active.set(owner, q);
				} else {
					dot(q, 3, title);
				}
			}
			if (active.size && follow > 0) {
				const chosen = [...active.keys()][Math.min(active.size - 1, Math.floor(p * active.size))];
				const pins: XY[] = [];
				for (const [i, q] of active) {
					if (i === chosen) {
						continue;
					}
					if (pins.some(a => Math.hypot(a[0] - q[0], a[1] - q[1]) < 31)) {
						dot(q, 2.2, title);
					} else {
						face(i, ...q, 11);
						pins.push(q);
					}
				}
				const q = active.get(chosen)!;
				const left = Math.max(60, Math.min(300, q[0]));
				stroke([q, [left, q[1] - 41]], action, 1.5);
				dot(q, 3, action);
				face(chosen, left, q[1] - 41, 17, action);
				ctx.beginPath();
				ctx.roundRect(left - 55, q[1] - 84, 110, 21, 11);
				ctx.fillStyle = `${paper}df`;
				ctx.fill();
				ctx.save();
				ctx.translate(left - 180, 0);
				text(reel.credits[chosen], q[1] - 79, 10.5, title, 0, 100, true);
				ctx.restore();
			}
		}

		fill(paper);
		const opening = hasPath ? 1 - ease((t - 2.45) / 1.95) : 1;
		if (mix < 1) {
			if (hasPath && (!hero || opening < 1)) {
				fly();
			}
			if (hero) {
				fade(opening, () => photo(hero, hasPath ? t / 4 : t / seconds));
			}
			wash(`${paper}e8`, `${paper}00`, 0, 194);
			wash(`${paper}00`, paper, 368, 640);
		}
		fade(intro, () => {
			wash(`${paper}00`, `${paper}f0`, 202, 544);
			ctx.translate(0, 20 * (1 - ease(t / 1.2)) - 16 * (1 - intro));
			stroke(
				[[27, 351], [27 + 42 * ease(t / 0.85), 351]],
				action,
				3,
			);
			text(date.toUpperCase(), 370, 12, accent);
			const size = reel.title.length > 85 ? 20 : reel.title.length > 42 ? 24 : 34;
			ctx.font = `850 ${size}px 'Inter Variable', Inter,sans-serif`;
			const lines: string[] = [];
			let row = "";
			for (const word of reel.title.split(/\s+/)) {
				const next = row ? `${row} ${word}` : word;
				if (row && ctx.measureText(next).width > 308) {
					lines.push(row);
					row = word;
				} else {
					row = next;
				}
			}
			lines.push(row);
			const max = Math.floor(154 / (size * 1.13));
			lines
				.slice(0, max)
				.forEach((line, i) =>
					text(
						line + (i === max - 1 && lines.length > max ? "…" : ""),
						397 + i * size * 1.13,
						size,
						title,
						26,
						308,
						false,
						850,
					));
			cast(564);
		});
		fade((1 - intro) * (1 - finish), () => {
			fade(1 - mix, () => {
				if (!hasPath && !photos.length && reel.credits.length) {
					const pages = Math.min(5, reel.credits.length);
					const pos = (t-5) * pages / (recap-5);
					const i = Math.max(0, Math.min(pages-1, Math.floor(pos)));
					fade(ease((pos-i)*5)*ease((i+1-pos)*5), () => {
						face(i, 180, 445, 40);
						text(reel.credits[i], 507, 24, title, 0, 308, true);
					});
				} else if (total) {
					const { stage } = cursor(p);
					text(`ÉTAPE  ${stage + 1}  /  ${routes.length}`, 91, 11, accent);
					text(stages[stage], 111, 21);
					text(km, 514, 32);
					stroke(
						[[27, 574], [333, 574]],
						artwork?.surface ?? "#425560",
						2.6,
					);
					stroke(
						[[27, 574], [27 + p * 306, 574]],
						accent,
						2.6,
					);
					for (const shot of photos) {
						if (shot.stop != null) {
							dot([27 + 306 * shot.stop, 574], 2.4, title);
						}
					}
					dot([27 + p * 306, 574], 4, action);
				} else {
					cast(550);
				}
			});
			fade(mix, () => {
				const {
					image, stop, owner,
				} = photos[index];
				const aspect = image.width / image.height;
				if (aspect > 0.82) {
					photo(image, phase + 1.4);
					fill(`${paper}c8`);
					photo(image, phase, 0, 322 - 10 * phase - 180 / aspect, 360, 360 / aspect);
				} else {
					photo(image, phase);
				}
				wash(`${paper}e8`, `${paper}00`, 0, 140);
				wash(`${paper}00`, paper, 410, 615);
				ctx.translate(0, 13 * (1 - ease(phase * 4)));
				text(`SOUVENIR   ${String(index + 1).padStart(2, "0")}  /  ${photos.length}`, 495, 11, accent);
				if (owner != null && reel.credits[owner]) {
					face(owner, 44, 539, 17, action);
					text(reel.credits[owner], 527, 19, title, 74, 260);
				} else {
					text(date, 527, 19);
				}
				if (stop != null) {
					text(km, 565, 13, fog);
				}
			});
		});
		fade(finish, () => {
			fill(`${paper}c2`);
			fade(1 - credits, () => {
				text("La sortie en chiffres", 119, 25);
				const stats: [number, string, string][] = [
					[
						reel.participants,
						"Inscrits",
						"",
					],
				];
				if (total && routes.length === reel.routes.length) {
					stats.unshift([
						total / 1000,
						"Itinéraire prévu",
						" km",
					]);
				}
				if (photos.length) {
					stats.push([
						photos.length,
						"Photos du film",
						"",
					]);
				}
				if (routes.length > 1) {
					stats.push([
						routes.length,
						"Étapes",
						"",
					]);
				}
				stats.forEach(([
					value,
					label,
					unit,
				], i) => {
					const number = value * ease((t - recap - i * 0.22) / 1.45);
					text(number.toFixed(unit ? 1 : 0).replace(".", ",") + unit, 181 + 95 * i, 39, i ? title : accent);
					text(label, 230 + 95 * i, 15, fog);
				});
			});
			fade(credits, () => {
				text("Ensemble sur la route", 108, 25, title, 0, 308, true);
				text(group.toUpperCase(), 150, 11, accent, 0, 308, true);
				const q = clamp((t - recap - 5) / roll);
				const cols = reel.credits.length > 6 ? 2 : 1,
					rows = Math.ceil(reel.credits.length / cols);
				const top = rows > 7 ? 210 - (rows - 7) * 44 * ease((q - 0.08) / 0.84) : 342 - (rows - 1) * 22 - 12 * q;
				reel.credits.forEach((name, i) => {
					const y = top + Math.floor(i / cols) * 44,
						x = cols === 1 ? 68 : 24 + i % 2 * 162;
					fade(ease((y - 186) / 24) * ease((504 - y) / 24), () => {
						face(i, x + 14, y, 14, i % 2 ? action : accent);
						text(name, y - 8, cols === 1 ? 16 : 13, title, x + 38, cols === 1 ? 196 : 114);
					});
				});
				text("À LA PROCHAINE", 549, 11, action, 0, 308, true);
			});
		});
		text("H O L L Y B I K E", 42, 12, title, 26, 200, false, 850);
		if (relief && mix < 1 && (!hero || opening < 1)) {
			text("Relief © Mapzen", 607, 9, fog, 0, 308, true, 500);
		}
		ctx.restore();
	}
	return {
		seconds,
		draw,
		skipped,
		images: photos.length,
		tracks: tracks.length,
	};
}
