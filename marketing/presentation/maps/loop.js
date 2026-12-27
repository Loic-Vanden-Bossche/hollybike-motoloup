// Feed the real on-device generator. No predefined proposal, score or UI.
async function campaignLoop(legs){
 const names=['Annecy','Doussard','La Clusaz']
 const stops=legs.map(([point],i)=>({name:names[i],point}))
 const features=stops.slice(1).map(({name,point})=>({
   type:'Feature',properties:{label:name,city:name},geometry:{type:'Point',coordinates:point}
 }))
 const byLeg=({start,end})=>{
   const shape=legs.find(path=>FuelPlan.distance(start,path[0])<25&&FuelPlan.distance(end,path.at(-1))<25)
   if(!shape)throw Error('outside the fixture')
   const meters=Math.round(shape.slice(1).reduce((sum,p,i)=>sum+FuelPlan.distance(shape[i],p),0))
   return {shape,meters,seconds:Math.round(meters/12.5)}
 }
 const input={origin:stops[0],start:1815816600000,coffee:15,lunch:45,minutes:300,km:155,
   terrain:'mixed',consumption:5,avoidHighways:true,avoidTolls:true}
 const nearby=url=>new URL(url).searchParams.get('category')==='mairie'?{features}:{features:[]}
 if(typeof window==='undefined')return LoopPlan.generate(input,{get:nearby,route:byLeg,signal:new AbortController().signal,cache:new Map()})
 const http=window.fetch
 window.fetch=async (arg,init)=>{
   const u=new URL(arg.url||arg,location.href)
   if(u.hostname==='data.geopf.fr')return Response.json(nearby(u))
   if(u.hostname==='api.open-meteo.com'){
     const temps=[18,19,15,20],time=Array.from({length:24},(_,i)=>1815782400+3600*i)
     return Response.json(temps.map(temp=>({hourly:{time,temperature_2m:time.map(()=>temp),weather_code:time.map(()=>2),precipitation_probability:time.map(()=>16),is_day:time.map(()=>1)}})))
   }
   return http(arg,init)
 }
 window.flutter_inappwebview={callHandler:async (tool,method,data)=>{
   if(method==='route')return byLeg(data)
   if(method==='draft'){localStorage.setItem('roadbook.draft',JSON.stringify(data));return true}
   throw Error(method)
 }}
 Date.now=()=>1815816600000
 openRoadbook({day:false,reduced:false,library:true,consumption:5,draft:{
   start:input.start,name:'Annecy et les Aravis',profile:'scenic',avoidHighways:true,avoidTolls:true,
   stops:[{...stops[0],kind:'via',pause:0}]
 }})
 return 'initialized'
}
