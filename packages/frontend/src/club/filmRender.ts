import { measured } from "./routePlan";
import type { Point } from "./mapBridge";
export type Consent = {
	photos: boolean;
	track: boolean;
	credit: boolean
};
export interface Reel {
	title: string;
	start: number;
	participants: number;
	routes: string[];
	photos: {
		url: string;
		lon?: number;
		lat?: number
	}[];
	tracks: string[];
	credits: string[];
	consent: Consent;
	publicPhotos: boolean;
	revision: string;
}
async function media(url: string, signal: AbortSignal) {
	const target = new URL(url, location.href);
	if (target.origin !== location.origin && target.protocol !== "https:") { throw Error(); }
	const res = await fetch(target, {
		signal,
		referrerPolicy: "no-referrer",
		credentials: "omit",
		cache: "no-store",
	});
	if (!res.ok || Number(res.headers.get("Content-Length")) > 12582912) { throw Error(); }
	const blob = await res.blob();
	if (blob.size > 12582912) { throw Error(); }
	return blob;
}
async function path(url: string, signal: AbortSignal) {
	const json = JSON.parse(await (await media(url, signal)).text());
	const shape =
		json.features?.find((f: any) => f.geometry?.type === "LineString")?.geometry ?? json.geometry ?? json;
	if (shape.type !== "LineString") { throw Error(); }
	const all = measured(shape.coordinates);
	const stride = Math.ceil(all.length / 900);
	return all.filter((_, i) => !(i % stride) || i === all.length - 1);
}
const lengthOf = (points: Point[]) => points[points.length - 1][2];
function subset<T>(rows: T[], limit: number) {
	return rows.length <= limit ?
		rows :
		Array.from({ length: limit }, (_, i) => rows[Math.round(i * (rows.length - 1) / (limit - 1))]);
}
export async function makeFilm(reel: Reel, signal: AbortSignal) {
	const photos: {
		image: ImageBitmap;
		position: number
	}[] = [];
	const dispose = () => photos.forEach(p => p.image.close());
	signal.addEventListener("abort", dispose, { once: true });
	const routes: Point[][] = [],
		tracks: Point[][] = [];
	let skipped = 0;
	for (const [urls, destination] of [[reel.routes, routes], [subset(reel.tracks, 8), tracks]] as const) {
		for (const url of urls) {
			signal.throwIfAborted();
			try {
				destination.push(await path(url, signal));
			} catch {
				skipped++;
			}
		}
	}
	const lines = routes.length ? routes : tracks.slice(0, 1);
	let west = 180,
		east = -180,
		south = 90,
		north = -90;
	const points = lines.flat();
	for (const [x, y] of points) {
		west = Math.min(west, x);
		east = Math.max(east, x);
		south = Math.min(south, y);
		north = Math.max(north, y);
	}
	const ratio = Math.cos((north + south) * Math.PI / 360);
	const scale = Math.min(574 / ((east - west) * ratio), 460 / (north - south), 1e8);
	const xy = ([x, y]: Point) =>
		[360 + (x - (west + east) / 2) * ratio * scale, 805 - (y - (south + north) / 2) * scale] as const;
	const total = lines.reduce((n, line) => n + lengthOf(line), 0);
	const selected = subset(reel.photos, 10);
	for (const [i, p] of selected.entries()) {
		signal.throwIfAborted();
		try {
			const image = await createImageBitmap(await media(p.url, signal), { resizeWidth: 780 });
			if (signal.aborted) {
				image.close();
				signal.throwIfAborted();
			}
			let position = (i + 0.5) / selected.length;
			if (p.lon != null && p.lat != null && total) {
				let nearest = Infinity,
					offset = 0;
				for (const line of lines) {
					for (const [
						x,
						y,
						d,
					] of line) {
						const dist = Math.hypot((p.lon - x) * ratio, p.lat - y);
						if (dist < nearest) {
							nearest = dist;
							position = (offset + d) / total;
						}
					}
					offset += lengthOf(line);
				}
			}
			photos.push({
				image,
				position,
			});
		} catch {
			skipped++;
		}
	}
	signal.throwIfAborted();
	if (!photos.length && !total) { throw Error("Pas encore de photo ou de tracé autorisé disponible."); }
	photos.sort((a, b) => a.position - b.position);
	const seconds = Math.min(60, Math.max(30, photos.length * 4 + 10));
	const draw = (ctx: CanvasRenderingContext2D, t: number) => {
		const progress = Math.max(0, Math.min(1, (t - 3) / (seconds - 9)));
		ctx.fillStyle = "#07171f";
		ctx.fillRect(0, 0, 720, 1280);
		const slide = Math.min(photos.length - 1, Math.floor(progress * photos.length));
		const photo = photos[slide]?.image;
		if (photo) {
			const zoom =
				Math.max(720 / photo.width, 1280 / photo.height) * (1 + 0.07 * (progress * photos.length - slide));
			const w = photo.width * zoom,
				h = photo.height * zoom;
			ctx.drawImage(photo, 360 - w / 2, 640 - h / 2, w, h);
		}
		const shade = ctx.createLinearGradient(0, 0, 0, 1280);
		shade.addColorStop(0, "#031118ce");
		shade.addColorStop(0.32, "#102d3910");
		shade.addColorStop(0.7, "#06171edd");
		shade.addColorStop(1, "#041117");
		ctx.fillStyle = shade;
		ctx.fillRect(0, 0, 720, 1280);
		const text = (s: string, y: number, size: number, color = "white") => {
			ctx.fillStyle = color;
			ctx.font = `bold ${ size }px sans-serif`;
			ctx.textAlign = "center";
			ctx.fillText(s, 360, y, 635);
		};
		const teal = "#5cf1ca",
			amber = "#ff9d59";
		text("H O L L Y B I K E", 82, 24, teal);
		text(new Date(reel.start).toLocaleDateString("fr-FR", { dateStyle: "long" }), 146, 26);
		text(reel.title, 222, 48);
		if (t >= seconds - 6) {
			ctx.fillStyle = "#031119ce";
			ctx.fillRect(0, 295, 720, 800);
			text("Ensemble sur la route", 385, 38, teal);
			const pages = Math.max(1, Math.ceil(reel.credits.length / 10));
			const page = Math.min(pages - 1, Math.floor((t - seconds + 6) * pages / 6));
			reel.credits.slice(page * 10, page * 10 + 10).forEach((name, i) => text(name, 465 + i * 56, 31));
		} else if (total) {
			const dot = (p: Point, c: string, size: number) => {
				ctx.beginPath();
				ctx.fillStyle = c;
				ctx.arc(...xy(p), size, 0, 2 * Math.PI);
				ctx.fill();
			};
			let offset = 0;
			ctx.lineJoin = "round";
			ctx.lineCap = "round";
			for (const line of lines) {
				const cursor = progress * total - offset;
				ctx.beginPath();
				ctx.moveTo(...xy(line[0]));
				for (const p of line) { ctx.lineTo(...xy(p)); }
				ctx.lineWidth = 10;
				ctx.strokeStyle = "#04191f";
				ctx.stroke();
				ctx.lineWidth = 5;
				ctx.strokeStyle = "#91a6b0";
				ctx.stroke();
				if (cursor >= 0) {
					ctx.beginPath();
					ctx.moveTo(...xy(line[0]));
					for (const p of line) {
						if (p[2] > cursor) { break; }
						ctx.lineTo(...xy(p));
					}
					ctx.strokeStyle = teal;
					ctx.lineWidth = 7;
					ctx.stroke();
					if (cursor <= lengthOf(line)) { dot(line.find(p => p[2] >= cursor) ?? line[line.length - 1], amber, 12); }
				}
				offset += lengthOf(line);
			}
			for (const track of tracks) { dot(track.find(p => p[2] >= progress * lengthOf(track)) ?? track[0], teal, 7); }
		}
		text(
			total ?
				`${(total * progress / 1000).toLocaleString("fr-FR", { maximumFractionDigits: 1 }) } km` :
				`${photos.length } photos`,
			1150,
			52,
			teal,
		);
		text(`${reel.participants } participant${ reel.participants > 1 ? "s" : ""}`, 1210, 28);
	};
	return {
		seconds,
		draw,
		skipped,
		images: photos.length,
		tracks: tracks.length,
	};
}
