// Préparation technique des JPEG locaux et déclinaisons du logo officiel.
import { createCanvas, loadImage } from '@napi-rs/canvas'
import { readFileSync, writeFileSync } from 'node:fs'
import { join } from 'node:path'
import sharp from 'sharp'

const dest = process.argv[2]
const data = JSON.parse(readFileSync(0, 'utf8'))
const brand = JSON.parse(readFileSync('marketing/assets/brand.json', 'utf8'))
sharp.concurrency(1)
const path = name => join(dest, name)

const logo = await sharp(brand.logo).trim({ threshold: 1 }).resize(448, 448).png().toBuffer()
writeFileSync(path('jour.png'), logo)
const badge = await loadImage(logo)
const night = createCanvas(480, 480)
const nc = night.getContext('2d')
nc.fillStyle = brand.dark.accent
nc.beginPath()
nc.roundRect(2, 2, 476, 476, 137)
nc.fill()
nc.drawImage(badge, 16, 16)
writeFileSync(path('nuit.png'), night.toBuffer('image/png'))

// Les pièces jointes de la base sont limitées à 192 Kio. Les versions
// des albums et des couvertures conservent leur définition de diffusion.
async function attachment(source) {
  for (const [width, quality] of [[1152, 86], [1080, 81], [960, 77], [864, 74], [800, 70]]) {
    const bytes = await sharp(source).resize({
      width, height: width, fit: 'inside', withoutEnlargement: true,
    }).jpeg({quality, mozjpeg:true}).toBuffer()
    if (bytes.length <= 193000) return bytes
  }
  throw Error('Pièce jointe trop volumineuse')
}

// Les crédits suivent la photo, y compris les pièces jointes de la base.
// Insertion d'un segment XMP sans réencodage des pixels ni coordonnées EXIF.
function withCredits(bytes, source) {
  function escape(value) {
    return value.replaceAll('&','&amp;').replaceAll('<','&lt;').replaceAll('>','&gt;').replaceAll('"','&quot;')
  }
  const xml = '<x:xmpmeta xmlns:x="adobe:ns:meta/"><rdf:RDF xmlns:rdf="http://www.w3.org/1999/02/22-rdf-syntax-ns#">' +
    '<rdf:Description rdf:about="" xmlns:dc="http://purl.org/dc/elements/1.1/" xmlns:cc="http://creativecommons.org/ns#">' +
    '<dc:creator><rdf:Seq><rdf:li>' + escape(source.author) + '</rdf:li></rdf:Seq></dc:creator>' +
    '<dc:title><rdf:Alt><rdf:li xml:lang="x-default">' + escape(source.title) + '</rdf:li></rdf:Alt></dc:title>' +
    '<dc:source>' + escape(source.source) + '</dc:source>' +
    '<dc:rights><rdf:Alt><rdf:li xml:lang="x-default">' + escape(source.license) + ' · Redimensionnement et compression JPEG</rdf:li></rdf:Alt></dc:rights>' +
    '<cc:license rdf:resource="' + escape(source.licenseUrl) + '"/></rdf:Description></rdf:RDF></x:xmpmeta>'
  const block = Buffer.from('http://ns.adobe.com/xap/1.0/\0'+xml)
  const marker = Buffer.from([255,225,0,0])
  marker.writeUInt16BE(block.length+2,2)
  const pos = bytes.readUInt16BE(2)===0xffe0 ? 4+bytes.readUInt16BE(4) : 2
  return Buffer.concat([bytes.subarray(0,pos),marker,block,bytes.subarray(pos)])
}
const sizes = {}
for (const [key, source] of Object.entries(data)) {
  const {width, height, format} = await sharp(source.file).metadata()
  if (format !== 'jpeg' || !width || !height) throw Error('JPEG attendu pour ' + key)
  sizes[key] = [width, height]
  if (!source.license.startsWith('CC0')) {
    writeFileSync(path(key+'.jpg'), withCredits(readFileSync(source.file),source))
  }
  if (key.startsWith('place-')) {
    writeFileSync(path(key+'-small.jpg'), withCredits(await attachment(source.file),source))
  }
}
writeFileSync(path('sizes.json'),JSON.stringify(sizes))
