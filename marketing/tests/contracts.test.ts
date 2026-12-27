import { quality, steadyReplay, streetFeatures } from '../src/webview'
import { chapters } from '../src/tour'
import { test, expect } from 'bun:test'
import { mkdtempSync, rmSync, writeFileSync } from 'node:fs'
import { tmpdir } from 'node:os'
import { join } from 'node:path'
import { runInNewContext } from 'node:vm'
import sharp from 'sharp'
import brand from '../assets/brand.json'
import review from '../review.json'
import { artwork, canvas, heading, sizes, night, rad } from '../src/art'
import { W, H, panels, trailer, takeFile, frames, fps, campaign, featureAlt } from '../src/campaign'
import { runIn, scenarios } from '../src/capture'
import { png, sha, tree, inputs, hash, brandFile, locale } from '../src/common'
import { checkConfig, compareCrop, inspectImage, times, edges, matchingReview } from '../src/validation'
import { formats, movie, recordFile } from '../src/video'

test('Une revue partielle, sans droits ou périmée ne débloque pas la livraison', () => {
  const id = review.fingerprint
  expect(matchingReview(review, id)).toBe(true)
  expect(matchingReview(review, hash('autre montage'))).toBe(false)
  expect(matchingReview({ ...review, inspected: review.inspected.slice(1) }, id)).toBe(false)
  expect(matchingReview({ ...review, rights: '' }, id)).toBe(false)
  expect(matchingReview({ ...review, locale: 'en-US' }, id)).toBe(false)
})

test('Thème Flutter, ressources et hiérarchie', async () => {
  checkConfig()
  const art = await artwork()
  for (const photo of [art.pass, art.meadow, art.village]) expect(photo.width).toBeGreaterThanOrEqual(1500)
  expect(art.logo.width).toBeGreaterThan(100)
  expect(brand.fallback).toBe(false)
  expect(brand.spacing).toEqual([8, 12, 16, 24])
  expect(brand.type.map((t) => t.weight)).toEqual([800, 700, 700])
  for (const palette of [brand.dark, brand.light]) {
    for (const value of [
      palette.base,
      palette.card,
      palette.accent,
      palette.copper,
      palette.graph,
      palette.atlas.trail,
      ...palette.atlas.visited,
    ])
      expect(value).toMatch(/^#[a-f0-9]{6}$/)
  }
})
test('Chaque écran a sa prise, ses assertions et son alternative française', () => {
  expect(Object.keys(campaign)).toEqual([locale])
  expect(scenarios.map((s) => s.id)).toEqual(panels.map((p) => p.id))
  expect(new Set(panels.map((p) => p.file)).size).toBe(8)
  for (const p of panels) {
    expect(p.file).toBe('0' + (p.index + 1) + '-' + p.id + '.png')
    const s = scenarios[p.index]
    expect(s.setup).toContain(s.theme)
    expect(s.visible.length * s.end.length * s.play.length).toBeGreaterThan(0)
    expect([p.alt, ...p.lines].join(' ')).not.toMatch(/undefined|TODO|placeholder|\uFFFD/i)
  }
  expect(featureAlt.length).toBeLessThanOrEqual(140)
})
test('Marges de la fresque et mesures Inter sur les trois formats', async () => {
  await artwork()
  const ctx = canvas(W, 500).getContext('2d')
  expect([W * panels.length, H]).toEqual([11520, 2560])
  for (const p of [...panels, ...trailer]) {
    expect(p.left).toBe(W * p.index)
    const extent = p.width * (0.5 + Math.sin(rad(Math.abs(p.roll)))) + brand.poster.bezel
    expect(p.x - extent).toBeGreaterThan(0)
    expect(p.x + extent).toBeLessThan(W)
    for (const [scale, width] of [
      [1, W - 146],
      [0.76, 906],
      [0.72, 961],
    ])
      heading(ctx, p.lines, W / 2, 220, sizes[p.index] * scale, width, true, night.accent)
  }
  expect(() => heading(ctx, panels[0].lines, W / 2, 220, 180, 120)).toThrow('Débordement')
})
test('Aucune lacune entre les prises et chaque transition est couverte', () => {
  expect(frames / fps).toBe(30)
  expect(panels[0].start).toBe(0)
  expect(panels.at(-1)?.end).toBe(frames)
  for (const p of panels) {
    expect(times).toContain(p.end - 1)
    if (p.index > 0) {
      expect(p.start).toBe(panels[p.index - 1].end)
      expect(edges).toContain(p.start - 9)
    }
  }
  expect([...times, ...edges].every((f) => f >= 0 && f < frames)).toBe(true)
  expect(new Set(formats.flatMap((f) => [movie(f), recordFile(f)])).size).toBe(4)
})
test('Le cache suit contenu, dépendances et version de marque', () => {
  expect(inputs).toContain(brandFile)
  expect(tree(inputs)).toEqual(tree([...inputs].reverse()))
  expect(tree(inputs)).not.toEqual(tree(inputs.filter((p) => p !== brandFile)))
  expect(sha(brandFile)).not.toEqual(hash(''))
})
test('Raccord pixel exact, opacité et contrôle des dimensions', async () => {
  const tmp = mkdtempSync(join(tmpdir(), 'holly-proof-'))
  try {
    const whole = join(tmp, 'master.png'),
      right = join(tmp, 'right.png')
    const raw = Buffer.alloc(4 * H * 3)
    for (let i = 0; i < raw.length; i += 3) raw[i] = ((i / 3) % 4) * 80
    await png(sharp(raw, { raw: { width: 4, height: H, channels: 3 } })).toFile(whole)
    await png(sharp(whole).extract({ left: 2, top: 0, width: 2, height: H })).toFile(right)
    await inspectImage(right, 2, H)
    await compareCrop(whole, right, 2, 2)
    await expect(compareCrop(whole, right, 1, 2)).rejects.toThrow('décalée')
    await expect(compareCrop(whole, right, 3, 2)).rejects.toThrow()
    await expect(inspectImage(right, 1, H)).rejects.toThrow('invalide')
    writeFileSync(right, await sharp(whole).ensureAlpha().png().toBuffer())
    await expect(inspectImage(right, 4, H)).rejects.toThrow('publiable')
  } finally {
    rmSync(tmp, { recursive: true, force: true })
  }
})

test('Visite verticale, cartes natives et tour des huit fonctions', () => {
  expect(chapters.reduce((acc, [, , s]) => acc + s, 0)).toBe(60)
  expect(new Set(chapters.map(([file]) => file)).size).toBe(10)
  expect(chapters.every(([name]) => name.endsWith('.mp4'))).toBe(true)
  expect(chapters.some(([name]) => name === 'details/rues.mp4')).toBe(true)
  for (const p of panels) expect(chapters.some(([file]) => file === p.id + '.mp4')).toBe(true)
  expect(scenarios.filter((s) => s.setup.some((cmd) => cmd.startsWith('web-map:'))).length).toBe(6)
  expect(scenarios.filter((s) => s.setup.includes('web-street')).length).toBe(2)
})

test('Les deux bandes-annonces gardent le panorama et les rues animées, l’affiche reste le roadbook', () => {
  expect(panels[2].id).toBe('roadbook')
  expect(trailer.map((p) => p.id)).toEqual(panels.map((p) => p.index === 2 ? 'rues' : p.id))
  expect(takeFile(trailer[2].id)).toBe('details/rues.mp4')
  expect(runIn.immersion[0]).toBe('web-seek:7240')
  expect(runIn.rues.slice(-2)).toEqual(['web-town', 'web-play'])
  expect(trailer.map(({start,end}) => (end-start) / fps)).toEqual([3.5,1.6,3,2.1,6.6,4.2,7,2])
})

test('La vue Rues vérifie la hauteur rendue et le déplacement réel dans Valloire', () => {
  const trace = Array.from({length: 9}, (_, i) => {
    const data = runInNewContext(streetFeatures, {
      document: {querySelector: () => ({getBoundingClientRect: () => ({bottom: 75})})},
      $: () => ({clientWidth: 393, offsetTop: 412}),
      fraction: .975 + i * .0007,
      map: {
        getCenter: () => ({lng: 6.422, lat:45.156 + i * .0004}),
        getPitch: () => 59,
        getZoom: () => 15.75,
        queryRenderedFeatures(box: number[][], {layers}: {layers: string[]}) {
          expect(JSON.stringify(box)).toBe('[[12,83],[381,404]]')
          if (layers[0] === 'street-buildings')
            return [0,5,8,13,16].map(render_height => ({properties:{render_height,render_min_height:5}}))
          expect(layers).toContain('streets')
          return [{}]
        },
      },
    })
    expect(data.buildings).toBe(3)
    return { ...data, ms:i*200, ok:true }
  })
  quality('rues', trace)
  for (const [field, value] of [['buildings',0],['pitch',0],['roads',0],['lng',6.03],['ok',false]] as const) {
    expect(() => quality('rues', trace.map((s,i) => i===4 ? {...s,[field]:value} : s))).toThrow()
  }
  for (const field of ['fraction','lat'])
    expect(() => quality('rues', trace.map((s) => ({...s,[field]:trace[0][field]})))).toThrow('immobile')
})

test('Le convoi ne peut pas être remplacé par des portraits immobiles ou masqués', () => {
  const traces = Array.from({ length: 7 }, (_, i) => ({
    ms: i * 200,
    ok: true,
    positions: Array.from({ length: 5 }, (_, r) => [50 + 50 * r + 10 * i, 250]),
  }))
  quality('groupe', traces)
  expect(() => quality('groupe', [])).toThrow('Mesures')
  traces[2].positions[1][1] = 387
  expect(() => quality('groupe', traces)).toThrow('Portrait')
  for (const sample of traces) sample.positions[1] = [100, 250]
  expect(() => quality('groupe', traces)).toThrow('convoi')
})
test('Le guidage change de virage et les souvenirs se succèdent sans attente', () => {
  const directions = ['sharpRight', 'sharpRight', 'left', 'sharpLeft', 'sharpLeft', 'right']
  const trace = directions.map((direction, i) => ({
    ms: i * 200,
    ok: true,
    direction,
    fraction: 6500 + 200 * i,
    photo: ['', '23,8 km', '23,8 km', '', '28,7 km', ''][i],
  }))
  quality('guidage', trace)
  quality('souvenirs', trace)
  expect(() =>
    quality(
      'guidage',
      trace.map((t) => ({ ...t, direction: 'left' })),
    ),
  ).toThrow('virages')
  expect(() =>
    quality(
      'souvenirs',
      trace.map((t) => ({ ...t, photo: '23,8 km' })),
    ),
  ).toThrow('souvenirs')
  expect(() =>
    quality(
      'souvenirs',
      trace.map((t) => ({ ...t, fraction: 6600 })),
    ),
  ).toThrow('immobile')
  trace[3].ok = false
  expect(() => quality('souvenirs', trace)).toThrow('Chargement')
})

test('La caméra suit la vallée sans pivoter brusquement ni écourter les photos', () => {
  const samples = Array.from({ length: 40 }, (_, i) => ({
    ms: i * 200,
    ok: true,
    bearing: ((538 + i * 0.3) % 360) - 180,
    photo: i < 5 ? '' : i < 21 ? '23,8 km' : i < 28 ? '' : '28,7 km',
  }))
  steadyReplay('souvenirs', samples, 1.18)
  expect(() => steadyReplay('souvenirs', samples.slice(0, 33), 1.18)).toThrow('trop bref')
  const restless = samples.map((s, i) => ({ ...s, bearing: i % 2 ? 80 : 81 }))
  expect(() => steadyReplay('souvenirs', restless, 1)).toThrow('instable')
  samples[4].bearing += 4
  expect(() => steadyReplay('immersion', samples, 1)).toThrow('rapide')
})
