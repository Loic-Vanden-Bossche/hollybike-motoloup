import assert from 'node:assert/strict'
import { join } from 'node:path'

// Each Playwright session has a new profile. No browser storage or credentials
// from an existing session are read, and no backend responses are mocked.
export async function browserScenario(origin, dir, account) {
  assert.match(origin, /^http:\/\/127\.0\.0\.1:1808[78]$/)
  const session = '-s=hb' + process.pid
  const cli = async (...args) => {
    const command = process.platform === 'win32' ? ['cmd.exe', '/c', 'npx.cmd'] : ['npx']
    const proc = Bun.spawn([...command, '--yes', '--package', '@playwright/cli@0.1.26',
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
  try {
    await cli('open', origin + '/privacy-policy', '--browser=chrome')
    await click(/link "Supprimer mon compte"/)
    assert.match(await cli('snapshot'), /login\?redirect=%2Faccount%2Fdelete/)
    await cli('goto', origin + '/login')
    await fill(/textbox "votre@email.fr"/, 'admin1@hollybike.chbrx.com')
    await fill(/textbox "Votre mot de passe"/, 'test')
    await click(/button "Se connecter"/)
    await click(/button "Continuer: Personnaliser/)
    await click(/button "Continuer: Creer/)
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
      await cli('dialog-accept')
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
    assert.match(await cli('console', 'error'), /Errors: 0/)
    await cli('close')
    await cli('open', origin + '/privacy-policy', '--browser=chrome')
    await click(/link "Supprimer mon compte"/)
    await fill(/textbox "votre@email.fr"/, account.email)
    await fill(/textbox "Votre mot de passe"/, account.password)
    await click(/button "Se connecter"/)
    await click(/checkbox "Je comprends/)
    await fill(/textbox "SUPPRIMER"/, 'SUPPRIMER')
    await click(/button "Supprimer mon compte"/)
    await click(/button "Confirmer la suppression"/)
    await find(/button "Se connecter"/)
    console.log('PASS Chrome: account deletion')
    console.log('PASS Chrome: privacy, sign-in, onboarding, invitation, moderation, events and journeys')
  } finally {
    await cli('close')
  }
}
