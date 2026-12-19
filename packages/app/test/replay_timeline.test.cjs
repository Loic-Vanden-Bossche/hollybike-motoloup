const test = require('node:test');
const assert = require('node:assert/strict');
const timeline = require('../assets/ride_map/replay_timeline.js');

test('other riders are interpolated on the same recorded clock only', () => {
  const clock = [[1000, 0, 0], [3000, 0, 50], [5000, 0, 100]];
  const path = [[5, 45, 1000], [6, 46, 3000], [9, 47, 150000]];
  assert.deepEqual(timeline.position(path, timeline.timestamp(clock, 25, 1000)), [5.5, 45.5]);
  assert.equal(timeline.position(path, 500), null);
  assert.equal(timeline.position(path, 75000), null);
  assert.equal(timeline.position(path, 150001), null);
  assert.equal(timeline.position(path, null), null);
  assert.equal(timeline.timestamp([[100,0,0],[200000,0,30]],15,1000), null);
});

test('a planned itinerary can use a nearby recording but cannot borrow a distant clock', () => {
  const route = [[5,45,0],[5.12,45,9321.7]];
  const fixes = Array.from({length:121},(_,i)=>[5+i/1000, 45, 1000*i]);
  const clock = timeline.match(route, fixes);
  assert.equal(timeline.timestamp(clock, 9321.7 / 2, 9321.7),60000);
  assert.deepEqual(timeline.match(route, fixes.map(([x,y,t])=>[x,y+1,t])),[]);
  assert.equal(timeline.timestamp([],5,1000), null);
});

test('nearby photos form one scene, unlocated shots are only browsed in the album', () => {
  const photos = [0,.01,.3,.32,.5,null].map(stop=>({stop}));
  assert.deepEqual(timeline.scenes(photos),[
    {stop:0,count:2,index:0}, {stop:.3,count:2,index:2}, {stop:.5,count:1,index:4},
  ]);
});

test('opening a photo uses its precise location within the group and respects missing locations', () => {
  const photos = [0, .3, .35, .37, null].map((stop, i) => ({stop, key: 'p' + i}));
  assert.deepEqual(timeline.scenes(photos, 'p2'), [
    {stop: 0, count: 1, index: 0}, {stop: .35, count: 2, index: 2}, {stop: .37, count: 1, index: 3},
  ]);
  assert.deepEqual(timeline.scenes(photos, 'p4'), timeline.scenes(photos));
  assert.deepEqual(timeline.scenes(photos, 'revoked'), timeline.scenes(photos));
});

test('crowded markers keep their GPS dot rather than covering the photo or the lead', () => {
  const point = {x:160,y:184};
  const bounds = {top:64,right:316,bottom:299};
  const photo = {left:165,top:76,right:304,bottom:162};
  const occupied = [point];
  const angle = timeline.badgeAngle(point,-Math.PI/2,occupied,photo,bounds);
  assert.notEqual(angle, null);
  assert.notEqual(angle,-Math.PI/2);
  assert.equal(timeline.badgeAngle(point,angle,[point],photo,bounds),angle);
  assert.equal(timeline.badgeAngle(point,angle,occupied,{left:0,top:0,right:320,bottom:300},bounds),null);
});
