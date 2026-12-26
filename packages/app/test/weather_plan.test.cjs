const {test} = require('node:test');
const assert = require('node:assert/strict');
const weather = require('../assets/ride_map/weather_plan.js');
const hour = 3600;
const times = Array.from({length:10},(_,i)=>i*hour);
const series = {
  time:times, temperature_2m:[2,4,8,7], weather_code:[0,1,63,2],
  wind_gusts_10m:[9,18,61,null], wind_speed_10m:[2,3,7,22], precipitation_probability:[5,15,45,70,80,40,20,10,5,0],
  precipitation:[0,.1,.4,1.8], is_day:[0,0,1,1],
};
const route = {
  start:3*hour,duration:2*hour,
  stops:[{seconds:0,hours:series},{seconds:2*hour,hours:series}],
};

test('temperature and wind interpolate, rainfall belongs to the hour ending at the reported time',()=>{
  const at=weather.forecast(series,5400);
  assert.deepEqual(at,{daylight:false,temp:6,wind:5,gust:61,code:1,risk:45,mm:.4});
  assert.equal(weather.forecast(series,3600).risk,45);
  assert.equal(weather.forecast(series,3600).gust,61);
  assert.equal(weather.forecast(series,10800).gust,null);
  assert.equal(weather.forecast(series,3600).code,1);
  assert.equal(weather.forecast(series,3599).gust,18);
  assert.equal(weather.forecast(series,0).daylight,false);
  assert.equal(weather.forecast(series,-1).temp,null);
  assert.equal(weather.forecast(series,11*hour).risk,null);
  assert.equal(weather.forecast({},3600).code,null);
});

test('exposure is weighted by time and split at every UTC hour, including midnight',()=>{
  const wet = {time:[86400,90000],precipitation_probability:[60,80]};
  const dry = {time:[86400,90000],precipitation_probability:[0,0]};
  assert.equal(weather.exposure([{seconds:0,hours:wet},{seconds:3600,hours:dry}],85500,3600),35);
  assert.equal(weather.exposure([{seconds:0,hours:wet},{seconds:3600,hours:{}}],85500,3600),null);
});

test('all departure scenarios use the same duration, skip past times and no shift updates the event',()=>{
  const {options,original,best}=weather.departures(route,0);
  assert.equal(options.length,9);
  assert.equal(original.risk,60);
  assert.equal(best.offset,7200);
  assert.equal(best.risk,15);
  assert.equal(route.start,3*hour);
  assert.equal(weather.departures(route,route.start).options.length,1);
  assert.ok(weather.departures(route,route.start-1200).options.every(o=>o.offset>=0));
});

test('missing data and negligible differences cannot create a departure suggestion',()=>{
  for(const v of [null,39]){
    const hours={time:times,precipitation_probability:times.map((_,i)=>i===4?v:36)};
    const {best}=weather.departures({...route,stops:[{seconds:0,hours},{seconds:7200,hours}]},0);
    assert.ok(!best);
  }
});

test('animation follows the actual bend and jumps between separate tracks at a shared instant',()=>{
  const lines=[[[5,45,0],[6,45,500],[6,46,1000]],[[8,46,0],[8,47,1000]]];
  const stops=lines.flatMap((line,stage)=>[line[0],line.at(-1)].map(p=>({
    stage,point:p.slice(0,2),at:p[2],meters:stage*1000+p[2],seconds:stage*100+p[2]/10,
  })));
  const data={lines,stops};
  assert.deepEqual(weather.frame(data,50).point,[6,45]);
  assert.deepEqual(weather.frame(data,100).point,[8,46]);
  assert.deepEqual(weather.frame(data,100,1).point,[6,46]);
  assert.equal(weather.frame(data,150).meters,1500);
});

test('severe conditions stay distinct from rain and missing data',()=>{
  assert.equal(weather.condition(95)[0],'storm');
  assert.equal(weather.condition(66)[1],'Pluie verglaçante');
  assert.equal(weather.condition(45)[0],'fog');
  assert.equal(weather.condition(0,false)[0],'moon');
  assert.equal(weather.condition(null)[0],'unknown');
});

test('a planned pause holds the rider on the pass before interpolating the descent', () => {
  const data = {lines: [[[0,0,0],[1,1,100],[2,2,200]]], stops: [
    {stage:0,seconds:0,point:[0,0],meters:0,at:0},
    {stage:0,seconds:600,point:[1,1],meters:100,at:100,pause:20},
    {stage:0,seconds:2400,point:[2,2],meters:200,at:200},
  ]};
  assert.equal(weather.frame(data, 1600).meters, 100);
  assert.equal(weather.frame(data, 2100).meters, 150);
});
