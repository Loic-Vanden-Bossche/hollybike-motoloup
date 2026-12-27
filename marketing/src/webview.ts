import { check, delay } from './common'

// The isolated debug build exposes its Android WebViews through an ADB forward.
// Only operate existing controls, never change the style, map, state or data.
let current = ''
const base = 'https://appassets.androidplatform.net/assets/flutter_assets/assets/ride_map/'
async function inspect(expression: string): Promise<unknown> {
  const pages = (await (
    await fetch('http://127.0.0.1:18432/json/list', { signal: AbortSignal.timeout(2500) })
  ).json()) as { url: string; webSocketDebuggerUrl: string }[]
  const page = pages.find((p) => p.url === base + current + '.html')
  if (!page) return false
  const url = new URL(page.webSocketDebuggerUrl)
  check(url.host === '127.0.0.1:18432' && url.protocol === 'ws:', 'WebView inattendue')
  return new Promise((resolve, reject) => {
    const socket = new WebSocket(url.href)
    const timeout = setTimeout(() => {
      socket.close()
      reject(Error('WebView muette'))
    }, 5000)
    socket.onerror = () => {
      clearTimeout(timeout)
      reject(Error('WebView fermée'))
    }
    socket.onopen = () =>
      socket.send(
        JSON.stringify({ id: 1, method: 'Runtime.evaluate', params: { expression, returnByValue: true } }),
      )
    socket.onmessage = ({ data }) => {
      const response = JSON.parse(data)
      if (response.id !== 1) return
      clearTimeout(timeout)
      socket.close()
      if (response.error) reject(Error(response.error.message))
      else resolve(response.result?.result?.value)
    }
  })
}
async function ready(condition: string) {
  const limit = Date.now() + 35000
  while (Date.now() < limit) {
    if (await inspect('Boolean(' + condition + ')')) return
    await delay(350)
  }
  throw Error('Chargement incomplet ' + current + ' ' + condition)
}
async function click(selector: string, index = 0) {
  const target = `document.querySelectorAll('${selector}')[${index}]`
  await ready(`${target}?.getClientRects().length && !${target}.disabled`)
  check(await inspect(`(${target}.click(),true)`), 'Commande absente ' + selector)
}
export async function web(action: string) {
  const [name, param] = action.split(':')
  if (name === 'map') {
    current = param
    if (param === 'guide') await ready('ready && !failed && guideMap?.areTilesLoaded()')
    else await ready('map?.areTilesLoaded() && map.isStyleLoaded()')
    if (param === 'index') await ready("ready && $('warning').hidden")
    if (param === 'live') await ready('loaded && session.fix && ' + people)
    if (param === 'roadbook') await ready("!document.querySelector('#fly').disabled")
    if (param === 'weather') await ready("document.querySelectorAll('button.mini').length===7")
  } else if (name === 'seek') {
    check(
      await inspect(
        `(()=>{const s=document.querySelector('#seek');s.value=${Number(param)};s.dispatchEvent(new Event('input'));return true})()`,
      ),
      'Curseur indisponible',
    )
  } else if (name === 'metric') {
    await click('#metrics button', Number(param))
  } else if (name === 'street') {
    await click('#mountain')
    await ready("street && relief && $('preparing').hidden && !$('group').hidden && " + faces)
    await delay(780)
  } else if (name === 'tiles' || name === 'town') {
    await ready(streetReady + ' && map.areTilesLoaded()')
    if (name === 'town') await ready('(' + streetFeatures + ').buildings >= 3')
  } else if (name === 'panorama') {
    await click('#perspective')
    await ready(readyForReplay)
    if (param === 'photo')
      await ready("!$('moment').hidden && $('moment').querySelector('img')?.naturalWidth>0")
  } else if (name === 'forecast') {
    await click('button.mini', Number(param))
    await delay(750)
    await ready('map.areTilesLoaded()')
  } else if (name === 'warm') {
    await click('#group')
    await ready(
      "document.querySelectorAll('#roster .face').length===6 && [...document.querySelectorAll('#roster .face')].every(b=>b.style.backgroundImage.startsWith('url('))",
    )
    await delay(400)
    await click('#closeGroup')
  } else if (name === 'loaded') {
    await ready(guards[current])
    if (current === 'roadbook') {
      await delay(1350)
      await ready('map.areTilesLoaded()')
    }
  } else if (name === 'postcard') {
    await ready(
      "$('moment').classList.contains('visible') && !$('moment').disabled && $('momentImage').querySelector('img')?.naturalWidth>0 && $('momentLabel').textContent.includes('" +
        Number(param).toFixed(1).replace('.', ',') +
        "')",
    )
  } else if (name === 'albumReady') {
    await ready("$('viewer').open && $('frame').querySelector('img')?.naturalWidth>0")
  } else if (name === 'check') {
    await ready(
      param === 'group'
        ? 'group && riders.size===5 && map.areTilesLoaded()'
        : 'relief && captured && !street',
    )
  } else {
    await click('#' + name)
  }
  await delay(320)
}

// Read-only probes monitor the real WebView for the entire take.
// They do not draw, inject styling or suppress a loading state.
const faces =
  "document.querySelectorAll('#companions .face').length===5 && [...document.querySelectorAll('#companions .face')].every(b=>b.style.backgroundImage.startsWith('url('))"
const terrain =
  "captured && relief && !street && !$('replay').hidden && ['loading','preparing','warning','reliefStatus','preview'].every(id=>$(id).hidden)"
const people = 'riders.size===5 && [...riders.values()].every(r=>r.badge.complete && r.badge.naturalWidth)'
const readyForReplay = '(' + terrain + ') && (' + faces + ')'
const streetReady =
  "ready && street && relief && !economy && following && !$('rider').hidden && " +
  "['loading','preparing','warning','reliefStatus','preview'].every(id=>$(id).hidden) && " +
  "map.getLayer('street-buildings')?.type==='fill-extrusion' && " +
  "map.getLayoutProperty('street-buildings','visibility')==='visible' && " + faces
// Only count features inside the unobstructed map between the toolbars.
// Flat footprints and polygons with zero visible height do not qualify.
export const streetFeatures = `(()=>{
  const box = [[12,document.querySelector('header').getBoundingClientRect().bottom+8],
    [$('map').clientWidth-12,$('controls').offsetTop-8]]
  const buildings = map.queryRenderedFeatures(box,{layers:['street-buildings']})
    .filter(({properties:p})=>Number(p.render_height)>Math.max(0,Number(p.render_min_height)||0)).length
  const roads = map.queryRenderedFeatures(box,{layers:['streets','secondary','artery']}).length
  const {lng,lat} = map.getCenter()
  return {buildings,roads,lng,lat,pitch:map.getPitch(),zoom:map.getZoom(),fraction:Math.round(fraction*10000)}
})()`
const guards: Record<string, string> = {
  index: readyForReplay,
  roadbook: "!!flight && loaded && $('noMap').hidden",
  guide: 'ready && !failed && frame.valid',
  live: 'loaded && group && !gpsIssue && session.read(Date.now()).valid && ' + people,
  weather: "document.querySelector('#sketch').hasAttribute('hidden')",
}
type Sample = {
  ms: number
  ok: boolean
  direction?: string
  photo?: string
  fraction?: number
  bearing?: number
  pitch?: number
  buildings?: number
  roads?: number
  zoom?: number
  lng?: number
  lat?: number
  positions?: number[][]
}
export async function watch(id: string, begin: number, isActive: () => boolean) {
  const samples: Sample[] = []
  if (['agenda', 'bilan'].includes(id)) return samples
  const metrics: Record<string, string> = {
    guide: 'direction:frame.direction',
    live: 'positions:[...riders.values()].map(({marker})=>{const p=map.project(marker.getLngLat());return [Math.round(p.x),Math.round(p.y)]})',
    index: (id === 'profil' ? '' :
      'bearing:Math.atan2(view.forward[0],-view.forward[1])*180/Math.PI,pitch:Math.asin(view.sin)*180/Math.PI,') +
      "fraction:Math.round(fraction*10000),photo:$('moment').classList.contains('visible')&&!$('moment').disabled&&$('momentImage').querySelector('img')?.naturalWidth?$('momentLabel').textContent:''",
  }
  const ok = id === 'profil' ? "ready && $('warning').hidden && $('loading').hidden"
    : id === 'rues' ? streetReady + ' && playing' : guards[current]
  const expression =
    '({ok:!!(' +
    ok +
    ')&&!/chargement|préparation|chargement du relief|signal gps perdu|indisponible|réessayer/i.test(document.body.innerText),' +
    (id === 'rues' ? '...' + streetFeatures : metrics[current] ?? '') +
    '})'
  while (isActive()) {
    const data = (await inspect(expression)) as Sample
    check(typeof data === 'object' && !!data, 'Mesure WebView absente ' + id)
    samples.push({ ...data, ms: Math.round(performance.now() - begin) })
    await delay(190)
  }
  return samples
}
export function quality(id: string, samples: Sample[]) {
  if (['agenda', 'bilan'].includes(id)) return
  check(samples.length >= 6, 'Mesures de mouvement absentes ' + id)
  const failed = samples.filter((s) => !s.ok)
  check(!failed.length, 'Chargement ou repli pendant ' + id + ' à ' + failed[0]?.ms + ' ms')
  if (id === 'guidage') {
    const cues = samples.map((s) => s.direction).filter((d, i) => d !== samples[i - 1]?.direction)
    check(
      cues.slice(0, 4).join(',') === 'sharpRight,left,sharpLeft,right',
      'Trois virages du Galibier attendus',
    )
  }
  if (id === 'rues') {
    check(samples.every((s) => s.buildings! >= 3 && s.pitch! >= 45 && s.zoom! >= 14),
      'Bâtiments 3D absents de la traversée de Valloire')
    check(samples.every((s) => s.roads! > 0 && Math.abs(s.lng! - 6.422) < .01 &&
      Math.abs(s.lat! - 45.161) < .01), 'Rues de Valloire hors champ')
    const first = samples[0], last = samples.at(-1)!
    check(last.fraction! - first.fraction! >= 30 && last.lat! - first.lat! > .0015,
      'Traversée immobile dans la vue Rues')
  }
  if (id === 'groupe') {
    // On the 440 dpi studio AVD the status strip starts at y=395 CSS px.
    check(
      samples.every((s) => s.positions?.length === 5 && s.positions.every(([, y]) => y < 375)),
      'Portrait masqué par le bandeau',
    )
    const first = samples[0].positions!
    check(
      first.length === 5 &&
        first.every(([x, y], i) =>
          samples.some((s) => {
            const [a, b] = s.positions![i]
            return Math.hypot(a - x, b - y) > 48
          }),
        ),
      'Le convoi ne se déplace pas assez',
    )
  }
  if (id === 'souvenirs') {
    const labels = new Set(samples.map((s) => s.photo).filter(Boolean))
    check([...labels].join('|') === '23,8 km|28,7 km', 'Deux souvenirs distincts attendus')
  }
  if (['immersion', 'souvenirs', 'profil'].includes(id)) {
    const progress = samples.at(-1)!.fraction! - samples[0].fraction!
    check(progress > (id === 'immersion' ? 400 : 700), 'Relecture immobile')
  }
}

// Evaluate the actual camera in the final cut. The unused end of a take
// may already enter the next turn. Compare angles across north correctly.
export function steadyReplay(id: string, samples: Sample[], speed: number) {
  if (id !== 'immersion' && id !== 'souvenirs') return
  let travel = 0
  for (let i = 1; i < samples.length; i++) {
    const a = samples[i - 1], b = samples[i]
    const turn = Math.abs(((b.bearing! - a.bearing! + 540) % 360) - 180)
    travel += turn
    check(turn * 1000 * speed <= 18 * (b.ms - a.ms), 'Rotation trop rapide en immersion')
  }
  check(travel <= (id === 'immersion' ? 12 : 26), 'Cap instable en immersion')
  if (id === 'souvenirs') {
    for (const label of ['23,8 km', '28,7 km']) {
      const visible = samples.filter((s) => s.photo === label)
      check(visible.length && visible.at(-1)!.ms - visible[0].ms >= 1450 * speed, 'Souvenir trop bref ' + label)
    }
  }
}
