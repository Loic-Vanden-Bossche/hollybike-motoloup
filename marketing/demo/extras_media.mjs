// Visual receipts are illustrative, unambiguously marked, and generated offline.
import { createCanvas, GlobalFonts } from '@napi-rs/canvas'
import { readFileSync } from 'node:fs'

const brand = JSON.parse(readFileSync('marketing/assets/brand.json', 'utf8'))
if (!GlobalFonts.registerFromPath(brand.font, 'Inter')) throw Error('Police Inter manquante')
const { base, accent, copper, muted } = brand.dark

function ticket({ description, name, date, title, amount, code }) {
  const page = createCanvas(780, 850)
  const c = page.getContext('2d')
  function line(text, x, y, size, color, weight = 500) {
    c.fillStyle = color
    c.font = weight + ' ' + size + 'px Inter'
    c.fillText(text, x, y, page.width - x - 56)
  }
  c.fillStyle = '#f9f8f2'
  c.fillRect(0, 0, page.width, page.height)
  c.fillStyle = base
  c.fillRect(0, 0, page.width, 226)
  line('HollyBike', 56, 88, 52, accent, 800)
  line(code, 510, 86, 23, muted, 700)
  line('CAISSE DU CLUB', 56, 160, 23, muted, 700)
  line(date, 56, 195, 25, '#fff')
  line('SORTIE', 56, 300, 22, '#00695f', 700)
  line(title, 56, 348, 36, base, 700)
  line(name, 56, 439, 32, base)
  line(description, 56, 482, 24, '#4e6160')
  c.strokeStyle = '#88a29c'
  c.setLineDash([6, 8])
  c.lineWidth = 2
  c.beginPath()
  c.moveTo(56, 547)
  c.lineTo(724, 547)
  c.stroke()
  line('Montant total', 56, 630, 29, base, 600)
  const value = (amount / 100).toFixed(2).replace('.', ',') + ' €'
  line(value, 400, 630, 56, '#00695f', 800)
  c.fillStyle = copper
  c.fillRect(56, 712, 8, 76)
  line('SPÉCIMEN', 88, 745, 26, base, 800)
  line('Justificatif fictif, sans valeur comptable', 88, 780, 23, base)
  return page.toBuffer('image/jpeg', 88).toString('base64')
}

const items = JSON.parse(readFileSync(0, 'utf8'))
process.stdout.write(JSON.stringify(items.map(ticket)))
