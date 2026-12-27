// Chrome MCP. Supply one exact frame from extra.json and the two camera helpers.
// Install rain.js in the isolated context via addInitScript before the radar shot.
async (page, direct, still, key, frame) => {
  const cue = key === 'radar' ? 'travaux' : key === 'explore' ? 'depart' : key
  await page.evaluate(() => localStorage.removeItem('hollybike.ride.eco'))
  await direct(page, 'guide', {frame}, 414, 798, 1.5)
  await page.waitForFunction(() => ready && guideMap.areTilesLoaded(), undefined, {timeout: 30000})
  const result = await still(page, 'extra-' + cue, 2)
  if (key === 'radar') {
    await page.evaluate(() => syncDriveRadar({time: 1815822600, path:'/v2/radar/fixture-9'}))
    await page.waitForFunction(() => /^Radar \d/.test(document.querySelector('#radarStatus').innerText))
    return still(page, 'extra-radar', 2)
  }
  if (key === 'explore') {
    await page.mouse.move(232,357)
    await page.mouse.down()
    await page.mouse.move(261,552,{steps:10})
    await page.mouse.up()
    await page.waitForTimeout(540)
    await page.waitForFunction(() => !following && guideMap.areTilesLoaded(), undefined, {timeout:5000})
    const a=await still(page, 'extra-explore', 2)
    await page.locator('#guideFollow').evaluate(el=>el.click())
    await page.waitForTimeout(490)
    const b=await still(page, 'extra-recenter', 2)
    if (JSON.stringify(result.pose)!==JSON.stringify(b.pose) || !await page.evaluate(()=>following))
      throw Error('Follow mode was not restored')
    return [result.pose, a.pose, b.pose]
  }
  return result
}
