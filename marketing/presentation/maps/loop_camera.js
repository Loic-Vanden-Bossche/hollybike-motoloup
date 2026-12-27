// Chrome MCP. compressed = gzip-compressed loop.json encoded in base64.
async (page, campaignLoop, still, compressed) => {
  const home='http://127.0.0.1:18761'
  if (!page.url().startsWith(home+'/')) throw Error('Not in film-maps')
  const c=await page.context().newCDPSession(page)
  await c.send('Emulation.setDeviceMetricsOverride',{width:988,height:756,mobile:false,deviceScaleFactor:1})
  await c.send('Emulation.setLocaleOverride',{locale:'fr-FR'})
  await page.goto(home+'/roadbook.html')
  await c.detach()
  await page.evaluate(async data=>{
    const gz=new Blob([Uint8Array.from(atob(data),c=>c.charCodeAt(0))])
    window.campaignLegs=await new Response(gz.stream().pipeThrough(new DecompressionStream('gzip'))).json()
  },compressed)
  await page.evaluate(campaignLoop, await page.evaluate(()=>window.campaignLegs))
  await page.waitForFunction(()=>map.areTilesLoaded() && document.querySelector('.inspire'))
  await page.evaluate(()=>{
    document.querySelector('.inspire').click()
    Array.from(document.querySelectorAll('#form input,#form select')).forEach((el,i)=>{
      if(i>1 && i<6) {
        el.value=[300,155,45,15][i-2]
        el.dispatchEvent(new Event('change',{bubbles:true}))
      }
    })
  })
  await still(page,'loop-form',1.5)
  await page.evaluate(()=>document.querySelector('#form').requestSubmit())
  await page.waitForFunction(()=>document.querySelector('#form .copper')?.innerText.includes('roadbook'))
  await page.evaluate(()=>document.querySelector('#form .copper').click())
  await page.waitForTimeout(900)
  return still(page,'loop-ready',1.5)
}
