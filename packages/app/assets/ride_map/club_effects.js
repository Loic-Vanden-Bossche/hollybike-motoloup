// Shared by the Android WebView and the browser studio. Draw in logical button
// coordinates so the same motifs fit the preview and the club page.
export const { styles, paint } = (() => {
  'use strict';
  const styles = {
    virage: {
      label: 'Virage',
      motif: 'Trajectoire',
      duration: 920,
      accent: '',
      action: '',
      shield: ['#a2390a', '#ffa669'],
      draw: virage,
    },
    grenat: {
      label: 'Grenat',
      motif: 'Onde de laque',
      duration: 880,
      accent: '#8d4558',
      action: '#aa6046',
      shield: ['#792535', '#f0b4a1'],
      draw: grenat,
    },
    glacier: {
      label: 'Glacier',
      motif: 'Prisme',
      duration: 740,
      accent: '#449de4',
      action: '#70ddce',
      shield: ['#0e4b60', '#96f1ed'],
      draw: glacier,
    },
    dune: {
      label: 'Dune',
      motif: 'Sable en mouvement',
      duration: 1040,
      accent: '#e1aa63',
      action: '#e7784c',
      shield: ['#8c381b', '#ffae69'],
      draw: dune,
    },
    lilas: {
      label: 'Lilas',
      motif: 'Aurore',
      duration: 1080,
      accent: '#ab82fa',
      action: '#fa789c',
      shield: ['#772c77', '#ffb9da'],
      draw: lilas,
    },
    foret: {
      label: 'Forêt',
      motif: 'Canopée',
      duration: 1040,
      accent: '#70bc70',
      action: '#c7d96b',
      shield: ['#335525', '#cfe985'],
      draw: foret,
    },
    rallye: {
      label: 'Rallye',
      motif: 'Départ lancé',
      duration: 620,
      accent: '#ed5267',
      action: '#efaa26',
      shield: ['#78440a', '#ffbd42'],
      draw: rallye,
    },
    chrome: {
      label: 'Chrome',
      motif: 'Reflet mobile',
      duration: 820,
      accent: '#445467',
      action: '#535f70',
      draw: chrome,
    },
  };
  const TAU = Math.PI * 2,
    sin = Math.sin,
    cos = Math.cos,
    pi = Math.PI;
  const limit = (x) => Math.max(0, Math.min(1, x));
  const ease = (x) => 0.5 - 0.5 * cos(pi * limit(x));
  const hash = (i) => {
    const n = sin(i * 387.395 + 43.5) * 1344.562;
    return n - Math.floor(n);
  };
  function mix(a, b, x) {
    return (
      '#' +
      [1, 3, 5]
        .map((k) =>
          Math.round(parseInt(a.slice(k, k + 2), 16) * (1 - x) + parseInt(b.slice(k, k + 2), 16) * x)
            .toString(16)
            .padStart(2, '0'),
        )
        .join('')
    );
  }
  function gradient(c, x1, y1, x2, y2, colors) {
    const g = c.createLinearGradient(x1, y1, x2, y2);
    colors.forEach((v, i) =>
      Array.isArray(v) ? g.addColorStop(v[0], v[1]) : g.addColorStop(i / (colors.length - 1), v),
    );
    return g;
  }
  function fill(c, col, x = 0, y = 0, w = 336, h = 56) {
    c.fillStyle = col;
    c.fillRect(x, y, w, h);
  }
  function poly(c, col, points) {
    c.beginPath();
    for (const [x, y] of points) c.lineTo(x, y);
    c.closePath();
    c.fillStyle = col;
    c.fill();
  }
  function dot(c, x, y, r, ink) {
    c.beginPath();
    c.arc(x, y, r, 0, TAU);
    c.fillStyle = ink;
    c.fill();
  }
  function glow(c, x, y, r, ink, alpha = 1, sy = 1) {
    c.save();
    c.translate(x, y);
    c.scale(1, sy);
    const g = c.createRadialGradient(0, 0, 0, 0, 0, r);
    g.addColorStop(0, ink);
    g.addColorStop(1, ink + '00');
    c.globalAlpha *= alpha;
    fill(c, g, -r, -r, r * 2, r * 2);
    c.restore();
  }
  function line(c, path, col, stroke = 1) {
    c.lineWidth = stroke;
    c.strokeStyle = col;
    c.stroke(path);
  }
  function leaf(c, x, y, s, a, col, vein) {
    c.save();
    c.translate(x, y);
    c.rotate(a);
    c.scale(s, s);
    const p = new Path2D('M0 0 Q4 -12 29 -3 Q17 11 0 0');
    c.fillStyle = col;
    c.fill(p);
    line(c, new Path2D('M0 0 Q8 -2 23 -3'), vein, 0.62);
    c.restore();
  }

  function chrome(c, day, { wave, pulse, origin, u }) {
    const offset = -35 * wave + 44 * (origin - 0.5) * pulse;
    fill(
      c,
      gradient(c, offset, -5, 326 + offset, 105, [
        [0, '#91a0b0'],
        [0.11, '#ebf3fb'],
        [0.21, '#ffffff'],
        [0.32, '#c6d2e0'],
        [0.46, '#e5eaf3'],
        [0.56, '#fbfcff'],
        [0.68, '#bfcbda'],
        [0.755, '#98a7bc'],
        [0.83, '#d7e1ee'],
        [0.93, '#fff'],
        [1, '#b3bfce'],
      ]),
    );
    for (let i = 0; i < 88; i++)
      fill(c, i % 2 ? '#ffffff24' : '#2132540a', 0, i * 0.7, 336, 0.18 + hash(i) * 0.23);
    const x = 464 * u - 64;
    fill(
      c,
      gradient(c, x - 86, 0, x + 68, 57, ['#ffffff00', '#ffffff38', '#ffffffee', '#ffffff25', '#ffffff00']),
    );
    glow(c, x, 1, 39, '#ffffff', 0.98, 0.25);
    fill(c, '#ffffff99', 0, 0, 336, 1);
    fill(c, '#475a792c', 0, 55, 336, 1);
  }

  function virage(c, day, { u, pulse }) {
    fill(
      c,
      gradient(
        c,
        0,
        0,
        315,
        38,
        day ? ['#843411', '#aa3d12', '#a83911', '#7f3010'] : ['#ffc784', '#ff965c', '#ff9557', '#ffbd71'],
      ),
    );
    const road = new Path2D(
      'M-25 46 C12 66 8 11 42 13 S71 62 104 48 S132 0 167 8 S182 59 227 48 S250 8 280 10 S303 57 361 22',
    );
    for (let k = -3; k <= 3; k++) {
      c.save();
      c.translate(k * 4, -k * 5);
      line(c, road, day ? '#ffd9ba3a' : '#772b1c2b', k === 0 ? 2 : 1);
      c.restore();
    }
    c.save();
    c.setLineDash([66, 490]);
    c.lineDashOffset = 76 - 550 * u;
    line(c, road, day ? '#fff8dd' : '#8c3012', 2.4);
    c.restore();
    glow(c, 282 * u + 26, 45, 58, day ? '#ffb471' : '#ffe3bd', pulse * 0.4, 0.26);
    const span = Math.min(3, Math.floor(u * 4)),
      at = u * 4 - span,
      rev = 1 - at;
    const curves = [
      [13, 13, 62, 48],
      [48, 34, 0, 8],
      [8, 16, 59, 48],
      [48, 37, 8, 10],
    ];
    const xs = [
      [42, 76, 71, 104],
      [104, 137, 132, 167],
      [167, 202, 182, 227],
      [227, 272, 250, 280],
    ];
    function bezier([a, b, d, e]) {
      return a * rev ** 3 + 3 * b * rev * rev * at + 3 * d * rev * at * at + e * at ** 3;
    }
    const px = bezier(xs[span]),
      py = bezier(curves[span]);
    c.save();
    c.globalAlpha *= limit(pulse * 5);
    glow(c, px, py, 22, '#fff6b8', 0.8);
    dot(c, px, py, 5.3, '#153e38');
    dot(c, px, py, 3.8, '#75ffdb');
    c.restore();
    for (const [x, y] of [
      [42, 13],
      [280, 10],
    ]) {
      dot(c, x, y, 4.6, day ? '#16302f' : '#16332f');
      dot(c, x, y, 2.7, '#7bf8db');
    }
  }

  function grenat(c, day, { wave, pulse, origin, u }) {
    const x = 336 * origin;
    fill(
      c,
      gradient(
        c,
        0,
        -12,
        70,
        97,
        day ? ['#481726', '#95344d', '#702238', '#b1604e'] : ['#b77674', '#edb398', '#d88785', '#f3c1a6'],
      ),
    );
    glow(c, 38 + wave * 16, 2, 65, day ? '#e78259' : '#ffe0b4', 0.8, 0.7);
    glow(c, 278 - wave * 30, 62, 103, day ? '#420018' : '#bb5261', 0.84, 0.85);
    for (const [rx, ry, r] of [
      [-13, 72, 98],
      [340, -42, 104],
      [x, 33, 237 * u],
      [x, 33, 164 * u],
    ]) {
      c.save();
      c.translate(rx, ry);
      c.scale(1, 0.73);
      c.rotate(-0.43);
      c.globalAlpha *= rx === x ? Math.sqrt(pulse) : 0.9;
      const path = new Path2D();
      path.ellipse(0, 0, r, r * 0.79, 0, 0, TAU);
      for (const [d, stroke, a] of [
        [0, 12, 0.06],
        [0, 6, 0.12],
        [0, 2, 0.28],
        [0, 0.8, 0.82],
        [7, 1, 0.28],
      ]) {
        c.save();
        c.globalAlpha *= a;
        c.translate(0, d);
        line(c, path, gradient(c, -r, 0, r, 3, ['#fff3c512', '#fff3c5', '#ffc3a23d', '#fff4d9']), stroke);
        c.restore();
      }
      c.restore();
    }
  }

  function glacier(c, day, { phase, pulse, u }) {
    const colors = day
      ? ['#124864', '#106966', '#165278', '#116779', '#3b8c87', '#245383', '#0e5969']
      : ['#86f3e7', '#56cbdc', '#a0f1fc', '#b9f1fb', '#42b4cc', '#9dbffa', '#e2ffff'];
    fill(c, gradient(c, 0, 0, 336, 0, [colors[1], colors[3], colors[5]]));
    const nodes = [];
    for (let j = 0; j < 3; j++) {
      nodes[j] = [];
      for (let i = 0; i < 13; i++) {
        const k = i + j * 13,
          shift = sin(i * 0.7 + phase) * pulse * 11;
        nodes[j].push([
          i * 34 - 29 + hash(k) * 25 + shift,
          (j - 1) * 49 + 15 + hash(k + 44) * 25 + shift * 0.5,
        ]);
      }
    }
    for (let j = 0; j < 2; j++)
      for (let i = 0; i < 12; i++) {
        const a = nodes[j][i],
          b = nodes[j][i + 1],
          d = nodes[j + 1][i],
          e = nodes[j + 1][i + 1];
        for (const [k, pts] of [
          [i + 13 * j, [a, b, d]],
          [i + 13 * j + 39, [b, d, e]],
        ]) {
          let v = colors[Math.floor(hash(k + 227) * colors.length)];
          const beam = limit(1 - Math.abs(i - 14 * u + 1) * 0.84) * pulse;
          v = mix(v, '#f1ffff', beam * (0.28 + hash(k) * 0.57));
          poly(c, gradient(c, ...pts[0], ...pts[2], [v, mix(v, colors[0], 0.48)]), pts);
          c.strokeStyle = '#e2ffff4d';
          c.lineWidth = 0.55;
          c.stroke();
        }
      }
    glow(c, 168, 26, 113, day ? '#004359' : '#97ffea', 0.83, 1.3);
  }

  function dune(c, day, { wave, phase, pulse }) {
    fill(c, gradient(c, 0, 0, 0, 56, day ? ['#d48446', '#9d4827'] : ['#ffdaa0', '#ec703e']));
    const sand = day
      ? ['#ac552c', '#944125', '#83361e', '#743324']
      : ['#ffb562', '#ff9656', '#ed7243', '#d65434'];
    for (let j = 0; j < 4; j++) {
      const p = new Path2D();
      p.moveTo(-2, 58);
      for (let i = -2; i <= 340; i += 2) {
        const y =
          10 +
          j * 11 +
          sin(i / 41 + j * 1.33 + wave * 0.52) * 8 +
          cos(i / 27 - j + pulse) * 4 +
          sin(i / 80 + phase + j) * pulse * 5;
        p.lineTo(i, y);
      }
      p.lineTo(340, 59);
      p.closePath();
      c.fillStyle = gradient(c, 0, j * 11 - 6, 0, j * 11 + 31, [mix(sand[j], '#ffbc74', 0.23), sand[j]]);
      c.fill(p);
      line(c, p, '#ffe9b970', 0.82);
    }
    for (let k = 0; k < 1100; k++) {
      const h = hash(k);
      fill(
        c,
        k % 2 ? '#ffd4925a' : '#5f2d141b',
        (hash(k + 23) * 336 + 22 * h * wave + 336) % 336,
        hash(k + 1075) * 56,
        0.25 + h,
        0.35 + h * 0.43,
      );
    }
  }

  function lilas(c, day, { wave, pulse }) {
    fill(
      c,
      gradient(
        c,
        0,
        6,
        320,
        58,
        day ? ['#5b43ae', '#843479', '#90265c', '#55379f'] : ['#9aedff', '#b68af7', '#ff91c0', '#a88afb'],
      ),
    );
    glow(c, 102 + wave * 41, 7 + pulse * 24, 96, day ? '#b95097' : '#ffd0d0', 0.85, 0.64);
    glow(c, 269 - wave * 42, 64 - 50 * pulse, 105, day ? '#6246ce' : '#a3efff', 0.98, 0.64);
    c.save();
    c.globalAlpha *= 0.78;
    for (let j = 0; j < 54; j++) {
      const p = new Path2D();
      for (let x = -1; x <= 339; x += 4) {
        const y =
          43 +
          19 * sin(x * 0.016 + j * 0.012 + pulse * 1.6) +
          14 * cos(x * 0.033 + j * 0.015 + 0.8 * wave) -
          0.48 * j;
        p.lineTo(x, y);
      }
      line(
        c,
        p,
        gradient(c, 0, 10, 336, 0, ['#97f9ff', '#ffc7fe', '#eed7ff', '#b3dcff', '#ffd0f5']),
        j === 0 ? 1.08 : 0.5 * (1 - j / 54) ** 2,
      );
    }
    c.restore();
    for (const [x, y, scale] of [
      [36, 15, 1],
      [51, 26, 0.42],
      [285, 37, 0.9],
      [306, 16, 0.47],
    ]) {
      const r = scale * (5 + 4 * pulse);
      c.save();
      c.translate(x, y);
      c.rotate(0.2 + 0.8 * pulse);
      c.scale(r, r);
      c.fillStyle = '#fff9ff';
      c.fill(new Path2D('M0 -1Q.1 -.1 1 0Q.1 .1 0 1Q-.1 .1 -1 0Q-.1 -.1 0 -1'));
      c.restore();
    }
  }

  function foret(c, day, { wave, phase, pulse }) {
    fill(
      c,
      gradient(
        c,
        0,
        0,
        336,
        31,
        day ? ['#1b4e36', '#4d692b', '#345e38', '#1c432a'] : ['#68b77a', '#cdde77', '#cedf71', '#65ba78'],
      ),
    );
    for (let i = 0; i < 20; i++)
      glow(
        c,
        hash(i) * 336 + wave * 8,
        hash(i + 58) * 56,
        6 + hash(i + 23) * 18,
        '#fff5b4',
        hash(i + 49) * 0.31,
      );
    for (let side = 0; side < 2; side++) {
      c.save();
      if (side) {
        c.translate(336, 56);
        c.rotate(pi);
      }
      for (let j = 0; j < 3; j++) {
        c.save();
        c.translate(-8 + j * 32, -3);
        c.rotate(0.55 + j * 0.53 + sin(phase + j) * pulse * 0.22);
        line(c, new Path2D('M0 0 Q29 -2 73 12'), '#073e3555', 1.1);
        for (let i = 0; i < 5; i++) {
          const x = 9 + i * 13,
            ang = (i % 2 === 0 ? 0.81 : -0.83) + i * 0.09 + (j + 1) * wave * 0.05;
          leaf(
            c,
            x,
            x * x * 0.0025,
            0.67 + hash(i + j * 6) * 0.54,
            ang,
            day ? '#102f2685' : '#20593670',
            '#d9ffc553',
          );
        }
        c.restore();
      }
      c.restore();
    }
    glow(c, 63 + 210 * pulse, 22, 44, '#ffec92', 0.38, 0.8);
  }

  function rallye(c, day, { t, wave, u }) {
    fill(
      c,
      gradient(
        c,
        0,
        0,
        336,
        0,
        day ? ['#632938', '#895211', '#7d480c', '#a12841'] : ['#ffb932', '#ffbf44', '#f9a52a', '#f07365'],
      ),
    );
    c.save();
    c.transform(1, 0, -0.38, 1, 14, 0);
    const speed = ease(limit(t * 1.55));
    for (let j = 0; j < 5; j++)
      for (let i = -3; i < 8; i++)
        if ((i + j) % 2 === 0) {
          c.globalAlpha = limit((7 - i) * 0.155) * 0.78;
          fill(c, day ? '#2a1923' : '#28202a', i * 12 + 24 * speed - 12, j * 12, 12, 12);
        }
    c.restore();
    for (const [dx, size, color] of [
      [0, 5, '#fff1c8'],
      [9, 15, day ? '#eb4a64' : '#d82e49'],
      [28, 5, '#252029'],
      [38, 18, '#252029'],
    ]) {
      const x = 275 + dx + 26 * wave;
      poly(c, color, [
        [x, 0],
        [x + size, 0],
        [x - 24 + size, 56],
        [x - 24, 56],
      ]);
    }
    for (let k = 0; k < 6; k++)
      fill(c, '#fff4d580', -120 + 480 * u + 24 * hash(k), 3 + hash(k + 6) * 50, 25 + hash(k + 7) * 70, 1);
  }

  // Lower contrast behind the text without flattening the edges of the material.
  function protectLabel(c, effect, day) {
    const b = styles[effect].shield[day ? 0 : 1];
    const shade = effect === 'virage' ? (day ? 'df' : '99') : day ? 'cb' : effect === 'rallye' ? 'b2' : '81';
    const strip = gradient(c, 2, 0, 334, 0, [
      [0, b + '00'],
      [0.11, b + '00'],
      [0.22, b + shade],
      [0.78, b + shade],
      [0.89, b + '00'],
      [1, b + '00'],
    ]);
    c.save();
    for (let i = 0; i < 15; i++) {
      c.globalAlpha = 0.17 + 0.83 * ease(i / 15);
      fill(c, strip, 0, i, 336, 1);
      fill(c, strip, 0, 55 - i, 336, 1);
    }
    c.restore();
    fill(c, strip, 0, 15, 336, 26);
  }

  function paint(c, { effect, day, intensity, action, custom }, t = 0, origin = 0.5) {
    const chrome = effect === 'chrome';
    const base = action;
    c.save();
    c.scale(c.canvas.width / 336, c.canvas.height / 56);
    fill(c, base);
    const phase = t * TAU;
    styles[effect].draw(c, day, { t, origin, phase, wave: sin(phase), u: ease(t), pulse: sin(pi * t) ** 2 });
    // With club colors the SVG filter tones the assembled texture. Opacity
    // and label protection are applied by the button after that filter.
    if (custom || chrome) {
      c.restore();
      return;
    }
    protectLabel(c, effect, day);
    // Blend the assembled design once. Applying opacity to each stroke would
    // exaggerate overlapping details and make low intensities unpredictable.
    c.globalAlpha = 1 - intensity / 100;
    fill(c, base);
    c.restore();
  }
  return { styles, paint };
})();
