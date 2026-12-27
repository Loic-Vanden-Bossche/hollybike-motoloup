// Fixed, simulated hourly observations for the demo only. Install in the isolated
// 127.0.0.1 page BEFORE requesting Preact's weather panel. No external traffic.
(() => {
 if (!['http://127.0.0.1:18761','http://127.0.0.1:18762'].includes(location.origin))return
 const http=window.fetch
 const now=1815816600
 const past=Array.from({length:13},(_,i)=>({time:Math.floor(now/600)*600-7200+i*600,path:'/v2/radar/fixture-'+i}))
 const pi=Math.PI
 const mercator=lat=>(1-Math.asinh(Math.tan(lat*pi/180))/pi)/2
 const noise=(x,y)=> {
   const ix=Math.floor(x),iy=Math.floor(y),u=x-ix,v=y-iy
   const hash=(a,b)=>{const s=Math.sin(367*a+319*b)*40745;return s-Math.floor(s)-.5}
   return (1-u)*((1-v)*hash(ix,iy)+v*hash(ix,iy+1))+u*((1-v)*hash(ix+1,iy)+v*hash(ix+1,iy+1))
 }
 // Sample a moving broken front, in kilometres over the western Alps, on a
 // radar grid at 1 km resolution. Existing RideRadar does all compositing.
 async function composite(path) {
   const [,v,channel,name,size,z,tx,ty]=path.split('/')
   const dim=Number(size),level=2**Number(z)
   const canvas=new OffscreenCanvas(dim,dim)
   const ctx=canvas.getContext('2d')
   const i=Number(name.split('-').at(-1))
   if(channel==='radar'){
     const img=ctx.createImageData(dim,dim)
     const px=img.data
     const colors=[[92,115,208,108],[81,133,236,176],[45,128,251,244],[6,185,217,248],[15,203,113,251],[87,197,58,253],[255,213,50,253],[255,142,38,254],[247,85,42,255]]
     const km=40075*Math.cos(45*pi/180)
     for(let row=0;row<dim;row++){
       const y=Math.floor(((Number(ty)+row/dim)/level - mercator(45.06))*km)
       if(Math.abs(y)>120)continue
       for(let col=0;col<dim;col++){
          const x=Math.floor(((Number(tx)+col/dim)/level - (180+6.32)/360)*km)
          if(Math.abs(x)>180)continue
          const a=x-5*i, b=y+1.6*i
          const dist=a+38-b*.35+6*Math.sin(b/16)
          const strength=1.6 - Math.abs(dist)/7 - Math.abs(b+12)/45 +
            2.4*noise(a/24,b/24)+1.4*noise(a/9,b/9)+.85*noise(a/3,b/3)+.46*noise(a,b)
          if(strength>0)px.set(colors[Math.min(8,Math.floor(strength*2.35))],4*(row*dim+col))
       }
     }
     ctx.putImageData(img,0,0)
   }
   return new Response(await canvas.convertToBlob())
 }
 window.fetch=async (arg,init)=>{
   const u=new URL(arg.url||arg,location.href)
   if (u.hostname==='api.rainviewer.com')return Response.json({host:'https://tilecache.rainviewer.com',radar:{past}})
   if (u.hostname==='tilecache.rainviewer.com')return composite(u.pathname)
   if (u.hostname==='api.open-meteo.com'){
     const slots=u.searchParams.get('latitude').split(',')
     const t=Date.parse(u.searchParams.get('start_date'))/1000
     const time=Array.from({length:72},(_,k)=>t+k*3600)
     return Response.json(slots.map((_,j)=>({hourly:{time,
        temperature_2m:time.map(()=>Math.round(16-9*Math.sin(Math.PI*j/slots.length))),
        wind_speed_10m:time.map(()=>14),wind_gusts_10m:time.map(()=>28),
        weather_code:time.map(()=>2),precipitation_probability:time.map(()=>19),
        precipitation:time.map(()=>0),is_day:time.map(()=>1),
     }})))
   }
   return http(arg,init)
 }
})()
