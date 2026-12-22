import {expect, test} from 'bun:test'
import {at, framing, lineFrom, photoStop, timeline} from '../../packages/frontend/src/club/filmFlight'
import {project} from '../../packages/frontend/src/club/filmTerrain'

function route(y: number) {
  return {type: 'LineString', coordinates: [[5, y], [5.02, y], [5.04, y]]}
}

test('photo stops follow the stages and never connect a gap in the itinerary', () => {
  const paths = [45, 46].map(y => lineFrom(JSON.stringify(route(y)), false))
  expect(photoStop(paths, 5.01, 45)).toBeCloseTo(.125, 2)
  expect(photoStop(paths, 5.03, 46)).toBeCloseTo(.875, 2)
  expect(photoStop(paths, 5.02, 45.5)).toBeUndefined()
  expect(photoStop(paths)).toBeUndefined()
  expect(framing(paths).meters).toBeGreaterThan(110000)
})

test('the replay respects starts, finishes and GPS gaps', () => {
  const shape = route(45)
  expect(() => lineFrom(JSON.stringify(shape), true)).toThrow()
  const coordTimes = [0, 60, 920].map(s => new Date(s*1000).toISOString())
  const line = lineFrom(JSON.stringify({geometry: shape, properties: {coordTimes}}), true)
  expect(at(line,-1,true)).toBeUndefined()
  expect(at(line,30000,true)![0]).toBeCloseTo((line[0][0]+line[1][0])/2, 8)
  expect(at(line,300000,true)).toBeUndefined()
  expect(at(line,920000,true)).toEqual(line[2].slice(0,2))
  expect(at(line,921000,true)).toBeUndefined()
})

test('the film pauses at a photo and ends with the unlocated album and whole roster', () => {
  const edit = timeline([{stop:.5},{}],3,true)
  expect(edit.moment(5).progress).toBe(0)
  expect(edit.moment(14).index).toBe(0)
  expect(edit.moment(15).progress).toBe(.5)
  expect(edit.moment(25).index).toBe(1)
  expect(edit.moment(25).progress).toBe(1)
  expect(edit.moment(edit.recap+.2).index).toBe(-1)
  expect(timeline([],3,true).seconds).toBe(32)
  expect(timeline([{}],1,false).seconds).toBe(30)
  const long = timeline(Array(10).fill({stop:.3}),100,true)
  expect(long.seconds).toBe(60)
  expect(long.roll).toBe(14)
  expect(long.moment(long.recap-1).progress).toBeGreaterThan(.9)
})

test('the recorded marker and the relief share the camera projection', () => {
  const camera = {x:.1,y:-.2,z:.3,cos:1,sin:0,zoom:500,pitch:.6,horizon:345}
  expect(project(camera,.1,-.2,.3)).toEqual([180,345])
  expect(project(camera,.1,-.2,.4)[1]).toBeCloseTo(299)
})
