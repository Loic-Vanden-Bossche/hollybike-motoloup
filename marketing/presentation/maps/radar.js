// Feed to Chrome MCP. The campaign server serves the unmodified Preact page,
// the maps server stores frames. Pass the contents of rain.js to open.
async (page,action='open',rain) => {
 const home='http://127.0.0.1:18761'
 const campaign='http://127.0.0.1:18762'
 if(action==='open'){
   if(!page.url().startsWith(home+'/'))throw Error('Use isolated map tab')
   await page.route('**/*',r=>{
     const url=r.request().url()
     return url.startsWith(campaign+'/')||url.startsWith(home+'/')||url.startsWith('blob:')?r.continue():r.abort()
   })
   await page.addInitScript({content:rain})
   await page.addInitScript(()=>{if(window===top)window.name='film-maps'})
   await page.setViewportSize({width:1200,height:1040})
   const c=await page.context().newCDPSession(page)
   await c.send('Emulation.setDeviceMetricsOverride',{width:1200,height:1040,mobile:false,deviceScaleFactor:1})
   await c.detach()
   await page.goto(campaign+'/login')
   await page.evaluate(()=>{localStorage.setItem('token','simulation');localStorage.setItem('theme','dark')})
   await page.clock.setFixedTime(new Date(1815816600000))
   await page.goto(campaign+'/weather?journey=30')
   await page.getByText("Consulter la météo",{exact:true}).click({timeout:10000})
 }
 if(!page.url().startsWith(campaign+'/')||!await page.evaluate(()=>window.name==='film-maps'))throw Error('Wrong tab')
 if(action==='launch'){
    const f=page.frames().find(frame=>frame.url().includes('weather.html'))
    await f.evaluate(()=>document.querySelector('#radar').click())
 }

 // The native Preact timeout is released once the capture has finished.
 if(action==='record') {
   const slider=page.getByLabel('Heure de l’observation')
   await slider.evaluate(el=>{el.value=0;el.dispatchEvent(new Event('input',{bubbles:true}))})
   await page.waitForTimeout(1000)
   await page.evaluate(()=>{
     const later=window.setTimeout.bind(window)
     window.setTimeout=(f,delay,...args)=>{
       if((delay===650||delay===1500)&&typeof f==='function'){
          window.demoNext=()=>f(...args)
          return -2
       }
       return later(f,delay,...args)
     }
   })
   await page.getByRole('button',{name:'Lire',exact:true}).evaluate(b=>b.click())
   const out=[]
   const c=await page.context().newCDPSession(page)
   for(let n=0;n<13;n++) {
     await page.waitForFunction(n=>window.demoNext&&
       +document.querySelector('[aria-label="Heure de l’observation"]').value===n&&
       /^Observation du (?!.*Actualisation)/.test(document.querySelector('p[role=status]').innerText),n,{timeout:4500})
     await page.waitForTimeout(140)
     if(n===12){
       await page.getByRole('button',{name:'Pause',exact:true}).evaluate(b=>b.click())
       await page.waitForTimeout(350)
     }
     const current=await page.locator('p[role=status]').innerText()
     const image=await c.send('Page.captureScreenshot',{format:'jpeg',quality:98,clip:{x:0,y:0,width:1200,height:1040,scale:1.15},captureBeyondViewport:false})
     const data=Buffer.from(image.data,'base64')
     const response=await page.request.post(home+'/radar/'+String(n).padStart(4,'0')+'.jpg',{data,headers:{Origin:home}})
     if(!response.ok())throw Error('Recording blocked')
     out.push(current)
     if(n<12)await page.evaluate(()=>{const next=window.demoNext;window.demoNext=null;next()})
   }
   await c.detach()
   return out
 }
 if(action==='exit'){await page.goto(home+'/');return true}
 return await Promise.all(page.frames().map(async (frame)=>[frame.url(),(await frame.locator('body').innerText()).slice(-400)]))
}
