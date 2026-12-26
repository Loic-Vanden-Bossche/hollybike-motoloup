import brand from '../assets/brand.json'
import { check } from './common'
export const { width: W, height: H } = brand.poster
export const fps = 30,
  frames = 840
export const credit = 'Fond de carte · Etalab / IGN 2025'
export const campaign = {
  'fr-FR': [
    [
      'agenda',
      'Vos sorties moto',
      'en club',
      'Agenda du club avec une sortie dans les Bauges, sa distance, les inscrits et les préparatifs du départ.',
    ],
    [
      'boucle',
      'Une boucle',
      'à votre mesure',
      'Mode Boucle et choix de la distance pour une balade personnelle sur des routes sinueuses.',
    ],
    [
      'guidage',
      'Le guidage',
      'sans réseau',
      'Guidage hors connexion avec la prochaine direction, la distance restante et la pause prévue.',
    ],
    [
      'bilan',
      'Chaque virage',
      'à la loupe',
      'Bilan de la traversée des Aravis, répartition des virages et temps de route.',
    ],
    [
      'groupe',
      'Comparez avec',
      'votre groupe',
      'Comparaison des distances, des virages et du dénivelé avec la médiane des autres participants.',
    ],
    [
      'carnet',
      'Votre carnet',
      'de balades',
      'Carnet moto avec les tracés, la distance cumulée, le temps de route et les compagnons de balade.',
    ],
    [
      'atlas',
      'Toutes vos routes',
      'sur une carte',
      'Carte de six trajets en Savoie et en Isère avec accès au détail de chaque balade.',
    ],
    [
      'badges',
      'Des badges',
      'au fil des sorties',
      'Badges privés, progression du niveau et prochains objectifs du carnet moto.',
    ],
  ],
} as const
export const videoText = {
  title: 'HollyBike | De la première boucle au carnet moto',
  description:
    'Préparez vos balades, suivez le tracé hors connexion et retrouvez les virages de chaque sortie dans HollyBike. Captures Android avec des données de démonstration. Contours administratifs 2025, Etalab / IGN, Licence Ouverte 2.0. Natural Earth et Wikidata.',
}
export const featureAlt =
  'Une moto au bord du lac face aux sommets au coucher du soleil, avec le nom HollyBike.'
// Orthographic yaw, in-plane roll, screen centre X, top and width. Units are master pixels.
const cameras = [
  [0, 0, 720, 540, 945],
  [-13, -5, 650, 607, 866],
  [13, 5, 788, 592, 875],
  [0, 0, 720, 570, 1160],
  [-10, -3, 720, -300, 1086],
  [-12, -5, 622, 551, 873],
  [11, 5, 807, 552, 866],
  [0, 0, 720, 528, 1034],
]
export const cuts = [0, 100, 202, 331, 440, 528, 629, 734, frames]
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
    atlas: index === 5 || index === 6,
  }
})
export type Panel = (typeof panels)[number]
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
