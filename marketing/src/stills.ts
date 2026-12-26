import sharp from 'sharp'
import { artwork, canvas, feature, poster, screen, trail, valley } from './art'
import { contract, panels, featureAlt, H, W, videoText } from './campaign'
import {
  cache,
  check,
  dir,
  fileInfo,
  hash,
  listing,
  locale,
  master,
  png,
  qa,
  save,
  sha,
  tree,
} from './common'
import { trusted } from './capture'

export const panorama = master + '/panorama.png'
export const listingFile = listing + '/listing-assets.json'
export function renderKey(target: 'images' | 'videos') {
  const sources = trusted(target === 'videos')
  const files = Object.values(sources.files as Record<string, { file: string; sha256: string }>)
  const hashes = files.filter((f) => target === 'videos' || f.file.endsWith('.png')).map((f) => f.sha256)
  return hash(
    [
      tree([
        'marketing/assets',
        'marketing/src/art.ts',
        'marketing/src/campaign.ts',
        'marketing/src/common.ts',
        ...(target === 'videos' ? ['marketing/src/playback.ts'] : []),
        target === 'images' ? 'marketing/src/stills.ts' : 'marketing/src/video.ts',
        'bun.lock',
      ]),
      sources.sourceHash,
      ...hashes,
    ].join('|'),
  )
}
export const phone = (file: string) => listing + '/phone/' + file
export async function sheet(files: string[], cols: number, width: number, gap: number, path: string) {
  const tiles = await Promise.all(
    files.map(async (file, i) => ({
      input: await sharp(file).resize(width).png().toBuffer(),
      left: (i % cols) * (width + gap),
      top: Math.floor(i / cols) * (Math.round((width * 16) / 9) + gap),
    })),
  )
  await png(
    sharp({
      create: {
        width: cols * (width + gap) - gap,
        height: Math.ceil(files.length / cols) * (Math.round((width * 16) / 9) + gap) - gap,
        channels: 3,
        background: '#eff5f4',
      },
    }).composite(tiles),
  ).toFile(path)
}
export async function gallery() {
  const files = panels.map((p) => phone(p.file))
  await sheet(files, 4, 360, 16, qa + '/contact-sheet.png')
  await sheet(files, 8, 207, 0, qa + '/panorama-preview.png')
  await sheet(files, 8, 207, 12, qa + '/carousel-gaps-preview.png')
  await sheet(files.slice(0, 3), 3, 342, 18, qa + '/first-three.png')
  for (const [a, b] of [
    [2, 3],
    [6, 7],
  ]) {
    const pair = files.slice(a - 1, b)
    for (const gap of [0, 36]) await sheet(pair, 2, 540, gap, qa + '/pair-' + a + b + '-' + gap + '.png')
  }
}
export async function images(panel?: number, target?: string, preview = false) {
  contract()
  for (const d of [master, listing + '/phone', qa, cache]) dir(d)
  const art = await artwork()
  const key = renderKey('images')
  const banner = feature(art)
  const partial = preview || !!panel || !!target
  if (!partial || target === 'feature-graphic' || preview) {
    await png(sharp(banner.data(), { raw: { width: 2048, height: 1000, channels: 4 } })).toFile(
      (partial ? qa : master) + '/feature-hd.png',
    )
    await png(sharp((partial ? qa : master) + '/feature-hd.png').resize(1024)).toFile(
      (partial ? qa : listing) + '/feature-graphic.png',
    )
    if (target === 'feature-graphic') return
  }
  const scale = preview ? 0.25 : 1
  const scene = canvas((panel ? W : 8 * W) * scale, H * scale),
    c = scene.getContext('2d')
  c.scale(scale, scale)
  if (panel) c.translate(-(panel - 1) * W, 0)
  valley(c, W * 8, art)
  trail(c, W * 8)
  for (const p of panels) {
    if (panel && p.index !== panel - 1) continue
    const capture = await screen(p.id)
    check(capture.width === 1080 && capture.height === 2160, 'Ratio inattendu ' + p.id)
    poster(c, p.index, art, capture)
  }
  const data = scene.data()
  const raw = { width: scene.width, height: scene.height, channels: 4 as const }
  if (partial) {
    const path = qa + '/' + (panel ? 'panel-' + panel : 'panorama') + '-proof.png'
    await png(sharp(data, { raw })).toFile(path)
    console.log(path)
    return
  }
  await png(sharp(data, { raw })).toFile(panorama)
  const entries = []
  const sources = trusted(false)
  const crop = (left: number, width: number) =>
    png(sharp(data, { raw }).extract({ left, top: 0, width, height: H }))
  for (const p of panels) {
    const file = phone(p.file)
    await crop(p.left, W).toFile(file)
    entries.push({
      ...p,
      ...fileInfo(file),
      width: W,
      screenWidth: p.width,
      height: H,
      source: sources.files[p.id + '.png'],
    })
  }
  for (const left of [1, 5])
    await crop(left * W, W * 2).toFile(master + '/pair-' + (left + 1) + (left + 2) + '.png')
  await gallery()
  save(
    listing + '/alt-text.json',
    Object.fromEntries([...panels.map((p) => [p.file, p.alt]), ['feature-graphic.png', featureAlt]]),
  )
  save(listingFile, {
    locale,
    key,
    brand: sha('marketing/assets/brand.json'),
    panorama: fileInfo(panorama),
    phone: entries,
    feature: { ...fileInfo(listing + '/feature-graphic.png'), width: 1024, height: 500, alt: featureAlt },
    youtube: videoText,
  })
  console.log(listingFile)
}
