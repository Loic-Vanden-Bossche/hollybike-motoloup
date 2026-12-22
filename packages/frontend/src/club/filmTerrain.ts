import type { framing } from "./filmFlight";
type Frame = ReturnType<typeof framing>;
export interface Camera {
	x: number;
	y: number;
	z: number;
	cos: number;
	sin: number;
	zoom: number;
	pitch: number;
	horizon: number;
}
export function project(camera: Camera, x: number, y: number, z: number) {
	const dx = x - camera.x,
		dy = y - camera.y;
	const depth = dx * camera.sin + dy * camera.cos;
	const scale = camera.zoom / Math.max(0.24, 1 - depth * 0.4);
	return [180 + (dx * camera.cos - dy * camera.sin) * scale, camera.horizon + (depth * camera.pitch - (z - camera.z) * 0.92) * scale] as const;
}

const grid = 144,
	width = grid + 1;
// Only the planned route's coarse bounding box is used to request Mapzen relief.
async function elevation(frame: Frame, signal: AbortSignal) {
	const zoom = Math.max(0, Math.min(13, Math.floor(Math.log2(0.62 / frame.span))));
	const n = 2 ** zoom;
	const x0 = (frame.x - 1.5 * frame.span) * n,
		y0 = (frame.y - 1.5 * frame.span) * n,
		side = 3 * frame.span * n;
	const tiles = new Map<number, Uint8ClampedArray>();
	const loads: Promise<void>[] = [];
	async function load(x: number, y: number) {
		const res = await fetch(`https://s3.amazonaws.com/elevation-tiles-prod/terrarium/${zoom}/${x}/${y}.png`, {
			signal,
			credentials: "omit",
			referrerPolicy: "no-referrer",
		});
		if (!res.ok) {
			throw Error();
		}
		const image = await createImageBitmap(await res.blob(), { colorSpaceConversion: "none" });
		try {
			const tile = document.createElement("canvas");
			tile.width = tile.height = 256;
			const ctx = tile.getContext("2d")!;
			ctx.drawImage(image, 0, 0);
			tiles.set(y * n + x, ctx.getImageData(0, 0, 256, 256).data);
		} finally {
			image.close();
		}
	}
	for (let x = Math.floor(x0); x <= x0 + side; x++) {
		for (let y = Math.floor(y0); y <= y0 + side; y++) {
			if (x < 0 || y < 0 || x >= n || y >= n) {
				throw Error();
			}
			loads.push(load(x, y));
		}
	}
	await Promise.all(loads);
	const heights = new Float32Array(width * width);
	for (let i = 0; i < heights.length; i++) {
		const x = x0 + i % width * side / grid,
			y = y0 + Math.floor(i / width) * side / grid;
		const tile = tiles.get(Math.floor(y) * n + Math.floor(x))!;
		const at = 4 * (Math.floor(y * 256) % 256 * 256 + Math.floor(x * 256) % 256);
		heights[i] = tile[at] * 256 + tile[at + 1] + tile[at + 2] / 256 - 32768;
	}
	return heights;
}

// Fixed mesh with per-vertex lighting. Only the camera uniforms change during playback.
export async function landscape(frame: Frame, signal: AbortSignal) {
	const h = await elevation(frame, AbortSignal.any([signal, AbortSignal.timeout(6000)]));
	signal.throwIfAborted();
	const low = Math.min(...h),
		relief = Math.max(1, Math.max(...h) - low);
	const exaggeration = Math.min(0.27 / relief, 2.7 / frame.meters);
	const vertices = new Float32Array(h.length * 6);
	const indices = new Uint16Array(grid * grid * 6);
	let k = 0;
	for (let i = 0; i < h.length; i++) {
		const x = i % width,
			y = Math.floor(i / width);
		if (x < grid && y < grid) {
			indices.set([
				i,
				i + width,
				i + 1,
				i + 1,
				i + width,
				i + width + 1,
			], k);
			k += 6;
		}
		const alt = (h[i] - low) / relief;
		const dx = h[x === grid ? i : i + 1] - h[x === 0 ? i : i - 1],
			dy = h[y === grid ? i : i + width] - h[y === 0 ? i : i - width];
		const slope = (dx * 0.8 + dy * 0.6) / Math.max(1, frame.meters * 6 / grid);
		const light = Math.min(1, Math.max(0, 0.14 + alt * 0.45 + slope * 1.35)),
			warm = alt * light * 0.93;
		vertices.set(
			[
				x * 3 / grid - 1.5,
				y * 3 / grid - 1.5,
				(h[i] - low) * exaggeration,
				((10 + 84 * light) * (1 - warm) + 255 * warm) / 255,
				((36 + 151 * light) * (1 - warm) + 221 * warm) / 255,
				((50 + 117 * light) * (1 - warm) + 161 * warm) / 255,
			],
			i * 6,
		);
	}
	function height(x: number, y: number) {
		const u = Math.max(0, Math.min(grid - 0.001, (x + 1.5) * grid / 3));
		const v = Math.max(0, Math.min(grid - 0.001, (y + 1.5) * grid / 3));
		const base = Math.floor(v) * width + Math.floor(u);
		const row = (j: number) => h[j] * (1 - u % 1) + h[j + 1] * (u % 1);
		return (row(base) * (1 - v % 1) + row(base + width) * (v % 1) - low) * exaggeration;
	}
	const canvas = document.createElement("canvas");
	canvas.width = 720;
	canvas.height = 1280;
	const context = canvas.getContext("webgl", {
		antialias: false,
		alpha: false,
	});
	if (!context) {
		throw Error("WebGL indisponible");
	}
	const gl = context;
	const release = () => gl.getExtension("WEBGL_lose_context")?.loseContext();
	signal.addEventListener("abort", release, { once: true });
	const program = gl.createProgram()!;
	function shader(type: number, source: string) {
		const part = gl.createShader(type)!;
		gl.shaderSource(part, source);
		gl.compileShader(part);
		gl.attachShader(program, part);
		gl.deleteShader(part);
	}
	shader(
		gl.VERTEX_SHADER,
		`
		attribute vec3 position, color;
		uniform vec4 eye, lens;
		varying vec3 tint;
		void main(){
			vec3 delta=position-eye.xyz;
			float depth=dot(delta.xy,lens.yx);
			float scale=eye.w/max(.24,1.-depth*.4);
			float x=delta.x*lens.x-delta.y*lens.y;
			float y=lens.w+(depth*lens.z-delta.z*.92)*scale;
			gl_Position=vec4(x*scale/180.,1.-y/320.,0.,1.);
			tint=color;
		}`,
	);
	shader(
		gl.FRAGMENT_SHADER,
		`precision mediump float;
		varying vec3 tint;
		void main(){gl_FragColor=vec4(tint,1.);}`,
	);
	gl.linkProgram(program);
	if (!gl.getProgramParameter(program, gl.LINK_STATUS)) {
		release();
		throw Error();
	}
	gl.useProgram(program);
	gl.bindBuffer(gl.ARRAY_BUFFER, gl.createBuffer());
	gl.bufferData(gl.ARRAY_BUFFER, vertices, gl.STATIC_DRAW);
	gl.bindBuffer(gl.ELEMENT_ARRAY_BUFFER, gl.createBuffer());
	gl.bufferData(gl.ELEMENT_ARRAY_BUFFER, indices, gl.STATIC_DRAW);
	for (const [i, name] of ["position", "color"].entries()) {
		const location = gl.getAttribLocation(program, name);
		gl.vertexAttribPointer(location, 3, gl.FLOAT, false, 24, i * 12);
		gl.enableVertexAttribArray(location);
	}
	const eye = gl.getUniformLocation(program, "eye"),
		lens = gl.getUniformLocation(program, "lens");
	gl.clearColor(0.025, 0.075, 0.105, 1);
	function draw(ctx: CanvasRenderingContext2D, c: Camera) {
		if (gl.isContextLost()) {
			return false;
		}
		gl.uniform4f(eye, c.x, c.y, c.z, c.zoom);
		gl.uniform4f(lens, c.cos, c.sin, c.pitch, c.horizon);
		gl.clear(gl.COLOR_BUFFER_BIT);
		gl.drawElements(gl.TRIANGLES, indices.length, gl.UNSIGNED_SHORT, 0);
		ctx.drawImage(canvas, 0, 0, 360, 640);
		return true;
	}
	return {
		height,
		draw,
	};
}
