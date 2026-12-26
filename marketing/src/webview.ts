import { check, delay } from './common'

// The isolated debug build exposes its Android WebViews through an ADB forward.
// Only operate existing controls, never change the style, map, state or data.
let current = ''
const base = 'https://appassets.androidplatform.net/assets/flutter_assets/assets/ride_map/'
async function inspect(expression: string): Promise<boolean> {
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
      else resolve(response.result?.result?.value === true)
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
    if (param === 'guide') await ready('guideMap?.areTilesLoaded()')
    else await ready('map?.areTilesLoaded() && map.isStyleLoaded()')
    if (param === 'index') await ready("ready && $('warning').hidden")
    if (param === 'live') await ready('loaded && riders.size === 5 && session.fix')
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
    await ready("street && relief && $('preparing').hidden && !$('group').hidden")
    await delay(780)
  } else if (name === 'panorama') {
    await click('#perspective')
    await ready("captured && relief && !street && $('reliefStatus').hidden && !$('replay').hidden")
    if (param === 'photo')
      await ready("!$('moment').hidden && $('moment').querySelector('img')?.naturalWidth>0")
  } else if (name === 'forecast') {
    await click('button.mini', Number(param))
    await delay(750)
    await ready('map.areTilesLoaded()')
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
