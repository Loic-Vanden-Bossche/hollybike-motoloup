import { expect, test } from 'bun:test'
import { calendar } from '../../packages/frontend/src/club/calendar'
import {
  checkpoints,
  copyRoute,
  gpx,
  trackFile,
  measured,
  nearby,
  variant,
  type Notice,
  type Step,
} from '../../packages/frontend/src/club/routePlan'
import { density, median } from '../../packages/frontend/src/club/debriefMetrics'

const step: Step = {
  id: 8,
  position: 1,
  journey_id: 14,
  journey: { id: 14, name: 'Les cols' },
  is_current: true,
}
const points = measured([
  [5, 45],
  [5.06, 45],
  [5.1, 45],
])
const doc = copyRoute(points, 'Balade', new Date(2026, 11, 25))
const line = {
  points,
  feature: {
    properties: {
      roadbook: {
        doc,
        sections: [
          { end: 1, seconds: 90 },
          { end: 2, seconds: 80 },
        ],
      },
    },
  },
}
const notice: Notice = {
  kind: 'works',
  points: [[5.025, 45]],
  place: 'Pont',
  start: 20,
  end: 40,
  details: '',
  updated: 15,
}

test('Geometry validates bounds and keeps distance separate from elevation', () => {
  expect(
    measured([
      [5, 45, 200],
      [5, 45, 400],
      [5.1, 45, 500],
    ])[1][2],
  ).toBeCloseTo(7862.67, 0)
  expect(() =>
    measured([
      [1, 91],
      [2, 45],
    ]),
  ).toThrow()
  expect(() =>
    measured([
      [1, 1],
      [1, 1],
    ]),
  ).toThrow()
  expect(gpx(points)).toContain('<trkpt lat="45" lon="5.06"/>')
  expect(gpx(points)).not.toContain('<ele>')
  expect(doc.stops.map((s) => s.point)).toEqual(points.map((p) => p.slice(0, 2)))
})
test('Stage weather uses the organizer’s pause overrides and a timed fallback', () => {
  const stops = checkpoints(line, { ...step, pauses: [0, 10, 0] })
  expect(stops.map((s) => s.seconds)).toEqual([0, 90, 770])
  const estimated = checkpoints({ points, feature: {} }, step)
  expect(estimated.at(-1)?.seconds).toBe(Math.round((points[2][2] * 3.6) / 50))
})
test('Road advisory on a sparse line must match location and time window', () => {
  const outside = { ...notice, points: [[5.025, 45.002]] }
  const match = nearby(points, [notice, outside], 25, 36)
  expect(match).toHaveLength(1)
  expect(match[0].at).toBeCloseTo(1965.7, 0)
  expect(nearby(points, [notice], 41, 50)).toHaveLength(0)
  expect(nearby(points, [notice], 1, 19)).toHaveLength(0)
})
test('A detour must preserve waypoints and avoid all known closures', async () => {
  const calls: number[][] = []
  const leg = async ({ start, end }: { start: number[]; end: number[] }) => {
    calls.push(end)
    return [start, [start[0], 45.01], [end[0], 45.01], end]
  }
  const route = await variant(line, notice, [notice], 20, 35, leg)
  expect(route?.length).toBeGreaterThan(3)
  expect(calls).toEqual([
    [5.06, 45],
    [5.1, 45],
  ])
  const blocked = { ...notice, kind: 'closed', points: [[5.025, 45.01]] }
  expect(await variant(line, notice, [notice, blocked], 20, 35, leg)).toBeUndefined()
  expect(await variant(line, notice, [notice], 20, 35, async (r) => [r.start, r.end])).toBeUndefined()
  expect(await variant({ points, feature: {} }, notice, [notice], 20, 35, leg)).toBeUndefined()
})
test('Debrief excludes missing measurements while retaining explicit zeroes', () => {
  const rider = {
    id: 1,
    name: 'Pilote',
    mine: true,
    distance: 25000,
    road: { left: 4, right: 6, sectors: [] },
  }
  expect(density(rider)).toBe(4)
  expect(density({ ...rider, distance: 0 })).toBeUndefined()
  expect(density({ ...rider, road: undefined })).toBeUndefined()
  expect(median([undefined, 0, 3, 7, 9, NaN])).toBe(5)
  expect(median([0, undefined, 12])).toBe(6)
  expect(median([])).toBeUndefined()
})

test('Calendar exports use UTC, escape text, and fold long Unicode lines at 75 bytes', () => {
  const text = calendar(
    {
      id: 42,
      name: 'Col, boucle; été 🏍️'.repeat(20),
      description: 'RDV\r\nBEGIN:VEVENT',
      start_date_time: new Date('2027-07-14T09:30:00+02:00'),
    },
    'https://example.test',
  )
  expect(text).toContain('DTSTART:20270714T073000Z')
  expect(text).toContain('UID:sortie-42@example.test')
  expect(text).toContain('SUMMARY:Col\\, boucle\\;')
  expect(text).toContain('DESCRIPTION:RDV\\nBEGIN:VEVENT')
  expect(text.split('\r\n').every((row) => new TextEncoder().encode(row).length <= 75)).toBe(true)
})

test('GPX keeps stages separate, escapes labels and does not expose private ride telemetry', () => {
  const xml = trackFile([
    { name: 'Col <A> & B', points },
    { name: 'Retour', points: points.slice().reverse() },
  ])
  expect(xml.match(/<trkseg>/g)).toHaveLength(2)
  expect(xml).toContain('Col &lt;A&gt; &amp; B')
  expect(xml).not.toContain('<time>')
  expect(xml).not.toContain('<speed>')
})

test('Out-of-range roadbook sections fall back to a distance estimate', () => {
  const malformed = {
    points,
    feature: {
      properties: {
        roadbook: {
          doc,
          sections: [
            { end: 109, seconds: 10 },
            { end: 2, seconds: 80 },
          ],
        },
      },
    },
  }
  expect(checkpoints(malformed, step).at(-1)?.seconds).toBe(Math.round((points[2][2] * 3.6) / 50))
})
