const assert = require('node:assert/strict');
const fs = require('node:fs');
const test = require('node:test');
const vm = require('node:vm');

function weather() {
  const elements = new Map(), events = {}, frames = [], intents = [];
  let resize;
  function element() {
    return {
      classList: {toggle() {}, add() {}},
      style: {setProperty() {}}, setAttribute() {}, append() {},
      replaceChildren() {}, scrollTo() {}, hasAttribute: () => true,
      clientWidth: 350, clientHeight: 420,
    };
  }
  function get(id) {
    if (!elements.has(id)) elements.set(id, element());
    return elements.get(id);
  }
  const context = vm.createContext({
    document: {
      body: element(), querySelectorAll: () => [], querySelector: get,
      getElementById: get, createElement: element, addEventListener() {},
    },
    devicePixelRatio: 2, console: {info: s => intents.push(s)},
    setTimeout() {}, cancelAnimationFrame() {},
    ResizeObserver: class { constructor(cb) { resize = cb; } observe() {} },
    Date: {now: () => 0}, ImageData: class {}, ripples() {},
    maplibregl: {
      LngLatBounds: class { extend() { return this; } },
      Map: class {
        on(name, cb) { events[name] = cb; }
        getZoom() { return 7; }
        resize() {} addImage() {} getSource() {}
        fitBounds() { frames.push('fit'); }
        easeTo(options) { frames.push(options); }
        project() { return {x: 150, y: 170}; }
      },
    },
    rideStyle: () => ({sources: {route: {}}, layers: [{id: 'path', paint: {}}]}),
    FuelPlan: require('../assets/ride_map/fuel_plan.js'),
    WeatherPlan: require('../assets/ride_map/weather_plan.js'),
  });
  vm.runInContext(fs.readFileSync(require.resolve('../assets/ride_map/weather.js'), 'utf8'), context);
  return {context, get, frames, intents, load: () => events['style.load'](), resize: () => resize()};
}

test('the passage forecast stays centered at the traffic projection, even without weather data', () => {
  const {context, get, frames, intents, load, resize} = weather();
  const point = [6.15, 45], passage = 9*3600+20*60;
  const plan = {
    start: passage, duration: 0, distance: 5600, title: 'Travaux',
    lines: [[[6,45], [7,45]]],
    stops: [{name:'Travaux', seconds:0, hours:{}, point, meters:5600}],
  };
  context.openWeather(plan, {reduced:true, focused:true, zone:'UTC'});
  load();
  resize();
  assert.equal(get('summary').textContent.includes('Prévu à 09 h 20'), true);
  assert.match(get('summary').textContent, /Prévision indisponible/);
  assert.equal(get('compare').hidden, true);
  assert.equal(get('stops').hidden, true);
  assert.equal(get('km').textContent, '5,6 km');
  assert.deepEqual(frames[0].center, point);
  assert.deepEqual(frames.at(-1).center, point);
  get('radar').onclick();
  assert.deepEqual(intents, ['weather:radar:0']);
});

test('selection at a stage boundary centers the chosen passage and sends its index to the radar', () => {
  const {context, get, frames, intents, load, resize} = weather();
  const lines = [[[4,44,0],[5,45,1000]], [[6,46,0],[7,47,1000]]];
  const stops = lines.flatMap((line, stage) => line.map(([x,y,at]) => ({
    stage, seconds:stage*100+at/10, meters:stage*1000+at, at, point:[x,y], hours:{},
  })));
  const plan = {start: 7200, duration: 200, distance:2000, title:'Cols', lines, stops};
  context.openWeather(plan, {reduced:true, zone:'UTC'});
  load();
  assert.equal(frames[0], 'fit');
  for (const i of [2,1]) {
    context.jump(i);
    resize();
    assert.deepEqual(frames.at(-1).center, stops[i].point);
    assert.equal(frames.at(-1).duration, 0);
    get('radar').onclick();
    assert.equal(intents.at(-1), 'weather:radar:'+i);
  }
  get('fit').onclick();
  assert.equal(frames.at(-1), 'fit');
});

test('web passage selection updates the forecast and the radar receives the selected stop', () => {
  const {context, get, frames, intents, load} = weather();
  const lines = [[[4,44,0],[5,45,1000]]];
  const stops = lines[0].map(([x,y,at],i) => ({
    stage:0, seconds:i*600, meters:at, at, name:'Point '+i, point:[x,y], hours:{},
  }));
  let details;
  context.openWeather({start:7200, duration:600, distance:1000, title:'Cols', lines, stops},
    {reduced:true, zone:'UTC', onDetails: value => {details=value;}});
  load();
  get('passages').onclick();
  assert.equal(details.kind, 'passages');
  assert.equal(details.index, 0);
  assert.equal(details.stops[1].time, '02:10');
  details.jump(1);
  assert.equal(get('place').textContent, 'Point 1');
  assert.deepEqual(frames.at(-1).center, stops[1].point);
  get('radar').onclick();
  assert.equal(details.kind, 'radar');
  assert.deepEqual(details.focus, stops[1].point);
  assert.equal(details.focusLabel, 'Point 1');
  assert.deepEqual(details.lines, lines);
  assert.deepEqual(intents, []);
});
