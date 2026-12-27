import brand from '../assets/brand.json'
import { check } from './common'
export const { width: W, height: H } = brand.poster
export const fps = 30,
  frames = 900
export const credit = 'OpenFreeMap · © OpenMapTiles · © OpenStreetMap · ODbL · OSRM · Mapzen'
export const photos = 'Robbie Shade et Sjaak Kempe · CC BY 2.0   /   MOSSOT · CC BY 3.0'
export const campaign = {
  'fr-FR': [
    [
      'immersion',
      'Revivez la route',
      'en 3D',
      'Relecture en panorama 3D avec les positions du groupe sur la montée du Galibier.',
    ],
    [
      'agenda',
      'Les sorties',
      'de votre club',
      'Trois sorties de juillet avec photos, inscriptions, distances et participants dans l’agenda.',
    ],
    [
      'roadbook',
      'Chaque étape',
      'du roadbook',
      'Carte du Bourg-d’Oisans à Valloire, horaires, pauses et export GPX pour les six points du parcours.',
    ],
    [
      'meteo',
      'La météo',
      'au fil des cols',
      'Prévision au col du Lautaret à l’heure de passage et créneaux de départ à comparer.',
    ],
    [
      'guidage',
      'Le guidage',
      'virage par virage',
      'Guidage en mode sombre vers la route du Galibier, météo sur le trajet et information trafic.',
    ],
    [
      'groupe',
      'Votre groupe',
      'sur la carte',
      'Mode Ride avec les positions partagées de cinq compagnons, prochaine pause et ravitaillement.',
    ],
    [
      'souvenirs',
      'Vos photos',
      'au bon endroit',
      'Souvenirs géolocalisés près du Galibier et compagnons de route en immersion 3D.',
    ],
    [
      'bilan',
      '56 virages,',
      '22 épingles',
      'Bilan de la traversée de 65,1 km avec les virages, la portion la plus sinueuse et le temps de route.',
    ],
  ],
} as const
export const videoText = {
  title: 'HollyBike | À moto sur la route du Galibier',
  description: [
    'Du Bourg-d’Oisans à Valloire, préparez la sortie du club, consultez la météo et suivez le guidage. Revivez la traversée de Valloire en 3D et retrouvez vos photos et vos compagnons sur la carte.',
    'Captures Android. Guidage GPS et relecture en accéléré. Sorties, participants, positions, horaires, trafic et prévisions simulés pour la démonstration.',
    'Carte et tracé © contributeurs OpenStreetMap (ODbL) https://www.openstreetmap.org/copyright • OSRM https://project-osrm.org • OpenFreeMap © OpenMapTiles https://openfreemap.org • relief Mapzen https://github.com/tilezen/joerd/blob/master/docs/attribution.md',
    'Portraits de motards casqués, recadrés à partir de photographies sous CC0 via PxHere.',
    'Photos recadrées et redimensionnées, fonds assombris, via Wikimedia Commons.',
    'La Meije, The French Alps, Thomas Jarrand (CC0) https://commons.wikimedia.org/wiki/File:The_French_Alps_(Unsplash).jpg',
    'Robbie Shade https://commons.wikimedia.org/wiki/File:Col_du_Galibier,_France_(7956727872).jpg',
    'Sjaak Kempe https://commons.wikimedia.org/wiki/File:20190625_10_Col_du_Galibier_(48127375947).jpg',
    'Ces deux photos sont sous licence https://creativecommons.org/licenses/by/2.0/',
    'MOSSOT https://commons.wikimedia.org/wiki/File:La_Grave_-531.jpg sous licence https://creativecommons.org/licenses/by/3.0/',
  ].join('\n'),
}
export const featureAlt =
  'La route en lacets du Galibier sur les flancs de la montagne, avec la signature HollyBike.'
const cameras = [
  [0, 0, 720, 493, 961],
  [-11, -3.5, 649, 489, 946],
  [11, 3.5, 791, 489, 946],
  [0, 0, 720, 442, 991],
  [-5, -1.7, 722, 442, 987],
  [-10, -3.4, 642, 473, 949],
  [10, 3.4, 798, 473, 949],
  [0, 0, 720, 446, 989],
]
export const cuts = [0, 105, 153, 243, 306, 504, 630, 840, frames]
export const panels = campaign['fr-FR'].map(([id, line1, line2, alt], index) => {
  const [yaw, roll, x, top, width] = cameras[index]
  return {
    id,
    index,
    file: String(index + 1).padStart(2, '0') + '-' + id + '.png',
    lines: [line1, line2],
    alt,
    left: index * W,
    yaw,
    roll,
    x,
    top,
    width,
    start: cuts[index],
    end: cuts[index + 1],
  }
})
export type Panel = (typeof panels)[number]
// The third poster remains a roadbook. Its trailer slot is a moving
// street-level replay, recorded separately from the itinerary flyover.
export const trailer = panels.map((p) =>
  p.id === 'roadbook' ? { ...p, id: 'rues', lines: ['Valloire', 'en 3D'] } : p,
)
export type TrailerShot = (typeof trailer)[number]
export const takeFile = (id: string) =>
  (id === 'rues' || id === 'profil' ? 'details/' : '') + id + '.mp4'
export function contract() {
  check(
    brand.version === 1 &&
      brand.family === 'Inter' &&
      brand.dark.accent === '#55e1c3' &&
      brand.dark.copper === '#ff9456' &&
      brand.light.base === '#eff5f4',
    'Revoir la DA Virage',
  )
  check(
    panels.length === 8 && new Set(panels.map((p) => p.id)).size === 8 && W === 1440 && H === 2560,
    'Série invalide',
  )
  for (const p of panels) {
    check(
      p.alt.length <= 140 && p.alt.length > 12 && p.lines.every((l) => l.trim().length > 0),
      'Texte manquant ' + p.id,
    )
    check(p.end > p.start && p.left === p.index * W && p.width >= W * 0.58, 'Composition invalide')
  }
}
