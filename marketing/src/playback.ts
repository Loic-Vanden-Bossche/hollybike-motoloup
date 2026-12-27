import { basename } from 'node:path'
import { fps, takeFile } from './campaign'
import { quality, steadyReplay } from './webview'
import { check, probe, read, source } from './common'

// Out points in the Android recording, before the next action or idle tail.
// The memory sequence starts slightly later to give the village a full
// two seconds at the end of the short cut, before the next bend.
const limits: Record<string, number> = {
  immersion: 3.15,
  rues: 3,
  agenda: 2.05,
  roadbook: 7.9,
  meteo: 3.55,
  guidage: 21.6,
  // Keep the last moving second of the nine-second convoy simulation.
  // The rider on the inside of the hairpin covers less screen distance.
  groupe: 8.75,
  souvenirs: 8.35,
  bilan: 2.6,
  profil: 6.7,
}

export function playback(path: string, count: number) {
  const name = basename(path, '.mp4')
  const { duration } = probe(path).streams[0]
  const sourceStart = name === 'souvenirs' ? 0.45 : 0
  const sourceEnd = Math.min(limits[name], Number(duration) - 0.1)
  const speed = ((sourceEnd - sourceStart) * fps) / count
  // Let the two panoramas breathe in the long cut, using the native
  // recording timestamps rather than inventing intermediate frames.
  const replay = name === 'immersion' || name === 'souvenirs' || name === 'rues'
  check(speed >= (replay ? 0.68 : 0.9) && speed < (replay ? 1.2 : 5), 'Durée de prise incompatible ' + path)
  // Check that the selected portion itself still contains the turns,
  // moving riders and both memories, even if a future recording runs later.
  const key = takeFile(name)
  const samples: Parameters<typeof quality>[1] = read(source + '/captures.json').files[key].samples
  const kept = samples.filter((s) => s.ms >= sourceStart * 1000 && s.ms < sourceEnd * 1000)
  quality(name, kept)
  steadyReplay(name, kept, speed)
  const trim = sourceStart ? `trim=start=${sourceStart},` : ''
  return { sourceStart, sourceEnd, speed, filter: `${trim}setpts=(PTS-STARTPTS)/${speed},fps=${fps}` }
}
