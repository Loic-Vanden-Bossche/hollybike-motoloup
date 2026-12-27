import { existsSync, readFileSync, writeFileSync } from 'node:fs'
import { resolve, sep } from 'node:path'
import { panels, trailer, takeFile } from './campaign'
import { listing, source, locale, out, qa, read, studio } from './common'

export function makeStudio() {
  const report = read(qa + '/validation.json')
  const rows = report.assets.map(
    (a: { file: string; width: number; height: number; bytes: number; reviewed: boolean }) => {
      const name = a.file.split('/').pop()
      return (
        '<tr><td><a href="' +
        a.file.replace(out + '/' + locale + '/', '../') +
        '">' +
        name +
        '</a></td><td>' +
        a.width +
        ' × ' +
        a.height +
        '</td><td>' +
        (a.bytes / 1000000).toFixed(2) +
        ' Mo</td><td>' +
        (a.reviewed ? 'Inspecté' : 'À revoir') +
        '</td></tr>'
      )
    },
  )
  const extras = {
    survol: 'Survol',
    creneaux: 'Comparer les départs',
    profil: 'Altitude',
    vitesse: 'Vitesse',
    pente: 'Pente',
    rues: 'Immersion en mode Rues',
    motards: 'Le groupe',
    album: 'Album',
    temps: 'Temps et relief',
    comparaison: 'Comparaison',
  }
  const details = Object.entries(extras)
    .map(([name, label]) => {
      const file = source + '/details/' + name + '.png'
      if (!existsSync(file)) return ''
      const url = file.replace(out + '/', '../../')
      return '<a href="' + url + '"><img loading="lazy" src="' + url + '" alt=""/>' + label + '</a>'
    })
    .join('')
  const html = readTemplate()
    .replace('@@DETAILS@@', details)
    .replace(
      '@@TOUR@@',
      existsSync(listing + '/visite-galibier.mp4')
        ? (existsSync(out + '/film-souvenir/galibier.mp4') ? '<a href="../../film-souvenir/galibier.mp4">Film souvenir de la sortie · 60 s</a>' : '') +
          '<a href="../immersion-3d.mp4">Immersion et souvenirs · 18 s</a><a href="../visite-galibier.mp4">Visite verticale · 60 s</a><a href="../sur-la-route.mp4">Groupe, virages et souvenirs · 35 s</a><a href="mouvement.png">Mouvement en images</a><a href="../visite-galibier.json">Chapitres</a>'
        : '',
    )
    .replace('@@STATUS@@', report.ready ? 'Revue terminée' : 'Revue en attente')
    .replace('@@PANELS@@', JSON.stringify(panels.map((p, i) => ({
      ...p, shot: trailer[i].id, clip: takeFile(trailer[i].id),
    }))).replaceAll('<', '\\u003c'))
    .replace('@@ROWS@@', rows.join(''))
    .replaceAll('@@LOCALE@@', locale)
  writeFileSync(qa + '/index.html', html)
}
const readTemplate = () => readFileSync(studio + '/studio.html', 'utf8')

export function serve() {
  makeStudio()
  const server = Bun.serve({
    hostname: '127.0.0.1',
    port: 4381,
    async fetch(request) {
      const path = decodeURIComponent(new URL(request.url).pathname)
      if (path === '/') return Response.redirect(new URL('/' + locale + '/qa/index.html', request.url))
      if (path === '/Inter.ttf') return new Response(Bun.file('packages/app/fonts/Inter-Variable.ttf'))
      const file = resolve(out, '.' + path)
      if (!file.startsWith(resolve(out) + sep) || !/\.(html|png|mp4|json)$/i.test(file))
        return new Response(null, { status: 404 })
      const media = Bun.file(file)
      if (!(await media.exists())) return new Response(null, { status: 404 })
      const range = request.headers.get('range')?.match(/^bytes=(\d+)-(\d*)$/)
      if (range) {
        const start = +range[1],
          end = range[2] ? Math.min(+range[2], media.size - 1) : media.size - 1
        if (start > end) return new Response(null, { status: 416 })
        return new Response(media.slice(start, end + 1), {
          status: 206,
          headers: {
            'Content-Type': media.type,
            'Accept-Ranges': 'bytes',
            'Content-Range': 'bytes ' + start + '-' + end + '/' + media.size,
          },
        })
      }
      return new Response(media, { headers: { 'Cache-Control': 'no-cache', 'Accept-Ranges': 'bytes' } })
    },
  })
  console.log(server.url.href)
}
