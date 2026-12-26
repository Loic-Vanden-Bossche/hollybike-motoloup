import { basename } from 'node:path'
import { fps } from './campaign'
import { quality } from './webview'
import { check, probe, read, source } from './common'

// Out points in the Android recording, before the next action or idle tail.
// All shots start on the first frame of an already prepared screen.
const limits: Record<string, number> = {
  immersion: 3.25,
  agenda: 2.05,
  roadbook: 7.9,
  meteo: 3.55,
  guidage: 21.6,
  groupe: 7.9,
  souvenirs: 11.75,
  bilan: 2.6,
  profil: 6.7,
}

export function playback(path: string, count: number) {
  const name = basename(path, '.mp4')
  const { duration } = probe(path).streams[0]
  const sourceEnd = Math.min(limits[name], Number(duration) - 0.1)
  const speed = (sourceEnd * fps) / count
  check(speed >= 0.9 && speed < 5, 'Durée de prise incompatible ' + path)
  // Check that the selected portion itself still contains the turns,
  // moving riders and both memories, even if a future recording runs later.
  const key = name === 'profil' ? 'details/profil.mp4' : name + '.mp4'
  const samples: Parameters<typeof quality>[1] = read(source + '/captures.json').files[key].samples
  quality(
    name,
    samples.filter((s) => s.ms < sourceEnd * 1000),
  )
  return { sourceEnd, speed, filter: `setpts=(PTS-STARTPTS)/${speed},fps=${fps}` }
}
