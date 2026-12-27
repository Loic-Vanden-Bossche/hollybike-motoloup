export type RadarFrame = {
	time: number;
	path: string;
};

// Keep the same host, observation window and expiry as the mobile RadarTimeline.
export function radarTimeline(payload: unknown, now = Math.floor(Date.now() / 1000)): RadarFrame[] {
	const manifest = payload as {
		host?: unknown;
		radar?: { past?: unknown }
	};
	const frames = manifest?.radar?.past;
	const paths = new Map<number, string>();
	if (manifest?.host === "https://tilecache.rainviewer.com" && Array.isArray(frames)) {
		for (const frame of frames) {
			if (Number.isSafeInteger(frame?.time) && frame.time >= now - 10800 && frame.time <= now + 120 &&
				typeof frame.path === "string" && /^\/v2\/radar\/[a-zA-Z0-9_-]{1,64}$/.test(frame.path)) {
				paths.set(frame.time, frame.path);
			}
		}
	}
	const times = [...paths.keys()].sort((a, b) => a - b);
	const latest = times[times.length - 1];
	if (!times.length || latest < now - 2700) {
		throw new Error("Aucune observation récente.");
	}
	return times.filter(time => time >= latest - 7200).map(time => ({
		time,
		path: paths.get(time)!,
	}));
}

export async function fetchRadar(signal: AbortSignal) {
	const response = await fetch("https://api.rainviewer.com/public/weather-maps.json", {
		signal,
		credentials: "omit",
		redirect: "error",
		referrerPolicy: "no-referrer",
	});
	if (!response.ok || Number(response.headers.get("content-length")) > 65536) {
		throw new Error("Radar indisponible.");
	}
	const bytes = await response.arrayBuffer();
	if (bytes.byteLength > 65536) {
		throw new Error("Bulletin radar invalide.");
	}
	return radarTimeline(JSON.parse(new TextDecoder().decode(bytes)));
}
