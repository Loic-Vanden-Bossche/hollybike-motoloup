// One fully loaded WebView. Keep the local controls, attributions and position.
async (page, name, scale=1.5) => {
  const origin='http://127.0.0.1:18761'
  if(!page.url().startsWith(origin+'/'))throw Error('Use the isolated film-maps tab')
  const c=await page.context().newCDPSession(page)
  const {width,height}=await page.evaluate(()=>({width:innerWidth,height:innerHeight}))
  await page.waitForFunction(()=>{
    const s=studio.state()
    return s.active&&s.loaded&&!s.working&&!s.forbidden&&!s.failed&&!/Calcul de la route|en cours…/.test(document.body.innerText)
  },undefined,{timeout:16000})
  await page.waitForTimeout(600)
  const state=await page.evaluate(()=>studio.state())
  const {data}=await c.send('Page.captureScreenshot',{format:'jpeg',quality:98,optimizeForSpeed:true,clip:{x:0,y:0,width,height,scale},captureBeyondViewport:false})
  const res=await page.request.post(origin+'/'+name+'.jpg',{data:Buffer.from(data,'base64'),headers:{Origin:origin}})
  if(!res.ok())throw Error('Local write '+name+' '+res.status())
  await res.dispose()
  await c.detach()
  return state
}
