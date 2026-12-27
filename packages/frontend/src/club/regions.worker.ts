// Keep atlas decompression and polygon tests off the UI thread.
import atlas from "../../../app/assets/ride_map/atlas.json.gz?url";
import {
	AtlasTrace, scanAtlas,
} from "./atlas";

self.onmessage = async ({ data: traces }: MessageEvent<AtlasTrace[]>) => {
	try {
		const bytes = await fetch(atlas);
		if (!bytes.ok || !bytes.body) {
			throw new Error("Atlas indisponible.");
		}
		const data = await new Response(bytes.body.pipeThrough(new DecompressionStream("gzip"))).json();
		self.postMessage(scanAtlas(data, traces));
	} catch {
		self.postMessage(null);
	}
};
