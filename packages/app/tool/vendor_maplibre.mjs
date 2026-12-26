// Run with the repo's Bun version. Android and Vite both load classic scripts
// from this directory. Keep the module worker local, including in offline packs.
import { createHash } from 'node:crypto';
import { Script } from 'node:vm';

const version = '6.23.1';
const integrity = '9vAWeyIugeEHxp64//YDmnQmM7jEBzpxrw6iZVqwYrDo8BSz1/9H5Dy3OzlaizwDVaZEXP5pf3BvNHZOlkMm9Q==';
const url = `https://registry.npmjs.org/maplibre-gl/-/maplibre-gl-${version}.tgz`;
const bytes = process.argv[2]
  ? await Bun.file(process.argv[2]).arrayBuffer()
  : await (await fetch(url)).arrayBuffer();
if (createHash('sha512').update(new Uint8Array(bytes)).digest('base64') !== integrity) {
  throw new Error('Unexpected MapLibre package digest');
}
const files = await new Bun.Archive(bytes).files();
const read = name => files.get('package/' + name).text();
const moduleText = async name => (await read('dist/' + name)).replace(/^\/\/# sourceMappingURL=.*$/m, '');
const worker = await moduleText('maplibre-gl-worker.mjs');
const build = await Bun.build({
  entrypoints: ['./entry.js'],
  files: {
    './entry.js': `
      import * as renderer from './maplibre-gl.mjs';
      const worker = new Blob([${JSON.stringify(worker)}], {type: 'text/javascript'});
      renderer.setWorkerUrl(URL.createObjectURL(worker));
      globalThis.maplibregl = renderer;
    `,
    './maplibre-gl.mjs': await moduleText('maplibre-gl.mjs'),
  },
  format: 'iife',
  define: { 'import.meta.url': 'location.href' },
  minify: true,
  banner: `/*! MapLibre GL JS v${version} · see maplibre-license.txt · bundled by tool/vendor_maplibre.mjs */`,
});
const script = await build.outputs[0].text();
new Script(script); // Reject leftover ESM syntax before replacing the bundle.
const write = (name, data) => Bun.write(new URL('../assets/ride_map/' + name, import.meta.url), data);
await write('maplibre-gl.js', script);
await write('maplibre-gl.css', await read('dist/maplibre-gl.css'));
await write('maplibre-license.txt', await read('LICENSE.txt'));
