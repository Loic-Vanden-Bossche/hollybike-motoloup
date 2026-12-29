import assert from 'node:assert/strict'
import { join } from 'node:path'

// Each Playwright session has a new profile. No browser storage or credentials
// from an existing session are read, and no backend responses are mocked.
export async function browserScenario(origin, dir, account) {
  assert.match(origin, /^http:\/\/127\.0\.0\.1:1808[78]$/)
  const session = '-s=hb' + process.pid
  const cli = async (...args) => {
    const command = process.platform === 'win32' ? ['cmd.exe', '/c', 'npx.cmd'] : ['npx']
    const proc = Bun.spawn([...command, '--yes', '--package', '@playwright/cli@0.1.27',
      'playwright-cli', session, ...args], {cwd: dir, stdout: 'pipe', stderr: 'inherit'})
    const output = await new Response(proc.stdout).text()
    if (await proc.exited || output.includes('### Error')) throw Error('Playwright failed at ' + args[0])
    return output
  }
  const find = async pattern => {
    for (let attempt = 0; attempt < 5; attempt++) {
      await cli('snapshot', '--filename=page.yml')
      const snapshot = await Bun.file(join(dir, 'page.yml')).text()
      const line = snapshot.split('\n').find(line => pattern.test(line))
      const ref = line?.match(/\[ref=([\w-]+)\]/)?.[1]
      if (ref) return ref
      await Bun.sleep(200)
    }
    throw Error('Missing browser control ' + pattern)
  }
  const click = async pattern => cli('click', await find(pattern))
  const fill = async (pattern, text) => cli('fill', await find(pattern), text)
  const check = async (step, code) => {
    try {
      await cli('run-code', code)
    } catch (cause) {
      // Playwright's raw output can contain private fixture data.
      throw Error('Browser check failed at ' + step, {cause})
    }
  }
  const signIn = async (email, password) => {
    await fill(/textbox "E-mail"/, email)
    await fill(/textbox "Mot de passe"/, password)
    await click(/button "Se connecter"/)
  }
  try {
    await cli('open', origin + '/privacy-policy', '--browser=chrome')
    await click(/link "Supprimer mon compte"/)
    assert.match(await cli('snapshot'), /login\?redirect=%2Faccount%2Fdelete/)
    await cli('goto', origin + '/login')
    await signIn('admin1@hollybike.chbrx.com', 'test')
    // The dashboard briefly shows the same button before redirecting to the profile.
    await check('admin profile', "async page => { await page.waitForURL('**/users/*') }")
    await click(/button "Continuer vers l’étape Personnaliser/)
    await check('club studio and embedded tools', `async page => {
      await page.getByRole('button', {name: 'Personnaliser', exact: true}).click()
      const studio = page.frameLocator('iframe[title="Identité du club"]')
      await studio.getByRole('button', {name: 'Présentation', exact: true}).click()
      await studio.locator('#tagline').waitFor()
      await studio.locator('#back').click()
      await page.locator('iframe[title="Identité du club"]').waitFor({state: 'hidden'})
      for (const [tool, script] of Object.entries({
        roadbook: 'roadbook', fuel: 'fuel', rider: 'rider', index: 'motion', weather: 'weather', radar: 'radar'
      })) {
        const response = await page.request.get(new URL('/assets/ride-tools/maps/' + tool + '.html', page.url()).href)
        if (!response.ok() || !(await response.text()).includes('src="' + script + '.js"')) {
          throw Error('Missing tool ' + tool)
        }
      }
    }`)
    await click(/button "Continuer vers l’étape Créer/)
    await click(/button "Créer une invitation"/)
    await fill(/textbox "Nom de l’invitation"/, 'InvitationChrome')
    await fill(/spinbutton "Utilisations max"/, '9')
    await click(/button "Créer"/)
    await find(/cell "InvitationChrome"/)
    await click(/link "Signalements"/)
    await find(/Atteinte à la vie privée/)
    await click(/button "Clôturer"/)
    await find(/Aucun signalement en attente/)
    await click(/link "Mes événements"/)
    await cli('goto', origin + '/events/new')
    await fill(/textbox "Nom"/, 'Sortie Chrome')
    await click(/button "Créer"/)
    await fill(/textbox "Budget/, '45,50')
    await fill(/textbox "Description"/, 'Départ à la gare')
    for (const action of [/button "Enregistrer et publier"/, /button "Annuler la sortie"/, /button "Enregistrer et republier"/]) {
      await click(action)
      await click(/button "Confirmer (la publication|l’annulation)"/)
    }
    await find(/button "Annuler la sortie"/)
    await cli('reload')
    await find(/button "Annuler la sortie"/)
    await cli('snapshot', '--filename=published.yml')
    const published = await Bun.file(join(dir, 'published.yml')).text()
    assert.match(published, /45\.50/)
    assert.match(published, /Départ à la gare/)
    await click(/link "Mes trajets"/)
    await find(/Alpes /)
    await check('journey search and mobile navigation', `async page => {
      await page.setViewportSize({width: 390, height: 720})
      const panel = page.getByRole('region', {name: 'Contenu principal'})
      const search = panel.getByPlaceholder('Rechercher…')
      await search.fill('Alpes')
      await page.waitForFunction(() => document.querySelector('.list-panel[aria-busy=false] a[href*="/journeys/view/"]'))
      const clipped = await panel.evaluate(el => [...el.querySelectorAll('.ui-glass-panel')]
        .some(card => getComputedStyle(card).overflowY === 'hidden' && card.scrollHeight > card.clientHeight + 4))
      if (clipped) throw Error('Journey list is clipped')
      await panel.locator('a[href*="/journeys/view/"]').first().click()
      await page.waitForURL('**/journeys/view/*')
      await page.goBack()
      if (await search.inputValue() !== 'Alpes') throw Error('Search lost on back')
      await page.getByRole('button', {name: 'Menu', exact: true}).click()
      await page.waitForFunction(() => document.activeElement?.getAttribute('aria-label') === 'Fermer le menu')
      await page.keyboard.press('Escape')
      await page.waitForFunction(() => document.activeElement?.getAttribute('aria-controls') === 'navigation')
    }`)
    assert.match(await cli('console', 'error'), /Errors: 0/)
    await cli('close')
    await cli('open', origin + '/privacy-policy', '--browser=chrome')
    await click(/link "Supprimer mon compte"/)
    await signIn(account.email, account.password)
    await find(/checkbox "Je comprends/)
    await cli('goto', origin + '/events')
    await check('member access to the ride agenda', `async page => {
      await page.waitForURL('**/balades')
      await page.getByRole('heading', {name: 'Sorties du club', exact: true}).waitFor()
      await page.getByRole('button', {name: 'Mes inscriptions', exact: true}).waitFor()
      if (await page.locator('a[href="/events"]').count() ||
          await page.getByRole('button', {name: 'Créer un événement', exact: true}).count()) {
        throw Error('Unexpected event administration controls')
      }
    }`)
    await cli('goto', origin + '/account/delete')
    await click(/checkbox "Je comprends/)
    await fill(/textbox "SUPPRIMER"/, 'SUPPRIMER')
    // Both clicks must fit in the five-second confirmation window.
    await check('member account deletion', `async page => {
      await page.getByRole('button', {name: 'Supprimer mon compte', exact: true}).click()
      const [response] = await Promise.all([
        page.waitForResponse(r => r.request().method() === 'DELETE' && new URL(r.url()).pathname === '/api/users/me'),
        page.getByRole('button', {name: 'Confirmer la suppression', exact: true}).click()
      ])
      if (response.status() !== 204) throw Error('Account deletion failed')
    }`)
    await find(/button "Se connecter"/)
    assert.match(await cli('console', 'error'), /Errors: 0/)
    console.log('PASS Chrome: account deletion')
    console.log('PASS Chrome: privacy, sign-in, onboarding, invitation, moderation, events and journeys')
  } finally {
    await cli('close')
  }
}
