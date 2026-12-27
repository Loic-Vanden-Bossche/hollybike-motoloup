import { expect, test } from 'bun:test'
import { cents, instant, localMinute, mergeEventFields } from '../../packages/frontend/src/events/eventValues'

test('Event currency accepts cents in both decimal conventions without rounding', () => {
  for (const [input, expected] of [['45,50', 4550], ['45.5', 4550], ['0', 0], ['0.29', 29]] as const) {
    expect(cents(input)).toBe(expected)
  }
  for (const input of ['', '1,234', '-12', '1e2', '21474836.48']) expect(cents(input)).toBeUndefined()
})

test('Paris calendar rejects skipped hours and retains either offset of the repeated hour', () => {
  const previous = process.env.TZ
  process.env.TZ = 'Europe/Paris'
  try {
    expect(instant('2027-01-05T10:00')?.toISOString()).toBe('2027-01-05T09:00:00.000Z')
    expect(instant('2027-07-05T10:00')?.toISOString()).toBe('2027-07-05T08:00:00.000Z')
    expect(instant('2027-03-28T02:30')).toBeUndefined()
    for (const hour of ['00', '01']) {
      const original = new Date(`2027-10-31T${hour}:30:41.000Z`)
      expect(localMinute(original)).toBe('2027-10-31T02:30')
      expect(instant('2027-10-31T02:30', original)).toBe(original)
    }
  } finally {
    if (previous == null) delete process.env.TZ
    else process.env.TZ = previous
  }
})

test('Event draft survives itinerary refresh without overwriting concurrent edits', () => {
  const origin = { name: 'Alpes', budget: '15' }
  const draft = { ...origin, budget: '20' }
  expect(mergeEventFields(origin, draft, origin)).toEqual({ form: draft, conflicts: [] })
  expect(mergeEventFields(origin, draft, { ...origin, name: 'Col' })).toEqual({
    form: { name: 'Col', budget: '20' }, conflicts: []
  })
  expect(mergeEventFields(origin, draft, { ...origin, budget: '25' }).conflicts).toEqual(['budget'])
  expect(mergeEventFields(origin, draft, draft).conflicts).toEqual([])
})
