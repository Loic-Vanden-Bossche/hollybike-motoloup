const $ = id => document.getElementById(id);
const symbols = {
  radar: 'M21 12a9 9 0 1 1-9-9 M17 12a5 5 0 1 1-5-5 M12 12l8-8 M13 12a1 1 0 1 1-2 0 1 1 0 1 1 2 0',
  list: 'M8 6h13M8 12h13M8 18h13M3 6h1M3 12h1M3 18h1',
  gust: 'M4 21V3l16 3v6L4 15M10 5v8M15 6v6',
  back: 'M20 12H4 M11 5l-7 7 7 7',
  fit: 'M4 9V4h5 M15 4h5v5 M20 15v5h-5 M9 20H4v-5 M8 12h8 M12 8v8',
  drop: 'M12 2C10 6 5 10 5 15a7 7 0 0 0 14 0C19 10 14 6 12 2ZM9 15q0 3 3 3',
  rainfall: 'M5 15a4 4 0 0 1 1-8 6 6 0 0 1 11.6 1A4 4 0 0 1 19 15M9 14l-2 5m7-5-3 8m7-5-1 3',
  wind: 'M2 8h10a3 3 0 1 0-3-3M3 12h15a3 3 0 1 0-3-3M4 16h10a3 3 0 1 1-3 3',
  play: 'M7 4v16l13-8Z', pause: 'M8 5v14M16 5v14',
  next: 'M9 5l7 7-7 7', close: 'M6 6l12 12M6 18 18 6',
  schedule: 'M22 12a10 10 0 1 1-6-9 M12 6v6l4 2 M20 2v6 M17 5h6',
};
function symbol(name) {
  return '<svg aria-hidden="true" viewBox="0 0 24 24"><path d="' + symbols[name] +
    '" ' + (name === 'play' ? 'fill="currentColor"' : '') + '/></svg>';
}
function sky(name) {
  const sun = '<g class="sun"><circle cx="19" cy="19" r="10"/><path d="M19 1v3m0 30v3M1 19h3m30 0h3M6 6l2 2m22 22 2 2M6 32l2-2M30 8l2-2"/></g>';
  const cloud = '<path class="cloud" d="M12 39a9 9 0 0 1 0-18 13 13 0 0 1 25 3 7.5 7.5 0 1 1 0 15Z"/>';
  const art = {
    sun: '<g transform="translate(9 9)">' + sun + '</g>',
    part: '<g transform="translate(4 4)">' + sun + '</g>' + cloud,
    moon: '<path class="sun" d="M24 7A18 18 0 1 0 46 30 18 18 0 0 1 24 7Z"/>',
    cloud, fog: cloud + '<path d="M6 44h30M16 49h28"/>',
    rain: cloud + '<path class="drops" d="M13 44l-2 5m12-5-3 9m13-9-2 5"/>',
    storm: cloud + '<path class="sun" d="M25 29l-9 14h8l-1 11 11-17h-9Z"/>',
    snow: cloud + '<path class="drops" d="M12 46v1m10 3v1m10-6v1"/>',
    unknown: '<path d="M19 20a8 8 0 1 1 13 6l-5 5v4m0 7v1"/>',
  };
  return '<svg class="sky" viewBox="0 0 54 56" aria-hidden="true">' + art[name] + '</svg>';
}
function node(tag, cls, text) {
  const item = document.createElement(tag);
  item.className = cls;
  if (text != null) item.textContent = text;
  return item;
}

let data, day, reduced, focused, clock, calendar, compare, selected, rows, seconds = 0, index = -1;
let animation, playing = false, map, project, follow = false, trackColors;
const atTime = unix => clock.format(unix * 1000);
const onDay = unix => calendar.format(unix * 1000);
const km = meters => (meters / 1000).toLocaleString('fr-FR', {maximumFractionDigits: 1}) + ' km';
const riskText = v => v == null ? '—' : v + ' %';
const degrees = v => v == null ? '—' : v + '°';
const label = i => data.stops[i].name || 'Km ' + (data.stops[i].meters / 1000).toLocaleString('fr-FR', {maximumFractionDigits:1});
function datedTime(unix) {
  return (onDay(unix) !== onDay(data.start) ? onDay(unix) + ' · ' : '') + atTime(unix);
}
let weatherPalette;
function wetColor(risk) {
  if (weatherPalette) {
    return risk == null ? weatherPalette.muted : risk >= 50 ? weatherPalette.ink : weatherPalette.accent;
  }
  return risk == null ? '#8596a4' : risk >= 50 ? day ? '#225ed6' : '#81adff' : day ? '#008375' : '#60f2d1';
}

function renderMap() {
  const lines = data.lines.map(line => line.map(p => p.slice(0,2)));
  const points = lines.flat();
  let bounds;
  function fit() {
    if (!map || !bounds || $('scene').clientHeight < 155 || !$('sketch').hasAttribute('hidden')) return;
    if (focused || follow) {
      map.easeTo({center:rows[index].stop.point, zoom:focused ? 11 : Math.max(10,map.getZoom()), duration:0});
      return;
    }
    map.fitBounds(bounds, { padding: { left: 44, right: 44, top: 87, bottom: 52 },
      maxZoom: 14, duration: 0 });
  }
  $('fit').onclick = () => { follow = false; fit(); };
  const fallback = () => {
    if (!$('sketch').hasAttribute('hidden')) return;
    const canvas = $('sketch');
    canvas.removeAttribute('hidden');
    $('map').hidden = true;
    $('fit').disabled = true;
    $('fit').hidden = true;
    let minX=180, maxX=-180, minY=90, maxY=-90;
    for(const [x,y] of points){
      minX=Math.min(minX,x);maxX=Math.max(maxX,x);
      minY=Math.min(minY,y);maxY=Math.max(maxY,y);
    }
    const resize = () => {
      const w = canvas.clientWidth, h = canvas.clientHeight;
      const ratio = Math.cos((minY+maxY)*Math.PI/360);
      const scale = Math.max(1,Math.min((w-88)/Math.max(.0001,(maxX-minX)*ratio),
          (h-148)/Math.max(.0001,maxY-minY)));
      project = p => ({ x: w/2+(p[0]-(minX+maxX)/2)*ratio*scale, y: h/2+18-(p[1]-(minY+maxY)/2)*scale });
      canvas.replaceChildren();
      for (const line of lines) {
        const trace = document.createElementNS('http://www.w3.org/2000/svg','polyline');
        trace.setAttribute('points',line.map(p => {const a=project(p);return a.x+','+a.y;}).join(' '));
        trace.setAttribute('stroke','var(--mint)');
        canvas.append(trace);
      }
      layoutPins();
    };
    $('scene').querySelector('.legend').textContent = 'Tracé simplifié · Fond indisponible';
    new ResizeObserver(resize).observe($('scene'));
    resize();
  };
  try {
    const style = rideStyle(day,[]);
    style.sources.route.data = { type: 'MultiLineString', coordinates: lines };
    if (!focused) {
      style.sources.conditions = { type: 'geojson', data: trackColors };
      const path = style.layers.find(layer => layer.id === 'path');
      path.source = 'conditions';
      path.paint['line-color'] = ['get','color'];
    }
    bounds = points.reduce((b,p) => b.extend(p),new maplibregl.LngLatBounds());
    map = new maplibregl.Map({ container:'map', style, attributionControl:false,
      pixelRatio:Math.min(2,devicePixelRatio), center:focused ? rows[0].stop.point : points[0], zoom:focused ? 11 : 10, dragRotate:false });
    map.on('style.load', () => {
      if (!$('sketch').hasAttribute('hidden')) return;
      map.addImage('ripples',ripples(),{pixelRatio:2});
      map.addImage('clearance',new ImageData(16,16));
      project = p => map.project(p);
      fit();
      layoutPins();
    });
    map.on('move', layoutPins);
    map.on('movestart', e => { if(e.originalEvent) follow = true; });
    if (!focused) map.on('idle', namePlaces);
    map.on('webglcontextlost',fallback);
    new ResizeObserver(() => {map.resize();fit();}).observe($('scene'));
    setTimeout(() => { if (!project) fallback(); },6500);
  } catch { fallback(); }
}

function setWeatherPlace(i,name) {
  data.stops[i].name=name;
  const row=rows[i];
  row.button.querySelector('small').textContent=name;
  const description=name+', '+datedTime(row.time)+', '+row.description+', '+degrees(row.temp)+(row.warning?', '+row.warning:'');
  row.pin.setAttribute('aria-label',description);
  row.button.setAttribute('aria-label',description);
  if(index===i) $('place').textContent=name;
}

// A map label can still identify a checkpoint when commune lookup is unavailable.
function namePlaces() {
  const places = map.querySourceFeatures('land',{sourceLayer:'place'})
    .filter(p => p.geometry.type === 'Point' && ['city','town','village'].includes(p.properties.class));
  for (const [i,s] of data.stops.entries()) {
    if (s.name) continue;
    let limit = 2600;
    for (const place of places) {
      const d = FuelPlan.distance(s.point, place.geometry.coordinates);
      const name = place.properties['name:fr'] || place.properties.name;
      if (name && d < limit) { s.name = name; limit = d; }
    }
    if (s.name) setWeatherPlace(i,s.name);
  }
}

function paintRoute() {
  const features = [];
  for (let i=1;i<rows.length;i++) {
    const a=rows[i-1].stop, b=rows[i].stop;
    if (a.stage !== b.stage) continue;
    const line=data.lines[a.stage], middle=(a.at+b.at)/2;
    for (const [start,end,risk] of [[a.at,middle,rows[i-1].risk],[middle,b.at,rows[i].risk]]) {
      const coordinates = [FuelPlan.at(line,start), ...line.filter(p=>p[2]>start && p[2]<end).map(p=>p.slice(0,2)), FuelPlan.at(line,end)];
      features.push({type:'Feature',properties:{color:wetColor(risk)},geometry:{type:'LineString',coordinates}});
    }
  }
  trackColors = { type:'FeatureCollection',features };
  map?.getSource('conditions')?.setData(trackColors);
}

function cursor(p) {
  if (!project) return;
  const point=project(p);
  $('cursor').hidden=false;
  $('cursor').style.transform='translate3d('+(point.x-8)+'px,'+(point.y-8)+'px,0)';
}
function layoutPins() {
  if (!project || index<0) return;
  const w=$('scene').clientWidth, h=$('scene').clientHeight;
  const seen=[];
  const point=WeatherPlan.frame(data,seconds,index).point;
  cursor(point);
  const position=project(point);
  const priority = [...new Set([index,0,rows.length-1,...rows.map((r,i)=>i)])];
  for (const i of priority) {
    const row=rows[i], p=project(row.stop.point);
    const width=row.pin.offsetWidth || 74;
    const x=Math.min(w-width-6,Math.max(6,p.x-width/2));
    const top=[p.y-53,p.y+15].find(y => y>60 && y+37<h-36 &&
      !(position.x>x-8 && position.x<x+width+8 && position.y>y-8 && position.y<y+45) &&
      !seen.some(q=>Math.abs(q.x-x)<width+6 && Math.abs(q.y-y)<43));
    row.pin.hidden=top==null || p.x<0 || p.x>w || p.y<0 || p.y>h;
    if (row.pin.hidden) continue;
    row.pin.style.transform='translate3d('+x+'px,'+top+'px,0)';
    seen.push({x,y:top});
  }
}

function move(value, chosen) {
  seconds = value;
  const frame = WeatherPlan.frame(data,seconds,chosen);
  const old = index;
  index = frame.index;
  $('scrub').value=seconds;
  $('scrub').style.setProperty('--p',100*seconds/(data.duration || 1)+'%');
  $('clock').textContent=atTime(selected.start+seconds);
  $('scrub').setAttribute('aria-valuetext',datedTime(selected.start+seconds)+' · '+label(index));
  cursor(frame.point);
  if (old===index) return;
  const row=rows[index];
  for(const [i,r] of rows.entries()){
    r.button.setAttribute('aria-pressed',i===index);
    r.pin.classList.toggle('current',i===index);
  }
  $('role').textContent=focused?'Passage':index===0?'Départ':index===rows.length-1?'Arrivée':'Passage';
  $('km').textContent=km(row.stop.meters);
  $('place').textContent=(row.stop.name || 'Point '+(index+1)) + (row.stop.pause ? ' · Pause '+row.stop.pause+' min' : '');
  $('degrees').textContent=degrees(row.temp);
  $('summary').textContent=row.description+' · '+(selected.offset?'Simulé':'Prévu')+' à '+atTime(row.time).replace(':',' h ')+' · '+onDay(row.time);
  $('sky').innerHTML=sky(row.icon);
  $('risk').textContent=riskText(row.risk);
  $('rain').textContent=row.mm==null?'—':row.mm.toLocaleString('fr-FR',{maximumFractionDigits:1})+' mm';
  $('wind').textContent=row.wind==null?'—':row.wind+' km/h';
  $('gust').textContent=row.gust==null?'—':row.gust+' km/h';
  $('notice').textContent=row.warning || '';
  $('notice').hidden=!row.warning;
  if(!reduced) $('reading').animate([{opacity:.55,transform:'translateY(4px)'},{opacity:1,transform:'none'}],{duration:215,easing:'ease-out'});
  const list=$('stops');
  list.scrollTo({left:row.button.offsetLeft-list.offsetLeft-(list.clientWidth-row.button.clientWidth)/2,behavior:reduced?'instant':'smooth'});
  if (map && project && follow && $('sketch').hasAttribute('hidden')) {
    map.easeTo({center:row.stop.point, duration:reduced?0:450});
  }
  layoutPins();
}
function pause() {
  playing=false;
  cancelAnimationFrame(animation);
  $('play').innerHTML=symbol('play');
  $('play').setAttribute('aria-label','Lire la journée');
}
function jump(i) {
  if (!Number.isInteger(i) || !rows[i]) return;
  pause();
  follow = false;
  move(rows[i].stop.seconds,i);
  follow = true;
  if (map && project && $('sketch').hasAttribute('hidden')) {
    map.easeTo({center:rows[i].stop.point, zoom:Math.max(10,map.getZoom()), duration:reduced?0:450});
  }
}
function play() {
  if (playing) return pause();
  if (seconds >= data.duration) move(0);
  playing=true;
  $('play').innerHTML=symbol('pause');
  $('play').setAttribute('aria-label','Mettre en pause');
  const duration=Math.max(14, rows.length*2.7)*1000;
  const start=performance.now()-seconds/data.duration*duration;
  let last=0;
  function tick(now) {
    if(!playing)return;
    const value=Math.min(data.duration,Math.round((now-start)/duration*data.duration));
    if(now-last>32 || value===data.duration){
      if(!reduced || value===data.duration) move(value);
      else {
        const i=WeatherPlan.frame(data,value).index;
        if(i!==index)move(rows[i].stop.seconds,i);
      }
      last=now;
    }
    if(value>=data.duration)pause();
    else animation=requestAnimationFrame(tick);
  }
  animation=requestAnimationFrame(tick);
}
function choose(option) {
  pause();
  selected=option;
  const {best,original}=compare;
  const preview=selected.offset!==0;
  $('subtitle').textContent=(preview?'Simulation · ':'')+onDay(option.start)+' · '+km(data.distance);
  $('subtitle').title=data.title;
  $('from').textContent=atTime(option.start);
  const arrival=option.start+data.duration;
  const dayChange=onDay(arrival)!==onDay(option.start);
  $('to').textContent=atTime(arrival)+(dayChange?' · '+onDay(arrival).split(' ')[0]:'');
  $('to').title=datedTime(arrival);
  $('suggestion').textContent=preview?'Départ simulé à '+datedTime(option.start):
    best?'Moins de risque de pluie à '+datedTime(best.start):
    compare.options.length===1?'Départ à '+datedTime(original.start):'Comparer les départs';
  $('benefit').textContent=preview?'Comparer avec le départ prévu à '+atTime(original.start):
    best?'Risque de pluie de '+riskText(original.risk)+' à '+riskText(best.risk):
    original.risk==null?'Prévisions incomplètes · Détails':
    'Risque moyen de '+riskText(original.risk)+' · '+data.timing;
  $('stops').replaceChildren();
  $('pins').replaceChildren();
  rows=data.stops.map((stop,i)=>{
    const time=option.start+stop.seconds;
    const values=WeatherPlan.forecast(stop.hours,time);
    const warning=stop.warnings?.[time];
    const [icon,description]=WeatherPlan.condition(values.code,values.daylight);
    const button=node('button','mini',atTime(time));
    const reading=node('div','');
    if (warning) button.classList.add('warning');
    reading.innerHTML=sky(icon);
    reading.append(degrees(values.temp));
    button.append(reading,node('small','',label(i)));
    const pin=node('button','pin');
    if (warning) pin.classList.add('warning');
    pin.innerHTML=sky(icon);
    pin.append(degrees(values.temp));
    const name=label(i)+', '+datedTime(time)+', '+description+', '+degrees(values.temp)+(warning?', '+warning:'');
    for(const element of [pin,button]){
      element.setAttribute('aria-label',name);
      element.onclick=()=>jump(i);
    }
    $('stops').append(button);
    $('pins').append(pin);
    return {stop,time,button,pin,icon,description,warning,...values};
  });
  if (!focused) paintRoute();
  const current=index<0?undefined:index;
  index=-1;
  move(seconds,current);
}
function compareTimes() {
  pause();
  const dialog=$('dialog-title').closest('dialog');
  const single=compare.options.length===1;
  $('dialog-title').textContent=single?'Horaires de passage':'Comparer les départs';
  $('method').textContent=data.timing+' · '+(data.timed?'Progression selon le GPX.':'Progression estimée selon la distance.')+
    (single?' La sortie a déjà commencé.':compare.best?' Sélectionnez une heure pour simuler le trajet.':
      compare.options.some(o=>o.risk==null)?' Comparaison partielle.':' Aucun décalage ne réduit le risque moyen de cinq points.');
  $('choices').replaceChildren();
  for(const option of compare.options) {
    const best=option===compare.best;
    const row=node('button','choice'+(best?' best':''),datedTime(option.start));
    const text=option===compare.original?'Départ prévu':best?'Moins de pluie':
      (option.offset>0?'+':'−')+Math.abs(option.offset)/60+' min';
    row.append(node('span','',text),node('b','',riskText(option.risk)));
    row.setAttribute('aria-pressed',option===selected);
    row.disabled=option.risk==null && option!==compare.original;
    row.onclick=()=>{dialog.close();choose(option);};
    $('choices').append(row);
  }
  dialog.showModal();
}
function openWeather(plan,options) {
  data=plan;
  day=options.day;
  weatherPalette = options.palette;
  if (weatherPalette) setRideClub(weatherPalette, document.body, day);
  focused=options.focused===true;
  if (focused) {
    for (const id of ['compare','stops','passages']) $(id).hidden=true;
    document.querySelector('.controls').hidden=true;
    document.querySelector('h1').textContent='Météo au passage';
    document.querySelector('.legend').textContent='Prévision ponctuelle · Open-Meteo';
  }
  reduced=options.reduced || matchMedia('(prefers-reduced-motion: reduce)').matches;
  document.body.classList.toggle('day',day);
  document.body.classList.toggle('reduced',reduced);
  clock=new Intl.DateTimeFormat('fr-FR',{hour:'2-digit',minute:'2-digit',timeZone:options.zone});
  calendar=new Intl.DateTimeFormat('fr-FR',{weekday:'short',day:'numeric',month:'short',timeZone:options.zone});
  for(const el of document.querySelectorAll('[data-icon]'))el.innerHTML=symbol(el.dataset.icon);
  $('back').onclick=()=>console.info('weather:leave');
  $('close').onclick=()=>$('close').closest('dialog').close();
  $('scrub').max=data.duration;
  $('scrub').oninput=e=>{pause();move(+e.target.value);};
  $('play').onclick=play;
  $('radar').onclick=()=>{
    pause();
    if (!options.onDetails) return console.info('weather:radar:'+index);
    options.onDetails({
      kind:'radar', lines:data.lines, focus:rows[index].stop.point, focusLabel:label(index),
    });
  };
  $('passages').onclick=()=>{
    pause();
    if (!options.onDetails) return console.info('weather:passages:'+selected.offset);
    options.onDetails({
      kind:'passages', jump, index, simulated:!!selected.offset,
      stops:rows.map((r,i)=>({
        name:label(i), time:datedTime(r.time), distance:km(r.stop.meters),
        condition:r.description+' · '+degrees(r.temp), rain:riskText(r.risk), warning:r.warning,
      })),
    });
  };
  $('compare').onclick=()=>{
    compare=WeatherPlan.departures(data, Date.now()/1000);
    selected=compare.options.find(o=>o.offset===selected.offset) || compare.original;
    compareTimes();
  };
  document.addEventListener('visibilitychange',()=>{if(document.hidden)pause();});
  const now=Math.floor(Date.now()/1000);
  if (focused) {
    const original={start:data.start, offset:0};
    compare={original,options:[original]};
    seconds=0;
  } else {
    compare=WeatherPlan.departures(data, now);
    seconds=Math.max(0,Math.min(data.duration,now-data.start));
  }
  choose(compare.original);
  renderMap();
  return true;
}
