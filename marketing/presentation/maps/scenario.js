// Deliberately drive product entry points. No replacement map, UI or camera.
window.studio = (() => {
  const get = async (path) => (await fetch(path)).json()
  const $ = id => document.getElementById(id)
  const bike = 'La route du Galibier'
  const image = async name => {
    const bytes = new Uint8Array(await (await fetch('data/' + name + '.jpg')).arrayBuffer())
    let out = ''
    for (let k=0;k<bytes.length;k+=16384) out+=String.fromCharCode(...bytes.slice(k,k+16384))
    return btoa(out)
  }
  let f, g, faces, last=-1, scene, rideForward=false
  const has = (id) => $(id) && !$(id).hidden && $(id).getClientRects().length > 0
  function input(id,value) {
    $(id).value=value
    $(id).dispatchEvent(new Event('input',{bubbles:true}))
  }
  // Local price and access service. All pump readings, brands, reservations and
  // group ranges are fictional. All road geometry follows the studio GPX.
  function openStations(option, locate=false) {
    const track=f.replay.points
    const now=Date.now()
    const pumps=[
      [1370,'Carrefour Market','Le Bourg-d’Oisans','Route de Grenoble',1.879,245,80],
      [3800,'TotalEnergies','Le Bourg-d’Oisans','Route des Alpes',1.926,322,112],
      [12270,'Élan','Le Freney-d’Oisans','Route nationale',1.899,138,76],
      [29005,'AVIA','La Grave','Route du Lautaret',1.952,172,80],
      [63895,'Esso','Valloire','Avenue de la Vallée d’Or',1.923,175,79],
    ]
    const catalog=pumps.map(([d,brand,ville,adresse,price],j)=>({
      id:j+1,brand,ville,adresse,card:true,highway:false,point:FuelPlan.at(track,d),
      fuels:Object.fromEntries(['SP98','E10','SP95'].map((k,i)=>[k,{price:price-[0,.076,.042][i],updated:now-7200000}]))}))
    window.flutter_inappwebview={callHandler:async(_,action,data)=>{
      if(action==='stations')return {stations:catalog,fetchedAt:now}
      if(action==='cached')return null
      if(action==='locate'&&locate){
        fuelPosition(FuelPlan.at(track,820))
        return true
      }
      if(action==='groupRange')return {sharing:data.action!=='clear',others:4,fuels:['SP98','E10'],reach:21000,full:206000}
      if(action==='route'){
        const [d,,,,,extraMeters,extraSeconds]=pumps[data.stationId-1]
        const start=data.end?Math.max(0,d-1500):locate?FuelPlan.locate(track,data.start,null).meters:0,end=data.end?Math.min(track.at(-1)[2],d+1500):d
        const shape=[data.start,...track.filter(p=>p[2]>start&&p[2]<end).map(p=>p.slice(0,2)),data.end||catalog[data.stationId-1].point]
        const meters=end-start+extraMeters
        return {meters,shape,extraMeters,extraSeconds,seconds:Math.round(meters/11)+extraSeconds,toPumpMeters:Math.round(d-start+extraMeters/2)}
      }
      if(action==='preferences'){localStorage.setItem('fuel.preferences',JSON.stringify(data));return true}
      throw Error(action)
    }}
    openFuel(f.replay,{...option,stepId:31,progress:locate?null:0,guidance:!locate,along:false,
      preferences:{bike:{tank:18,reserve:35,name:'Yamaha Tracer 9 GT'},consumption:5.2,fuel:'SP98',liters:14,
        reading:{key:'step:31',time:now,limit:83000}}})
  }
  async function setup(name,opts={}) {
    scene=name
    const option={day:opts.day??false,reduced:false,title:bike}
    if(name==='guide') {
      g=opts.frame?[opts.frame]:await get('guidance.json')
      guideUpdate(g[0])
      return
    }
    f=await get('studio.json')
    if(name==='fuel'){
      const boot=performance.now()
      Date.now=()=>f.weather.start*1000-1800000+Math.round(performance.now()-boot)
      return openStations(option,opts.locate)
    }
    if(name==='roadbook'){
      const http=window.fetch
      window.fetch=(arg,opts)=>{
        const url=new URL(arg,location.href)
        if(url.origin===location.origin)return http(arg,opts)
        if(url.hostname==='data.geopf.fr'&&url.pathname.endsWith('/search')) {
          const q=url.searchParams.get('q').toLowerCase()
          const features=f.roadbook.doc.stops.filter(s=>s.name.toLowerCase().includes(q))
            .map(({name,point})=>({type:'Feature',properties:{label:name},geometry:{type:'Point',coordinates:point}}))
          return Promise.resolve(Response.json({features}))
        }
        throw Error('Unsupported request')
      }

      const doc=structuredClone(f.roadbook.doc)
      if(opts.initial!==undefined)doc.stops=doc.stops.slice(0,opts.initial)
      if(opts.restore)Object.assign(doc,JSON.parse(localStorage.getItem('roadbook.draft')))
      window.flutter_inappwebview={callHandler:async (tool,method,data)=>{
        if(tool!=='roadbook')throw Error(tool)
        if(method==='route'){
          const pts=f.track.points
          const nearest=point=>{
            let best=-1,min=150
            for(let i=0;i<pts.length;i++){
              const d=FuelPlan.distance(point,pts[i])
              if(d<min){best=i;min=d}
            }
            return best
          }
          const a=nearest(data.start),b=nearest(data.end)
          if(a<0||b<0||a===b)throw Error('Position en dehors de la trace')
          const coords=pts.slice(Math.min(a,b),Math.max(a,b)+1).map(p=>p.slice(0,2))
          const meters=Math.abs(pts[b][2]-pts[a][2])
          const seconds=f.roadbook.sections.reduce((sum,leg,i)=>{
            const lo=i?pts[f.roadbook.sections[i-1].end][2]:0,hi=pts[leg.end][2]
            const overlap=Math.max(0,Math.min(hi,pts[Math.max(a,b)][2])-Math.max(lo,pts[Math.min(a,b)][2]))
            return sum+Math.round(leg.seconds*overlap/(hi-lo))
          },0)
          return {shape:b<a?coords.reverse():coords,meters,seconds}
        }
        if(method==='draft'){localStorage.setItem('roadbook.draft',JSON.stringify(data));return true}
        if(method==='export')return (await fetch('/galibier.gpx',{method:'POST',body:data})).ok
        if(method==='save')return (await fetch('/galibier.json',{method:'POST',body:JSON.stringify(data)})).ok
        throw Error(method)
      }}
      return openRoadbook({...option,draft:doc,library:true})
    }
    if(name==='weather') return openWeather(f.weather,{...option,zone:'UTC'})
    if(name==='index') {
      const track=f.replay
      const names=['Lou','Maxime','Léa','Nora','Hugo','Jules']
      const photos=['romanche','grave','galibier']
      const source=await Promise.all([...names.map((n,i)=>'rider'+i),...photos].map(image))
      window.rideMemory=(key)=>{
        if(key) return
        const people=names.map((name,i)=>({id:i+1,name,avatar:true,main:i===0}))
        const dist=track.points.at(-1)[2]
        syncMemories({people,photos:photos.map((name,i)=>({key:'p'+i,stop:[23800,28700,45100][i]/dist}))})
        names.forEach((name,i)=>{
          const id=i+1
          syncMemories({key:'a'+id,image:source[i]})
          if(!i)return
          const delay=[0,-42,34,-79,68,96][i]*1000
          const path=track.points.map(([x,y],j)=>[x,y,track.times[j]+delay+Math.round(i*1250*Math.sin((track.times[j]-track.times[0])/210000))])
          syncMemories({id,path})
        })
        photos.forEach((name,i)=>syncMemories({key:'p'+i,image:source[i+6]}))
      }
      return openRide(track,{...option,recording:true,memories:true})
    }
    if(name==='live'){
      if(opts.free) {
        openRide({points:[]},{...option,title:'Balade personnelle',live:{free:true,personal:true},event:{positions:[]}})
        // Feed only the recorded section, never the future route or planned stops.
        const {points,metrics,times}=f.replay
        const start=points.findIndex(p=>p[2]>=23800)
        const elev=metrics[0].values
        const index=points.findIndex(p=>p[2]>=opts.free)
        const sample=i=>Math.round(points[i][2]*(elev.length-1)/points.at(-1)[2])
        const heights=elev.slice(sample(start),sample(index)+1)
        const point=points[index].slice(0,2),prev=points[index-1]
        const heading=(Math.atan2((point[0]-prev[0])*Math.cos(point[1]*Math.PI/180),point[1]-prev[1])*180/Math.PI+360)%360
        const fix=()=>liveFix({point,heading,accuracy:4,time:Date.now(),speed:opts.speed||0})
        fix()
        syncRideRecording({meters:Math.round(points[index][2]-points[start][2]),
          seconds:Math.round((times[index]-times[start])/1000),
          ascent:Math.round(heights.slice(1).reduce((sum,z,i)=>sum+Math.max(0,z-heights[i]),0)),
          trail:points.slice(start,index+1).map(p=>p.slice(0,2))})
        setInterval(fix,3000)
        return
      }
      rideForward=!!opts.rideForward
      if(rideForward){
        const boot=performance.now()
        Date.now=()=>1815821040000+Math.round(performance.now()-boot)
      }
      faces=await Promise.all([0,1,2,3,4,5].map(i=>image('rider'+i)))
      openRide(f.replay,{...option,live:{self:f.live[0][0].id,index:1,count:1,stepId:31},event:{positions:[]}})
      sendCrew(0)
    }
  }
  function sendCrew(i){
    const t=Date.now()
    const pos=f.live[i].map((p,k)=>({...p,time:t,hasImage:true,image:i?null:faces[k]}))
    // On the approach to a stop one motorcyclist slows, parks, then restarts.
    // Time-remap only this rider's actual samples, never the positions of others.
    const rephase=(k,d,factor)=>{
      const a=Math.floor(d),b=Math.ceil(d)
      pos[k].point=f.live[a][k].point.map((v,j)=>v+(f.live[b][k].point[j]-v)*(d-a))
      pos[k].speed*=factor
    }
    const ease=(v)=>Math.max(0,Math.min(1,v))
    const slow=ease((i-12)/14),resume=ease((i-65)/12)
    if(i>12)rephase(1,12+14*(slow-slow**2/2)+6*resume**2+Math.max(0,i-77),1-slow+resume)
    if(i>30)rephase(3,30+.6*(i-30),.6)
    const me=pos[0]
    if (rideForward) {
      // Continue along the same studio trace after Lou leaves the lay-by.
      // Analytic speed and integrated distance keep the simulated fixes in sync.
      const m = 40272 + i*5.45 + 6*(1-Math.cos(i/12))
      const [x,y]=FuelPlan.at(f.replay.points,m-12)
      const [x2,y2]=FuelPlan.at(f.replay.points,m+12)
      me.heading=(Math.atan2((x2-x)*Math.cos(y*Math.PI/180),y2-y)*180/Math.PI+360)%360
      me.speed=i?10.9+Math.sin(i/12):0
      me.point=FuelPlan.at(f.replay.points,m)
    }
    liveFix({...me,accuracy:3,heading:me.heading??0})
    syncLivePeople({positions:pos})
  }
  function state(){
    const m=scene==='guide'?guideMap:map
    const b=document.body.innerText.trim()
    return {scene,loaded:!!m?.areTilesLoaded(),active:!!m?.isStyleLoaded(),msg:b.slice(0,280),
      forbidden:/chargement|préparation|indisponible|réessayer|tracé simplifié|erreur|signal GPS perdu/i.test(b),
      ...(scene==='guide'?{ready,failed,heading:frame.heading,direction:frame.direction}:
       scene==='live'?{group,valid:session.read(Date.now()).valid,people:riders.size}:
       scene==='index'?{street,relief,playing,fraction,captured,photo:has('moment'),photoLabel:$('momentLabel').textContent}:
       scene==='roadbook'?{flight:!!flight,working,stops:doc.stops.length}:{}),
      pose:m?[m.getCenter().lng,m.getCenter().lat,m.getBearing(),m.getPitch(),m.getZoom()]:null}
  }
  function advance(i,dt=1000/30,drive=0) {
    const n=Math.floor(i*drive/500+1e-8)
    if(n>last) {
      if(scene==='guide'&&n>0)guideUpdate(g[n])
      if(scene==='live')sendCrew(n)
      last=n
    }
    filmClock.step(dt)
    return state()
  }
  return {setup,state,advance,input,sendCrew}
})()
