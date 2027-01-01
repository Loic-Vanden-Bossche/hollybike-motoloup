// The replay camera uses the same north-up Mercator pixels as the vector map.
// Elevations are metres until the mesh is built. Keep the rider, route ribbon
// and companions on the same triangles, including between DEM samples.
const RideTerrain = (() => {
  const rad = Math.PI / 180;
  const clamp = (x, a, b) => Math.max(a, Math.min(b, x));
  const mix = (a, b, t) => a + (b - a) * t;
  const tileSize = 256;
  const circumference = 40075016.686;

  const cinema = Object.freeze({
    size: 1250,
    tiles: 16,
    mesh: 288,
    workers: 4,
    mapPixels: 2400000,
    pixels: 680000,
    fps: 60,
  });
  const eco = Object.freeze({
    size: 800,
    tiles: 4,
    mesh: 104,
    workers: 2,
    mapPixels: 640000,
    pixels: 200000,
    fps: 30,
  });
  const quality = (economy) => (economy ? eco : cinema);

  function coverage(nw, width, height, world, budget = cinema.tiles) {
    // Limit both network use and decoded image memory for very long routes.
    for (let z = 12; z >= 0; z--) {
      const n = 2 ** z;
      const left = Math.floor(nw.x * n),
        top = Math.floor(nw.y * n);
      const cols = Math.ceil((nw.x + width / world) * n) - left;
      const rows = Math.ceil((nw.y + height / world) * n) - top;
      if (cols * rows <= budget) return { z, left, top, cols, rows };
    }
  }

  async function heights({ nw, width, height, world, latitude, template, economy = false }, signal) {
    const profile = quality(economy);
    const { z, left, top, cols, rows } = coverage(nw, width, height, world, profile.tiles);
    const n = 2 ** z;
    const canvas = document.createElement('canvas');
    canvas.width = cols * tileSize;
    canvas.height = rows * tileSize;
    const ctx = canvas.getContext('2d', { willReadFrequently: true });
    const jobs = [];
    for (let row = 0; row < rows; row++) {
      for (let col = 0; col < cols; col++) {
        const x = (((left + col) % n) + n) % n,
          y = clamp(top + row, 0, n - 1);
        jobs.push(async () => {
          const url = template.replace('{z}', z).replace('{x}', x).replace('{y}', y);
          const response = await fetch(url, { signal });
          if (!response.ok) throw Error('Terrain tile unavailable');
          const image = await createImageBitmap(await response.blob(), { colorSpaceConversion: 'none' });
          ctx.drawImage(image, col * tileSize, row * tileSize);
          image.close();
        });
      }
    }
    await Promise.all(
      Array.from({ length: Math.min(profile.workers, jobs.length) }, async () => {
        while (jobs.length && !signal.aborted) await jobs.shift()();
      }),
    );
    if (signal.aborted) return;
    const pixels = ctx.getImageData(0, 0, canvas.width, canvas.height).data;
    const metresPerPixel = (circumference * Math.cos(latitude * rad)) / world;
    const texel = (n * tileSize) / world;
    const x0 = (nw.x * n - left) * tileSize - 0.5;
    const y0 = (nw.y * n - top) * tileSize - 0.5;
    const stride = canvas.width;
    function altitude(i) {
      return (pixels[4 * i] * 256 + pixels[4 * i + 1] + pixels[4 * i + 2] / 256 - 32768) / metresPerPixel;
    }
    function read(x, y) {
      const u = clamp(x0 + x * texel, 0, stride - 1.001);
      const v = clamp(y0 + y * texel, 0, canvas.height - 1.001);
      const i = Math.floor(u) + Math.floor(v) * stride;
      return mix(
        mix(altitude(i), altitude(i + 1), u % 1),
        mix(altitude(i + stride), altitude(i + stride + 1), u % 1),
        v % 1,
      );
    }
    const step = Math.max(1 / texel, Math.max(width, height) / profile.mesh);
    const grid = mesh(width, height, Math.ceil(width / step), Math.ceil(height / step), read, economy);
    grid.metresPerPixel = metresPerPixel;
    grid.economy = economy;
    return grid;
  }

  // Sweep downhill from the sun, carrying the height of the skyline from
  // the previous row. This costs one pass at load time and no shadow map.
  const exaggeration = 1.9;
  const sunAzimuth = -0.53;
  const sunElevation = 0.125;
  const sunlight = [
    Math.sin(sunAzimuth) * Math.cos(sunElevation),
    -Math.cos(sunAzimuth) * Math.cos(sunElevation),
    Math.sin(sunElevation),
  ];
  function lighting(vertices, cols, rows, dx, dy, economy) {
    const stride = cols + 1;
    let above = new Float32Array(stride),
      current = new Float32Array(stride);
    const shift = (Math.tan(sunAzimuth) * dy) / dx;
    const fall = (Math.tan(sunElevation) * dy) / Math.cos(sunAzimuth);
    for (let j = 0; j <= rows; j++) {
      for (let i = 0; i <= cols; i++) {
        const index = (j * stride + i) * 5;
        const height = vertices[index + 2] * exaggeration;
        const sx = -vertices[index + 3] * exaggeration;
        const sy = -vertices[index + 4] * exaggeration;
        const incidence =
          (sx * sunlight[0] + sy * sunlight[1] + sunlight[2]) / Math.sqrt(1 + sx * sx + sy * sy);
        vertices[index + 3] = incidence;
        let shadow = 0;
        const x = i + shift;
        if (!economy && j > 0 && x >= 0 && x < cols) {
          const k = Math.floor(x);
          const obstruction = mix(above[k], above[k + 1], x - k) - fall;
          shadow = Math.max(0, obstruction - height);
        }
        current[i] = height + shadow;
        vertices[index + 4] = clamp(shadow / (dy * 1.8), 0, 1);
      }
      [above, current] = [current, above];
    }
  }

  function mesh(width, height, cols, rows, read, economy = false) {
    const dx = width / cols,
      dy = height / rows;
    const stride = cols + 1;
    const vertices = new Float32Array(stride * (rows + 1) * 5);
    const indices = new Uint32Array(cols * rows * 6);
    for (let j = 0; j <= rows; j++) {
      for (let i = 0; i <= cols; i++) {
        const x = i * dx,
          y = j * dy;
        const k = j * stride + i;
        vertices[5 * k] = x;
        vertices[5 * k + 1] = y;
        vertices[5 * k + 2] = read(x, y);
        vertices[5 * k + 3] = (read(x + dx, y) - read(x - dx, y)) / (2 * dx);
        vertices[5 * k + 4] = (read(x, y + dy) - read(x, y - dy)) / (2 * dy);
      }
    }

    lighting(vertices, cols, rows, dx, dy, economy);

    // Group contiguous indices into small patches so that a camera near
    // either end of the ride can skip most of the terrain behind it.
    const patches = [];
    let at = 0;
    for (let y = 0; y < rows; y += 16) {
      for (let x = 0; x < cols; x += 16) {
        const right = Math.min(x + 16, cols),
          bottom = Math.min(y + 16, rows);
        const first = at;
        let low = Infinity,
          high = -Infinity;
        for (let j = y; j <= bottom; j++) {
          for (let i = x; i <= right; i++) {
            const k = j * stride + i;
            low = Math.min(low, vertices[k * 5 + 2]);
            high = Math.max(high, vertices[k * 5 + 2]);
            if (i === right || j === bottom) continue;
            indices.set([k, k + stride, k + 1, k + 1, k + stride, k + stride + 1], at);
            at += 6;
          }
        }
        patches.push({
          x: ((x + right) * dx) / 2,
          y: ((y + bottom) * dy) / 2,
          radius: Math.hypot((right - x) * dx, (bottom - y) * dy) / 2,
          low,
          high,
          first,
          end: at,
        });
      }
    }
    function elevation(x, y) {
      const u = clamp(x / dx, 0, cols),
        v = clamp(y / dy, 0, rows);
      const i = Math.min(cols - 1, Math.floor(u)),
        j = Math.min(rows - 1, Math.floor(v));
      const a = u - i,
        b = v - j;
      const offset = (j * stride + i) * 5 + 2;
      const bl = vertices[offset + stride * 5],
        tr = vertices[offset + 5];
      return a + b <= 1
        ? (1 - a - b) * vertices[offset] + a * tr + b * bl
        : (a + b - 1) * vertices[offset + stride * 5 + 5] + (1 - b) * tr + (1 - a) * bl;
    }
    return { vertices, indices, patches, elevation, width, height };
  }

  const distance = (grid) => Math.min(grid.width, grid.height) * 0.18;
  // Check the line of sight from the rider back to the camera. Measure
  // densely near the rider where even a small ridge can block the view.
  function clearance(grid, aim, heading) {
    const dx = Math.sin(heading),
      dy = -Math.cos(heading);
    const z = aim.z ?? grid.elevation(aim.x, aim.y);
    const range = distance(grid) / 0.8;
    let slope = 0;
    for (let i = 1; i <= 96; i++) {
      const d = range * (i / 96) ** 1.5;
      const rise = grid.elevation(aim.x - d * dx, aim.y - d * dy) - z;
      slope = Math.max(slope, (rise * exaggeration) / d);
    }
    return Math.min(71 * rad, Math.atan2(1, slope + 0.12));
  }

  // A centred filter uses both sides of a bend. Unlike a running average
  // of rendered frames it adds no lag and gives the same view after a seek.
  function smoothPath(values, radius, passes) {
    const n = values.length - 1;
    for (let pass = 0; pass < passes; pass++) {
      let sum = values[0] * radius;
      for (let j = 0; j <= radius; j++) sum += values[j];
      values = values.map((_, i) => {
        const result = sum / (2 * radius + 1);
        sum += values[Math.min(i + radius + 1, n)] - values[Math.max(0, i - radius)];
        return result;
      });
    }
    return values;
  }

  // Compute a separate camera path once, in map pixels. The ribbon and
  // all riders still use the original, unsmoothed GPS samples.
  function flight(grid, sample) {
    const n = 1000;
    const points = Array.from({ length: n + 1 }, (_, i) => sample(i / n));
    const xs = smoothPath(points.map((p) => p.x), 18, 3);
    const ys = smoothPath(points.map((p) => p.y), 18, 3);
    const radius = distance(grid) * 0.13;
    const targets = points.map((p, i) => {
      // Bound the offset on very long tracks and land exactly on both pins.
      const delta = Math.hypot(xs[i] - p.x, ys[i] - p.y);
      const weight = Math.min(1, i / 30, (n - i) / 30, radius / Math.max(delta, 1e-6));
      return { x: mix(p.x, xs[i], weight), y: mix(p.y, ys[i], weight) };
    });
    const ground = targets.map((p) => grid.elevation(p.x, p.y));
    const altitude = smoothPath(ground, 13, 3);
    const aims = targets.map((p, i) => ({ ...p, z: Math.max(ground[i], altitude[i]) }));
    let heading = [];
    for (let i = 0; i <= n; i++) {
      const a = targets[Math.max(0, i - 20)],
        b = targets[Math.min(i + 35, n)];
      const target = Math.atan2(b.x - a.x, a.y - b.y);
      const prev = heading[i - 1] ?? target;
      const turn = Math.atan2(Math.sin(target - prev), Math.cos(target - prev));
      heading.push(prev + turn);
    }
    // Let the camera follow the valley instead of steering into every hairpin.
    // Limit yaw to ~13 degrees/second at the fastest panoramic replay speed.
    heading = smoothPath(heading, 52, 3);
    for (let i = 1; i <= n; i++) {
      const prev = heading[i - 1];
      heading[i] = clamp(heading[i], prev - 0.01, prev + 0.01);
    }
    heading = smoothPath(heading, 18, 2);
    const safe = aims.map((aim, i) =>
      Math.min(clearance(grid, aim, heading[i]), clearance(grid, points[i], heading[i])),
    );
    // Anticipate ridges in both directions. Never smooth through the safe pitch.
    for (let i = 1; i <= n; i++) safe[i] = Math.min(safe[i], safe[i - 1] + 0.003);
    for (let i = n - 1; i >= 0; i--) safe[i] = Math.min(safe[i], safe[i + 1] + 0.003);
    const pitch = smoothPath(safe, 16, 3).map((value, i) => Math.min(value, safe[i]));
    // Frame the road ahead. The wider window looks a little further into
    // the bend than the rider so the camera pulls back before the turn.
    const turns = heading.map((_, i) => heading[Math.min(n, i + 30)] - heading[Math.max(0, i - 12)]);
    const bend = smoothPath(turns, 11, 1);
    return (fraction) => {
      const x = fraction * n,
        i = Math.min(n - 1, Math.floor(x));
      const turn = mix(bend[i], bend[i + 1], x - i);
      const curve = clamp(Math.abs(turn) / 0.5, 0, 1);
      const a = aims[i],
        b = aims[i + 1],
        t = x - i;
      return {
        aim: { x: mix(a.x, b.x, t), y: mix(a.y, b.y, t), z: mix(a.z, b.z, t) },
        approach: 1.26 - 0.12 * curve * curve * (3 - 2 * curve),
        bank: 0.012 * Math.tanh(turn),
        heading: mix(heading[i], heading[i + 1], x - i),
        pitch: mix(pitch[i], pitch[i + 1], x - i),
      };
    };
  }

  // Perspective projection in map pixels. Pitch is measured from the vertical.
  function camera(grid, rider, heading, zoom, focus, viewport, pitch, bank = 0, target) {
    const forward = [Math.sin(heading), -Math.cos(heading)];
    const { width, height, elevation } = grid;
    const span = Math.min(width, height);
    const range = distance(grid) / zoom;
    const focal = Math.max(viewport.width * 0.72, viewport.height * 0.64);
    // At high zoom, reduce the offset continuously instead of snapping back
    // to the rider. Even at minimum depth, focal * offset / (range - offset)
    // must fit inside the central part of the screen.
    let aim = rider;
    if (target) {
      const limit = Math.min(viewport.width * 0.32, viewport.height * 0.18);
      const radius = (range * limit) / (focal + limit);
      const ground = elevation(rider.x, rider.y);
      const delta = Math.hypot(target.x - rider.x, target.y - rider.y, (target.z - ground) * exaggeration);
      const t = Math.min(1, radius / Math.max(delta, 1e-6));
      aim = { x: mix(rider.x, target.x, t), y: mix(rider.y, target.y, t), z: mix(ground, target.z, t) };
    }
    const z = aim.z ?? elevation(aim.x, aim.y);
    pitch = Math.min(pitch ?? Infinity, clearance(grid, aim, heading));
    const sin = Math.sin(pitch),
      cos = Math.cos(pitch);
    const roll = [Math.cos(bank), Math.sin(bank)];
    // Include the screen corners swept out when the horizon banks.
    const margin = Math.abs(roll[1]) * Math.hypot(viewport.width, viewport.height);
    function visible(patch) {
      const x = patch.x - aim.x,
        y = patch.y - aim.y;
      const ahead = x * forward[0] + y * forward[1] + patch.radius;
      const depth = range + ahead * sin - (patch.low - z) * exaggeration * cos;
      if (depth <= 0) return false;
      const side = y * forward[0] - x * forward[1];
      const edge = side < 0 ? focus.x : viewport.width - focus.x;
      if ((Math.abs(side) - patch.radius) * focal > depth * (edge + margin)) return false;
      const down = -ahead * cos - (patch.high - z) * exaggeration * sin;
      return down * focal <= depth * (viewport.height - focus.y + margin);
    }
    function obscured(point) {
      const x = aim.x - range * sin * forward[0],
        y = aim.y - range * sin * forward[1];
      const h = z + (range * cos) / exaggeration;
      const end = elevation(point.x, point.y);
      for (let i = 1; i < 80; i++) {
        const t = i / 80;
        if (elevation(mix(x, point.x, t), mix(y, point.y, t)) > mix(h, end, t) + span * 0.001) return true;
      }
      return false;
    }
    function project(point) {
      const x = point.x - aim.x,
        y = point.y - aim.y;
      const up = (elevation(point.x, point.y) - z) * exaggeration;
      const ahead = x * forward[0] + y * forward[1];
      const depth = range + ahead * sin - up * cos;
      if (depth <= 0) return { x: -1000, y: -1000 };
      const right = y * forward[0] - x * forward[1];
      const down = -ahead * cos - up * sin;
      return {
        x: focus.x + ((right * roll[0] + down * roll[1]) * focal) / depth,
        y: focus.y + ((down * roll[0] - right * roll[1]) * focal) / depth,
      };
    }
    return {
      project,
      obscured,
      visible,
      roll,
      forward,
      center: [aim.x, aim.y, z],
      sin,
      cos,
      focal,
      range,
      exaggeration,
      focus,
      viewport,
    };
  }

  // One camera for the terrain and the metric-coloured route.
  const transform = `
    uniform vec3 center;
    uniform vec2 forward, tilt, focus, viewport, roll;
    uniform float focal, range, exaggeration;
    vec4 project(vec3 position) {
      vec3 delta = position - center;
      float along = dot(delta.xy, forward);
      float up = delta.z * exaggeration;
      float depth = range + along * tilt.x - up * tilt.y;
      vec2 offset = vec2(dot(delta.xy, vec2(-forward.y, forward.x)), -along * tilt.y - up * tilt.x);
      offset = mat2(roll.x, -roll.y, roll.y, roll.x) * offset;
      vec2 ndc = 2. * (focus * depth + offset * focal) / viewport - depth;
      return vec4(ndc.x, -ndc.y, depth - range * .04, depth);
    }`;
  // Reconstruct a world-space view ray. The horizon, cloud bank and sun
  // rotate with the camera, including while orbiting a paused replay.
  const skyVertex = `
    out vec3 ray;
    void main() {
      vec2 uv = vec2(gl_VertexID == 1 ? 2. : 0., gl_VertexID == 2 ? 2. : 0.);
      gl_Position = vec4(uv * 2. - 1., 1., 1.);
      vec2 offset = (uv * viewport - vec2(focus.x, viewport.y-focus.y)) / focal;
      offset = mat2(roll.x, -roll.y, roll.y, roll.x) * offset;
      ray.xy = forward * (tilt.x + offset.y * tilt.y) + vec2(-forward.y,forward.x) * offset.x;
      ray.z = offset.y * tilt.x - tilt.y;
    }`;
  // The panorama owns its own shaders. Shade by luminance after lighting
  // so terrain, contours and atmospheric depth survive a club recoloring.
  const clubFragment = `
    uniform bool customMap;
    uniform vec3 mapBase, mapAccent, mapInk;
    vec3 grade(vec3 source, bool lightMode) {
      if (!customMap) return source;
      float v = clamp(dot(source, vec3(.2126, .7152, .0722)), 0., 1.);
      if (lightMode) v = 1. - v;
      return v < .6 ? mix(mapBase, mapAccent, v / .6) :
                      mix(mapAccent, mapInk, (v - .6) / .4);
    }
  `;
  const skyFragment = `
    uniform vec3 sunlight;
    uniform sampler2D grain;
    uniform bool day, economy;
    uniform float phase;
    in vec3 ray;
    out vec4 color;
    void main() {
      vec3 r = normalize(ray);
      float y = max(0.,r.z);
      float distance = length(r-sunlight);
      float glow = exp(-2.2 * distance);
      vec3 zenith = day ? vec3(.16,.54,.79) : vec3(.025,.073,.18);
      vec3 mist = day ? vec3(.77,.87,.91) : vec3(.37,.5,.68);
      vec3 horizon = mix(mist, vec3(1.,.72,.47),min(1.,glow*1.65));
      vec3 sky = mix(horizon,zenith,1.-exp(-y * 4.1));
      if (!economy) {
        vec2 plane = r.xy * vec2(.52,.92) / max(.06,y+.15);
        plane.x += .07 * phase;
        float vapor = texture(grain,plane*.085).r*.52 + texture(grain,plane*.19).r*.31 +
          texture(grain,plane*.42).r*.17;
        float cloud = smoothstep(.44,.82,vapor) * smoothstep(.01,.17,y);
        vec3 cloudColor = mix(day ? vec3(1.) : vec3(.64,.69,.79),vec3(1.,.73,.51),glow);
        sky = mix(sky,cloudColor,cloud*.40);
      }
      sky += vec3(1.,.57,.25) * (glow*glow*.53 + .77*exp(-distance*14.));
      sky += vec3(.99,.88,.65) * (1.-smoothstep(.017,.020,distance));
      color = vec4(grade(sky, day),1.);
    }`;
  const landVertex = `
    layout(location=0) in vec3 position;
    layout(location=1) in vec2 lighting;
    uniform vec2 bounds;
    out vec2 uv;
    out float light, shadow, distanceToEye, altitude;
    out vec3 ray;
    void main() {
      gl_Position = project(position);
      uv = position.xy / bounds;
      altitude = position.z;
      distanceToEye = gl_Position.w;
      light = lighting.x-.20;
      shadow = lighting.y;
      ray = vec3(position.xy-center.xy + forward * range * tilt.x,
                 (position.z-center.z)*exaggeration-range*tilt.y);
    }`;
  const landFragment = `
    uniform sampler2D basemap, grain;
    uniform float span, metresPerPixel, phase;
    uniform bool day, economy;
    uniform vec3 sunlight;
    in vec2 uv;
    in vec3 ray;
    in float light, shadow, distanceToEye, altitude;
    out vec4 color;
    void main() {
      vec3 map = texture(basemap, uv).rgb;
      // Saturated blue is reserved by the offscreen map for lakes.
      float water = smoothstep(customMap ? .68 : .22,.82,map.b - max(map.r, map.g));
      float height = altitude * metresPerPixel;
      float high = smoothstep(200., 1550., height);
      vec3 base = day ? vec3(.91,.93,.90) : vec3(.075,.137,.2);
      vec3 pine = day ? vec3(.33,.64,.50) : vec3(.045,.29,.26);
      vec3 valley = day ? vec3(.73,.84,.72) : vec3(.06,.19,.22);
      vec3 tint = mix(valley, pine, smoothstep(0., 850., height));
      tint = mix(tint, vec3(.56,.59,.53), smoothstep(1150., 2200., height));
      map = mix(map, base, smoothstep(.11,.38,map.b-max(map.r,map.g)));
      float land = 1.-smoothstep(.035,.18,length(map-base));
      vec3 terrain = map + (tint-base) * land;

      float depth = distanceToEye/span;
      float edge = min(min(uv.x, 1.-uv.x), min(uv.y, 1.-uv.y));
      float haze = max(smoothstep(.13, .80, depth), 1.-smoothstep(.0, .08, edge));
      vec3 mist = day ? vec3(.77,.87,.91) : vec3(.37,.50,.68);
      if (economy) {
        terrain *= 1. + min(0.,light)*.75;
        terrain += vec3(.82,.56,.27) * max(0., light) * .78;
        // One broad reflection without additional texture reads or ripples.
        vec3 lake = mix(vec3(.02,.31,.43), vec3(.45,.83,.80), smoothstep(.04,.40,depth));
        float highlight = max(0., dot(normalize(vec3(ray.xy,-ray.z)),sunlight));
        float gleam = smoothstep(.88,1.,highlight);
        lake += vec3(.31,.22,.11)*gleam;
        mist = mix(mist,vec3(1.,.75,.54),gleam);
        color = vec4(grade(mix(mix(terrain,lake,water),mist,haze), day),1.);
        return;
      }

      // Fine topographic bands fade where subpixel contours would shimmer.
      float level = height / 150.;
      float pixel = max(.001, fwidth(level));
      float contour = abs(fract(level + .5)-.5) / pixel;
      float band = (1.-smoothstep(.0,1.1,contour)) * (1.-smoothstep(.13,.5,pixel));
      float detail = texture(grain, uv*23.).r - .5;
      float fleck = texture(grain, uv*7.).r - .5;
      terrain += ((day ? -.075 : .048) * band + .15*detail + .105*fleck) * land;
      terrain *= 1. + min(0., light) * (day ? .73 : .86);
      vec3 sun = mix(vec3(1.,.51,.19), vec3(1.,.84,.55), high);
      float face = smoothstep(.05,.56,light + .14*high + .10*fleck);
      terrain = mix(terrain, sun, face * (.47+.27*high)*(1.-shadow));
      terrain = mix(terrain, vec3(.94,.95,.94) * (.8+.35*light), smoothstep(1950.,2800.,height));

      terrain = mix(terrain, terrain*vec3(.54,.65,.79) + vec3(.018,.035,.064), shadow*.82);

      vec3 sight = normalize(ray);
      float glow = exp(-2.2*length(sight-sunlight));
      vec3 reflected = vec3(sight.xy,-sight.z);
      float glint = pow(max(0.,dot(reflected,sunlight)),22.);
      float ripple = texture(grain,uv*vec2(11.,42.) + vec2(.05,.11)*phase).r;
      vec3 blue = day ? vec3(.08,.52,.62) : vec3(.01,.25,.37);
      vec3 surface = mix(blue,vec3(.40,.81,.77),smoothstep(.09,.36,depth));
      surface *= 1.-shadow*.27;
      surface += .105*(ripple-.5) + .065*fleck;
      surface += vec3(1.,.65,.25)*glint*(.38+.75*smoothstep(.55,.95,ripple+.25*detail))*(1.-shadow);
      terrain = mix(terrain,surface,water);

      vec3 air = mix(mist,vec3(1.,.72,.47),min(1.,glow*1.65));
      terrain += vec3(1.,.57,.25)*glow*glow*.55*smoothstep(.10,.40,depth);
      color = vec4(grade(mix(terrain, air, haze), day), 1.);
    }`;
  // A rounded capsule per GPS segment avoids both gaps and inverted joins
  // on hairpins. Render all casings before the cores so short steps overlap.
  const lineVertex = `
    layout(location=0) in vec4 a;
    layout(location=1) in vec4 b;
    uniform bool outline;
    flat out vec2 progress;
    flat out float span, radius;
    out vec2 uv;
    void main() {
      vec4 p = project(a.xyz), q = project(b.xyz);
      if (min(p.w, q.w) < range * .018) {
        gl_Position = vec4(2.,2.,2.,1.);
        return;
      }
      vec2 start = p.xy / p.w, finish = q.xy / q.w;
      vec2 axis = (finish - start) * viewport * .5;
      span = length(axis);
      axis = span > .001 ? axis / span : vec2(1., 0.);
      float scale = clamp(2. * range / (p.w + q.w), .45, 1.55);
      radius = (outline ? 4.65 : 3.05) * scale;
      float extent = radius + .8;
      bool end = gl_VertexID % 4 >= 2;
      vec2 offset = vec2(end ? extent : -extent, gl_VertexID % 2 == 0 ? extent : -extent);
      uv = vec2(end ? span : 0., 0.) + offset;
      vec2 xy = (end ? finish : start) + 2. * mat2(axis, vec2(-axis.y, axis.x)) * offset / viewport;
      // Slight depth bias for the edges that straddle a slope.
      gl_Position = vec4(xy, (end ? q.z / q.w : p.z / p.w) - .0006 * scale, 1.);
      progress = vec2(a.w, b.w);
    }`;
  const lineFragment = `
    uniform float fraction, transition;
    uniform sampler2D palette;
    uniform bool day, outline;
    flat in vec2 progress;
    flat in float span, radius;
    in vec2 uv;
    out vec4 color;
    void main() {
      float d = length(vec2(uv.x - clamp(uv.x, 0., span), uv.y));
      float u = mix(progress.x, progress.y, clamp(uv.x / max(.001, span), 0., 1.));
      vec3 ink = customMap ? mapBase : day ? vec3(1., 1., .98) : vec3(.015, .095, .125);
      vec3 next = customMap ? mix(mapBase, mapAccent, .72) : day ? vec3(.06,.34,.36) : vec3(.71,.91,.94);
      vec3 metric = texture(palette, vec2(u, .25 + .5 * transition)).rgb;
      vec3 fill = u <= fraction ? metric : next;
      float width = u <= fraction ? radius : radius * .78;
      color = vec4(outline ? ink : fill, 1. - smoothstep(width-.65, width+.65, d));
    }`;

  // Subdivide sparse itineraries on the same heightfield as recorded trips.
  // Limit additional vertices even for tracks with large GPS jumps.
  function ribbon(grid, xy, points) {
    const total = points.at(-1)[2] || 1;
    const vertices = [];
    const step = Math.min(grid.width, grid.height) / 400;
    function append(x, y, d) {
      vertices.push(x, y, grid.elevation(x, y), d / total);
    }
    append(xy[0].x, xy[0].y, 0);
    for (let i = 1; i < xy.length; i++) {
      const a = xy[i - 1],
        b = xy[i];
      const count = Math.min(
        1 + Math.ceil(12000 / xy.length),
        Math.max(1, Math.ceil(Math.hypot(b.x - a.x, b.y - a.y) / step)),
      );
      for (let j = 1; j <= count; j++) {
        const t = j / count;
        append(mix(a.x, b.x, t), mix(a.y, b.y, t), mix(points[i - 1][2], points[i][2], t));
      }
    }
    return new Float32Array(vertices);
  }

  function program(gl, vertex, fragment) {
    const pipeline = gl.createProgram();
    function attach(type, code) {
      const shader = gl.createShader(type);
      gl.shaderSource(shader, '#version 300 es\nprecision highp float;\n' + code);
      gl.compileShader(shader);
      if (!gl.getShaderParameter(shader, gl.COMPILE_STATUS)) throw Error(gl.getShaderInfoLog(shader));
      gl.attachShader(pipeline, shader);
      gl.deleteShader(shader);
    }
    attach(gl.VERTEX_SHADER, transform + vertex);
    attach(gl.FRAGMENT_SHADER, clubFragment + fragment);
    gl.linkProgram(pipeline);
    if (!gl.getProgramParameter(pipeline, gl.LINK_STATUS)) throw Error(gl.getProgramInfoLog(pipeline));
    const locations = new Map();
    function uniform(name) {
      if (!locations.has(name)) locations.set(name, gl.getUniformLocation(pipeline, name));
      return locations.get(name);
    }
    let lastPalette;
    function use(view, day, club) {
      gl.useProgram(pipeline);
      if (lastPalette !== club) {
        lastPalette = club;
        gl.uniform1i(uniform('customMap'), !!club);
        if (club) {
          const rgb = hex => [1, 3, 5].map(i => parseInt(hex.slice(i, i + 2), 16) / 255);
          gl.uniform3fv(uniform('mapBase'), rgb(club.base));
          gl.uniform3fv(uniform('mapAccent'), rgb(club.accent));
          gl.uniform3fv(uniform('mapInk'), rgb(club.ink));
        }
      }
      gl.uniform3fv(uniform('center'), view.center);
      gl.uniform2fv(uniform('forward'), view.forward);
      gl.uniform2fv(uniform('roll'), view.roll);
      gl.uniform2f(uniform('tilt'), view.sin, view.cos);
      gl.uniform2f(uniform('viewport'), view.viewport.width, view.viewport.height);
      gl.uniform2f(uniform('focus'), view.focus.x, view.focus.y);
      gl.uniform1f(uniform('range'), view.range);
      gl.uniform1f(uniform('focal'), view.focal);
      gl.uniform1f(uniform('exaggeration'), view.exaggeration);
      gl.uniform1i(uniform('day'), day);
    }
    return { uniform, use };
  }

  function create(canvas) {
    const gl = canvas.getContext('webgl2', { alpha: true, antialias: false, premultipliedAlpha: false });
    if (!gl) throw Error('Terrain context unavailable');
    const sky = program(gl, skyVertex, skyFragment);
    const land = program(gl, landVertex, landFragment);
    const line = program(gl, lineVertex, lineFragment);
    const gridBuffer = gl.createBuffer(),
      indexBuffer = gl.createBuffer(),
      pathBuffer = gl.createBuffer();
    const pathIndices = gl.createBuffer();
    const base = gl.createTexture(),
      palette = gl.createTexture();
    // A repeatable, mipmapped texture keeps surface detail fixed to the
    // ground through camera turns. No per-frame CPU noise generation.
    const grain = gl.createTexture();
    const noise = new Uint8Array(128 * 128);
    let seed = 37;
    for (let i = 0; i < noise.length; i++) {
      seed = (Math.imul(seed, 1664525) + 1013904223) >>> 0;
      noise[i] = seed >>> 24;
    }
    gl.activeTexture(gl.TEXTURE1);
    gl.bindTexture(gl.TEXTURE_2D, grain);
    gl.texImage2D(gl.TEXTURE_2D, 0, gl.R8, 128, 128, 0, gl.RED, gl.UNSIGNED_BYTE, noise);
    gl.generateMipmap(gl.TEXTURE_2D);
    gl.activeTexture(gl.TEXTURE0);
    let pathCount;
    function attribute(index, count, stride, offset) {
      gl.enableVertexAttribArray(index);
      gl.vertexAttribPointer(index, count, gl.FLOAT, false, stride * 4, offset * 4);
    }
    const ground = gl.createVertexArray(),
      route = gl.createVertexArray();
    gl.bindVertexArray(ground);
    gl.bindBuffer(gl.ARRAY_BUFFER, gridBuffer);
    gl.bindBuffer(gl.ELEMENT_ARRAY_BUFFER, indexBuffer);
    attribute(0, 3, 5, 0);
    attribute(1, 2, 5, 3);
    gl.bindVertexArray(route);
    gl.bindBuffer(gl.ARRAY_BUFFER, pathBuffer);
    gl.bindBuffer(gl.ELEMENT_ARRAY_BUFFER, pathIndices);
    attribute(0, 4, 8, 0);
    attribute(1, 4, 8, 4);
    gl.bindVertexArray(null);

    function load(grid, xy, points) {
      gl.bindVertexArray(ground);
      gl.bufferData(gl.ELEMENT_ARRAY_BUFFER, grid.indices, gl.STATIC_DRAW);
      gl.bindBuffer(gl.ARRAY_BUFFER, gridBuffer);
      gl.bufferData(gl.ARRAY_BUFFER, grid.vertices, gl.STATIC_DRAW);
      const path = ribbon(grid, xy, points);
      // Batch all segments. Thousands of tiny instances are expensive on
      // software renderers and some mobile drivers.
      const segments = path.length / 4 - 1;
      const vertices = new Float32Array(segments * 32);
      const indices = new Uint32Array(segments * 6);
      for (let i = 0; i < segments; i++) {
        const endpoints = path.subarray(i * 4, i * 4 + 8);
        for (let j = 0; j < 4; j++) vertices.set(endpoints, i * 32 + j * 8);
        const k = i * 4;
        indices.set([k, k + 1, k + 2, k + 2, k + 1, k + 3], i * 6);
      }
      pathCount = indices.length;
      gl.bindVertexArray(route);
      gl.bindBuffer(gl.ARRAY_BUFFER, pathBuffer);
      gl.bufferData(gl.ARRAY_BUFFER, vertices, gl.STATIC_DRAW);
      gl.bufferData(gl.ELEMENT_ARRAY_BUFFER, indices, gl.STATIC_DRAW);
      gl.bindVertexArray(null);
    }
    function texture(target, image) {
      gl.bindTexture(gl.TEXTURE_2D, target);
      gl.texImage2D(gl.TEXTURE_2D, 0, gl.RGBA, gl.RGBA, gl.UNSIGNED_BYTE, image);
      gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_WRAP_S, gl.CLAMP_TO_EDGE);
      gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_WRAP_T, gl.CLAMP_TO_EDGE);
      gl.texParameteri(
        gl.TEXTURE_2D,
        gl.TEXTURE_MIN_FILTER,
        target === base ? gl.LINEAR_MIPMAP_LINEAR : gl.LINEAR,
      );
      if (target === base) gl.generateMipmap(gl.TEXTURE_2D);
    }
    function draw(grid, view, fraction, day, transition, club) {
      gl.viewport(0, 0, canvas.width, canvas.height);
      gl.clear(gl.COLOR_BUFFER_BIT | gl.DEPTH_BUFFER_BIT);
      gl.enable(gl.DEPTH_TEST);
      gl.disable(gl.BLEND);
      function atmosphere(pass) {
        pass.use(view, day, club);
        gl.uniform1i(pass.uniform('grain'), 1);
        gl.uniform3fv(pass.uniform('sunlight'), sunlight);
        gl.uniform1i(pass.uniform('economy'), grid.economy);
        gl.uniform1f(pass.uniform('phase'), fraction);
      }
      atmosphere(land);
      gl.uniform2f(land.uniform('bounds'), grid.width, grid.height);
      gl.uniform1f(land.uniform('metresPerPixel'), grid.metresPerPixel);
      gl.uniform1f(land.uniform('span'), Math.min(grid.width, grid.height));

      gl.bindTexture(gl.TEXTURE_2D, base);
      gl.bindVertexArray(ground);
      let first = 0,
        end = 0;
      for (const patch of grid.patches) {
        if (!view.visible(patch)) continue;
        if (patch.first !== end) {
          if (end > first) gl.drawElements(gl.TRIANGLES, end - first, gl.UNSIGNED_INT, first * 4);
          first = patch.first;
        }
        end = patch.end;
      }
      if (end > first) gl.drawElements(gl.TRIANGLES, end - first, gl.UNSIGNED_INT, first * 4);
      // Only shade sky pixels beyond the terrain.
      atmosphere(sky);
      gl.bindVertexArray(null);
      gl.depthFunc(gl.LEQUAL);
      gl.drawArrays(gl.TRIANGLES, 0, 3);
      gl.depthFunc(gl.LESS);
      gl.enable(gl.BLEND);
      gl.blendFuncSeparate(gl.SRC_ALPHA, gl.ONE_MINUS_SRC_ALPHA, gl.ONE, gl.ONE_MINUS_SRC_ALPHA);
      line.use(view, day, club);
      gl.uniform1f(line.uniform('fraction'), fraction);
      gl.uniform1f(line.uniform('transition'), transition);
      gl.bindTexture(gl.TEXTURE_2D, palette);
      gl.bindVertexArray(route);
      gl.depthMask(false);
      for (const outline of [1, 0]) {
        gl.uniform1i(line.uniform('outline'), outline);
        gl.drawElements(gl.TRIANGLES, pathCount, gl.UNSIGNED_INT, 0);
      }
      gl.depthMask(true);
      gl.bindVertexArray(null);
    }
    return {
      load,
      draw,
      background: (image) => texture(base, image),
      palette: (image) => texture(palette, image),
    };
  }
  return { create, quality, heights, mesh, coverage, camera, flight, ribbon };
})();
if (typeof module !== 'undefined') module.exports = RideTerrain;
