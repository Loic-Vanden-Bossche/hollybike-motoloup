import 'package:hollybike/shared/utils/strings.dart';
import 'package:material_ui/material_ui.dart';

enum SearchDestination {
  identity(
    'Identité du club',
    Icons.shield_outlined,
    'mon association logo identité présentation contact site couleurs personnaliser bannière branding',
  ),
  places(
    'Lieux et bonnes adresses du club',
    Icons.map_outlined,
    'carte lieux spots points interet restaurants pauses panoramas local siège principal localisation rendez-vous parking garage',
  ),
  polls(
    'Sondages du club',
    Icons.how_to_vote_outlined,
    'votes propositions dates choix',
  ),
  filters(
    'Filtres de sorties',
    Icons.tune_rounded,
    'ma sélection personnalisée alertes abonnements club pratiques difficulté',
  ),
  calendar(
    'Mes inscriptions',
    Icons.event_repeat_rounded,
    'agenda synchroniser mon calendrier club abonnement ical',
  ),
  membership(
    'Mon adhésion',
    Icons.card_membership_outlined,
    'renouvellement cotisation adhérer sections club relances',
  ),
  inbox(
    'Notifications',
    Icons.notifications_none_rounded,
    'alertes messages rappels boite reception',
  ),
  solo(
    'Partir rouler',
    Icons.two_wheeler_rounded,
    'balade personnelle solo enregistrement gps prive reprendre vélo VAE VTC VTT gravel cyclotourisme voie verte assistance électrique compteur recharge ravitaillement montée portage',
  ),
  loop(
    'Créer une boucle',
    Icons.loop_rounded,
    'boucles itineraire circuit balade moto aller retour générer tracer parcours',
  ),
  workshop(
    'Rentrer avant',
    Icons.route_outlined,
    'boucles atelier heure de retour durée collections relier des lieux inconnus explorer comparer les créneaux météo',
  ),
  voyage(
    'Préparer les journées',
    Icons.date_range_rounded,
    'voyages solo grand découper répartir une longue trace sur plusieurs jours étapes',
  ),
  intercom(
    'Voix et intercom',
    Icons.headset_mic_outlined,
    'audio casque bluetooth son volume tester guidage gps écran éteint',
  ),
  gpx(
    'Exporter un trajet en GPX',
    Icons.file_download_outlined,
    'fichier telecharger parcours trace historique trajets export',
  ),
  radar(
    'Radar météo',
    Icons.radar_rounded,
    'précipitations pluie neige averses météo carte radar',
  ),
  stations(
    'Stations à proximité',
    Icons.local_gas_station_outlined,
    'essence carburant prix ravitaillement pompe gazole sp95 sp98',
  ),
  downloads(
    'Sorties hors connexion',
    Icons.download_for_offline_outlined,
    'telecharger telechargements offline cartes synchronisation zone de secours couverture recalcul repli rendez-vous code QR mes documents dossiers de voyage billets',
  ),
  journal(
    'Carnet de route',
    Icons.auto_stories_outlined,
    'mes routes historique statistiques trajets km kilometres cols voyages',
  ),
  garage(
    'Garage et entretien',
    Icons.two_wheeler_rounded,
    'mon espace motos revision factures compteur autonomie reservoir carburant consommation vélos mes deux roues batterie',
  ),
  season(
    'Ma saison',
    Icons.calendar_month_outlined,
    'sportive entraînements séances guidées calendrier objectifs intérieur',
  ),
  activities(
    'Importer une activité',
    Icons.file_upload_outlined,
    'activités FIT montre compteur sportif',
  ),
  sensors(
    'Matériel et capteurs',
    Icons.sensors_outlined,
    'associer un capteur vélo bluetooth cardio cadence puissance',
  ),
  parts(
    'Composants',
    Icons.build_outlined,
    'entretien vélo pièces chaîne pneus plaquettes usure',
  ),
  climbs('Mes ascensions', Icons.terrain_outlined, 'montées comparer mes cols'),
  challenges(
    'Défis du club',
    Icons.emoji_events_outlined,
    'coopératifs collectifs objectifs communs',
  ),
  sessions(
    'Séances du club',
    Icons.groups_outlined,
    'collectives entraînement groupe variantes',
  ),
  seasonBook(
    'Récit de saison',
    Icons.auto_stories_outlined,
    'livre photos souvenirs bilan annuel',
  ),
  history(
    'Mes balades privées',
    Icons.lock_outline_rounded,
    'historique trajets solo personnels photos conservées locales sur ce téléphone vélo portage marche',
  ),
  badges(
    'Badges',
    Icons.workspace_premium_outlined,
    'accomplissements recompenses trophees',
  ),
  account(
    'Réglages et comptes',
    Icons.settings_outlined,
    'parametres preferences theme clair sombre deconnexion sessions profil',
  );

  final String label;
  final IconData icon;
  final String keywords;
  const SearchDestination(this.label, this.icon, this.keywords);

  bool matches(String query) {
    final terms = foldSearch(query);
    if (terms.length < 2) return false;
    if (this == SearchDestination.solo &&
        terms.split(' ').any((word) => word.startsWith('import')) &&
        terms.split(' ').contains('gpx')) {
      return true;
    }
    final words = foldSearch('$label $keywords').split(' ');
    // The ordinary loop entry already offers timed loops. Only deep-link
    // when the query identifies a more specific task, e.g. comparing slots.
    if (this == SearchDestination.workshop &&
        SearchDestination.loop.matches(terms)) {
      return false;
    }
    return terms
        .split(' ')
        .every((term) => words.any((word) => word.startsWith(term)));
  }
}
