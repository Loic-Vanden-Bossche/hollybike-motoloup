// Executed in the isolated Chrome MCP Playwright tab after studio.setup().
async (page, stem, first, last, step = 1000/30, gps = 0, scale = 2) => {
  const origin='http://127.0.0.1:18761'
  if(!page.url().startsWith(origin+'/')) throw Error('Wrong tab')
  const c=await page.context().newCDPSession(page)
  const {width,height}=await page.evaluate(()=>({width:innerWidth,height:innerHeight}))
  const shots=[],t=Date.now()
  const post=async(path,data)=>{
    const res=await page.request.post(origin+'/'+path,{data,headers:{Origin:origin}})
    if(!res.ok())throw Error('Local write '+path+' '+res.status())
    await res.dispose()
  }
  for(let i=first;i<last;i++){
    const state=await page.evaluate(([i,step,gps])=>studio.advance(i,step,gps),[i,step,gps])
    if(state.failed||state.forbidden)throw Error('Unsafe frame '+i+JSON.stringify(state))
    const {data}=await c.send('Page.captureScreenshot',{format:'jpeg',quality:98,optimizeForSpeed:true,clip:{x:0,y:0,width,height,scale},captureBeyondViewport:false})
    await post(stem+'/'+String(i).padStart(4,'0')+'.jpg',Buffer.from(data,'base64'))
    shots.push({i,...state})
  }
  await post(stem+'-'+first+'.json',JSON.stringify(shots))
  await c.detach()
  return {first,last,elapsed:Date.now()-t,incomplete:shots.filter(x=>!x.loaded).length,pose:shots.at(-1).pose,delta:shots.at(-1).fraction-shots[0].fraction}
}
