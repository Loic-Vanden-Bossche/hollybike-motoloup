async (page,first,last)=>{const origin='http://127.0.0.1:18761'
 if(!page.url().startsWith(origin+'/roadbook.html#road-camera'))throw Error('wrong tab')
 const c=await page.context().newCDPSession(page);const stats=[]
 for(let i=first;i<last;i++){
  const result=await page.evaluate(i=>{let s=studio.advance(i);return [s.active,s.loaded,s.flight,s.pose]},i)
  if(!result[2])throw Error('fin du survol')
  const {data}=await c.send('Page.captureScreenshot',{format:'jpeg',quality:98,optimizeForSpeed:true,clip:{x:0,y:0,width:996,height:710,scale:1.28},captureBeyondViewport:false})
  const res=await page.request.post(origin+'/survol/'+String(i).padStart(4,'0')+'.jpg',{data:Buffer.from(data,'base64'),headers:{Origin:origin}})
  if(!res.ok())throw Error('Local write '+i)
  await res.dispose();stats.push(result)
 }
 await c.detach();return [stats.filter(s=>!s[0]||!s[1]).length,stats.at(-1)]
}
