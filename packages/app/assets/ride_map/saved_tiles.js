'use strict';
// No HTTP fallback. Only the local, authenticated pack can resolve these keys.
let hasLand = false;
const decode = value => Uint8Array.from(atob(value), c => c.charCodeAt(0)).buffer;
function packKey(url) {
  const tile = /^holly:\/\/tiles\/([vr]-\d+-\d+-\d+)$/.exec(url);
  if (tile) return tile[1];
  const glyph = /^holly:\/\/fonts\/Noto Sans (Regular|Bold)\/(\d+)-\d+\.pbf$/.exec(decodeURIComponent(url));
  if (glyph) return 'f-' + (glyph[1] === 'Bold' ? 'b' : 'r') + '-' + glyph[2];
  return null;
}
maplibregl.addProtocol('holly', async ({url}) => {
  const key = packKey(url);
  const bytes = key && await window.flutter_inappwebview.callHandler('offlineTile', key);
  if (!bytes) {
    if (key?.startsWith('r-')) throw new Error('Relief hors zone');
    return {data: new ArrayBuffer(0)};
  }
  if (key.startsWith('v-')) hasLand = true;
  return {data:decode(bytes)};
});

function savedStyle(style, vector, terrain) {
  style.glyphs = 'holly://fonts/{fontstack}/{range}.pbf';
  style.sources.land = {type: 'vector', tiles: ['holly://tiles/v-{z}-{x}-{y}'], minzoom: 7, maxzoom: vector};
  if (terrain >= 7) {
    Object.assign(style.sources.shading, {tiles: ['holly://tiles/r-{z}-{x}-{y}'], minzoom: 7, maxzoom: terrain});
  } else {
    style.layers = style.layers.filter(layer => layer.source !== 'shading');
    delete style.sources.shading;
  }
}

// Marching squares in Terrarium height tiles. Cells with missing elevation or
// ambiguous diagonal saddles are left open instead of joining different ridges.
function fieldContours(rgba, size, z, x, y, interval) {
  const scale = 2 ** z;
  const point = (i,j) => [(x + (i+.5)/size)/scale*360-180,
    Math.atan(Math.sinh(Math.PI*(1-2*(y+(j+.5)/size)/scale)))*180/Math.PI];
  const height = (i,j) => {
    const k = (j*size+i)*4;
    return rgba[k+3] ? rgba[k]*256+rgba[k+1]+rgba[k+2]/256-32768 : NaN;
  };
  const lines = [];
  const step = size >= 128 ? 3 : 1;
  for (let j=0;j<size-step;j+=step) for (let i=0;i<size-step;i+=step) {
    const h = [height(i,j),height(i+step,j),height(i+step,j+step),height(i,j+step)];
    const low=Math.min(...h), high=Math.max(...h);
    if (!Number.isFinite(low) || low < -500 || high > 9000 || low === high) continue;
    const cols=[i,i+step,i+step,i], rows=[j,j,j+step,j+step];
    for (let level=Math.floor(low/interval)*interval+interval;level<=high;level+=interval) {
      const pair=[];
      for(let a=0;a<4;a++) {
        const b=(a+1)%4;
        if ((h[a]<level)===(h[b]<level)) continue;
        const t=(level-h[a])/(h[b]-h[a]);
        pair.push(point(cols[a]+t*(cols[b]-cols[a]),rows[a]+t*(rows[b]-rows[a])));
      }
      if(pair.length===2) lines.push(pair);
      if(lines.length>=12000) return lines;
    }
  }
  return lines;
}

function showField(map, config) {
  if(!map || !map.getSource('land')) return;
  // Keep the rider's choice when the guide temporarily disables costly relief.
  map.__fieldConfig = config;
  const eco = typeof economy !== 'undefined' && economy;
  const visibility=on=>on?'visible':'none';
  for(const id of ['altitude','shadows','block-shadows']) {
    if(map.getLayer(id))map.setLayoutProperty(id,'visibility',visibility(config.relief && !eco));
  }
  for(const id of ['stations','startEnd']) {
    if(map.getLayer(id))map.setLayoutProperty(id,'visibility',visibility(config.marks));
  }
  function layer(id,data,paint,zoom) {
    if(map.getSource(id)) {map.getSource(id).setData(data);return;}
    map.addSource(id,{type:'geojson',data});
    const spec={id,source:id,type:id==='contours'?'line':'circle',minzoom:zoom,paint};
    map.addLayer(spec,map.getLayer('routeShade')?'routeShade':undefined);
  }
  const line=coordinates=>({type:'MultiLineString',coordinates});
  const dots=(id,points,color,zoom)=>layer(id,{type:'MultiPoint',coordinates:points},{
    'circle-radius':id==='junctions'?3:5,'circle-color':color,
    'circle-stroke-width':1.4,'circle-stroke-color':config.day?'#fff':'#10202a'
  },zoom);
  dots('junctions',config.junctions,config.day?'#215fad':'#90bfff',12);
  dots('landmarks',config.points,config.day?'#b04416':'#ffb068',9);
  layer('contours',line([]),{
    'line-color':config.day?'#80582b':'#dfbb84','line-width':1,'line-opacity':.55,
  },10);
  if(map.__fieldUpdate)map.off('moveend',map.__fieldUpdate);
  map.__fieldUpdate=null;
  if(eco || !config.contours || config.z<7)return;
  const cache=new Map();
  let generation=0, area='';
  const update=async ()=>{
    const zoom=map.getZoom(),z=Math.min(config.z,Math.floor(zoom)), step=zoom>=13?50:100;
    if(zoom<10)return;
    const center=map.getCenter(),n=2**z;
    const x=Math.floor((center.lng+180)/360*n),y=Math.floor((1-Math.asinh(Math.tan(center.lat*Math.PI/180))/Math.PI)/2*n);
    const key=[z,x,y,step].join('-');
    if(area===key)return;
    area=key;
    const current=++generation, segments=[];
    for(const [a,b] of [[0,0],[1,0],[-1,0],[0,1],[0,-1],[1,1],[-1,1],[1,-1],[-1,-1]]){
      const u=(x+a+n)%n,v=y+b,tile='r-'+z+'-'+u+'-'+v, k=tile+'-'+step;
      if(current!==generation || map.__fieldUpdate!==update)return;
      if(!cache.has(k)){
        try {
          const raw=await window.flutter_inappwebview.callHandler('offlineTile',tile);
          if(!raw)continue;
          const bitmap=await createImageBitmap(new Blob([decode(raw)],{type:'image/png'}),{colorSpaceConversion:'none'});
          const s=bitmap.width;
          if(s!==bitmap.height || s!==256){bitmap.close();continue;}
          const canvas=document.createElement('canvas');
          canvas.width=canvas.height=s;
          const ctx=canvas.getContext('2d',{willReadFrequently:true});
          ctx.drawImage(bitmap,0,0);
          bitmap.close();
          cache.set(k,fieldContours(ctx.getImageData(0,0,s,s).data,s,z,u,v,step));
          if(cache.size>12)cache.delete(cache.keys().next().value);
        } catch {continue;}
      }
      segments.push(...cache.get(k));
      if(segments.length>=30000)break;
    }
    if(current===generation && map.__fieldUpdate===update)map.getSource('contours')?.setData(line(segments));
  };
  map.__fieldUpdate=update;
  map.on('moveend',update);
  update();
}
