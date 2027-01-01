'use strict';
let savedMap, savedBounds, reducedMotion, lines = [], fuel = [];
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
function openSaved(day, vector, terrain, reduced, palette){
  try{
    reducedMotion=reduced;
    setRideClub(palette, document.documentElement, day);
    const style=rideStyle(day,[]);
    style.layers.find(l=>l.id==='path').paint['line-color']=rideClub?.accent ?? (day?'#00796c':'#56f4ce');
    savedStyle(style, vector, terrain);
    style.sources.route.data={type:'MultiLineString',coordinates:lines};
    const ends = lines.flatMap(l=>[l[0],l[l.length-1]]);
    for(const [id,points,color,radius,minzoom] of [
      ['stations',fuel,rideClub?.action ?? '#ffb068',5,10],
      ['startEnd',ends,rideClub?.accent ?? (day?'#087f71':'#50efd1'),6,0],
      ['me',[],rideClub?.action ?? '#2d8dfe',8,0]
    ]){
      style.sources[id]={type:'geojson',data:{type:'MultiPoint',coordinates:points}};
      style.layers.push({id,source:id,type:'circle',minzoom,paint:{
        'circle-radius':radius,'circle-color':color,'circle-stroke-width':2,
        'circle-stroke-color':rideClub?.base ?? (id==='me'?'#ffffff':'#091d24')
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
