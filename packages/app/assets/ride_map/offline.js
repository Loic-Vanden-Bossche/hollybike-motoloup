'use strict';
// No HTTP fallback. Only the local, authenticated pack can resolve these keys.
let savedMap, savedBounds, reducedMotion, hasLand = false, lines = [], fuel = [];
const decode = value => Uint8Array.from(atob(value), c => c.charCodeAt(0)).buffer;
function packKey(url) {
  const tile = /^holly:\/\/tiles\/([vr]-\d+-\d+-\d+)$/.exec(url);
  if (tile) return tile[1];
  const glyph = /^holly:\/\/fonts\/Noto Sans (Regular|Bold)\/(\d+)-\d+.pbf$/.exec(decodeURIComponent(url));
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
function fitSaved(first=false){
  savedMap?.fitBounds(savedBounds,{padding:{top:56,bottom:72,left:32,right:32},
    duration: first || reducedMotion ? 0 : 500,maxZoom:14});
}
function focusSaved(point){
  savedMap?.easeTo({center:point,zoom:Math.max(savedMap.getZoom(),12),duration:reducedMotion?0:450});
}
function savedPosition(point){
  savedMap?.getSource('me')?.setData({type:'MultiPoint',coordinates:point?[point]:[]});
}
function openSaved(day, vector, terrain, reduced){
  try{
    reducedMotion=reduced;
    const style=rideStyle(day,[]);
    style.layers.find(l=>l.id==='path').paint['line-color']=day?'#00796c':'#56f4ce';
    style.glyphs='holly://fonts/{fontstack}/{range}.pbf';
    style.sources.land={type:'vector',tiles:['holly://tiles/v-{z}-{x}-{y}'],minzoom:7,maxzoom:vector};
    if(terrain>=7){
      Object.assign(style.sources.shading,{tiles:['holly://tiles/r-{z}-{x}-{y}'],minzoom:7,maxzoom:terrain});
    }else{
      style.layers=style.layers.filter(layer=>layer.source!=='shading');
      delete style.sources.shading;
    }
    style.sources.route.data={type:'MultiLineString',coordinates:lines};
    const ends = lines.flatMap(l=>[l[0],l[l.length-1]]);
    for(const [id,points,color,radius,minzoom] of [
      ['stations',fuel,'#ffb068',5,10],
      ['startEnd',ends,day?'#087f71':'#50efd1',6,0],
      ['me',[],'#2d8dfe',8,0]
    ]){
      style.sources[id]={type:'geojson',data:{type:'MultiPoint',coordinates:points}};
      style.layers.push({id,source:id,type:'circle',minzoom,paint:{
        'circle-radius':radius,'circle-color':color,'circle-stroke-width':2,
        'circle-stroke-color':id==='me'?'#ffffff':'#091d24'
      }});
    }
    savedBounds=new maplibregl.LngLatBounds();
    for(const line of lines) for(const p of line)savedBounds.extend(p);
    savedMap=new maplibregl.Map({container:'map',style,center:savedBounds.getCenter(),
      attributionControl:false,pixelRatio:Math.min(devicePixelRatio,2),zoom:9,minZoom:6,maxZoom:17});
    fitSaved(true);
    savedMap.on('style.load',()=>{
      savedMap.addImage('ripples',ripples(),{pixelRatio:2});
      savedMap.addImage('clearance',new ImageData(16,16));
    });
    let ready=false;
    savedMap.on('sourcedata',e=>{
      if(!ready && hasLand && e.sourceId==='land' && e.tile?.state==='loaded'){
        ready=true;
        console.info('offline:ready');
      }
    });
    savedMap.on('webglcontextlost',()=>console.info('offline:failed'));
  }catch{console.info('offline:failed');}
}
