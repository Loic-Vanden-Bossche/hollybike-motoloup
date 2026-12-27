// Pass this function body to the Chrome MCP Playwright runner in film-maps.
async (page, name, options={}, width=414,height=798, ratio=1) => {
  const origin='http://127.0.0.1:18761'
  if(!page.url().startsWith(origin+'/'))throw Error('Use the isolated film-maps tab')
  const c=await page.context().newCDPSession(page)
  await c.send('Emulation.setDeviceMetricsOverride',{width,height,mobile:false,deviceScaleFactor:1})
  await page.goto(origin+'/'+name+'.html')
  await c.detach()
  return await page.evaluate(async ({name,options,ratio,width,height})=>{
    if(width!==innerWidth||height!==innerHeight)throw Error('Unexpected viewport')
    Object.defineProperty(window,'devicePixelRatio',{value:ratio})
    await studio.setup(name,options)
    return studio.state()
  },{name,options,ratio,width,height})
}
