const assert = require('node:assert/strict');
const fs = require('node:fs');
const test = require('node:test');
const vm = require('node:vm');

function dashboard() {
  let api, layouts = 0;
  const label = {}, calls = [];
  const bar = {hidden:true, querySelector: () => label};
  const context = vm.createContext({
    document: {getElementById: () => bar},
    window: {RideRadar: {create(map, callbacks) {
      api = callbacks;
      return {
        frame: (...args) => calls.push(args),
        pause: () => calls.push('pause'),
      };
    }}},
  });
  vm.runInContext(fs.readFileSync(require.resolve('../assets/ride_map/drive_radar.js'), 'utf8'), context);
  context.bindDriveRadar({}, () => {layouts++;});
  return {bar, label, calls, send: context.window.syncDriveRadar,
    get layouts() {return layouts;}, get api() {return api;}};
}

test('Both dashboards keep route space stable and only date loaded images', () => {
  const view = dashboard();
  assert.equal(view.api, undefined);
  assert.equal(view.bar.hidden, true);
  view.send({loading:true});
  assert.equal(view.bar.hidden, false);
  assert.equal(view.label.textContent, 'Radar…');
  const first = {time:100000,path:'/v2/radar/ab'};
  view.send(first);
  view.send(first);
  assert.deepEqual(view.calls, [[100000,.44,'/v2/radar/ab']]);
  view.api.loaded(100000);
  assert.match(view.label.textContent, /Radar \d\d:\d\d/);
  view.api.busy(true);
  assert.equal(view.label.textContent, 'Radar…');
  view.api.busy(false);
  assert.match(view.label.textContent, /Radar \d\d:\d\d/);
  view.send({...first,path:'/v2/radar/updated'});
  assert.deepEqual(view.calls.at(-1), [100000,.44,'/v2/radar/updated']);
  view.send({time:100600,path:'/v2/radar/cd'});
  view.api.failed(100000);
  assert.equal(view.label.textContent, 'Radar…');
  view.api.failed(100600);
  assert.equal(view.label.textContent, 'Radar indisponible');
  assert.equal(view.calls.at(-1), 'pause');
  view.send(first);
  view.api.loaded(first.time);
  view.send({failed:true});
  assert.equal(view.calls.at(-1), 'pause');
  assert.equal(view.label.textContent, 'Radar indisponible');
  assert.equal(view.layouts, 1);
  view.send(null);
  view.api.loaded(first.time);
  assert.equal(view.bar.hidden, true);
  assert.equal(view.layouts, 2);
});

test('Both dashboards isolate the overlay from the GPS and attribute RainViewer', () => {
  for (const name of ['guide','live']) {
    const source = fs.readFileSync(require.resolve('../assets/ride_map/' + name + '.html'), 'utf8');
    assert.match(source, /<a href="https:\/\/www\.rainviewer\.com\/">RainViewer<\/a>/);
    assert.match(source, /connect-src https:\/\/tilecache\.rainviewer\.com/);
    assert.ok(source.includes('src="radar_layer.js"'));
    assert.ok(source.includes('src="drive_radar.js"'));
  }
});
