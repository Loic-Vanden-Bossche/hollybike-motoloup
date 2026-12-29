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
    'telecharger telechargements offline cartes synchronisation',
  ),
  journal(
    'Carnet de route',
    Icons.auto_stories_outlined,
    'mes routes historique statistiques trajets km kilometres cols voyages',
  ),
  garage(
    'Garage et entretien',
    Icons.two_wheeler_rounded,
    'motos revision factures compteur autonomie reservoir carburant consommation vélos deux roues batterie',
  ),
  history(
    'Mes balades privées',
    Icons.lock_outline_rounded,
    'historique trajets solo personnels sur ce telephone vélo portage marche',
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
    return terms
        .split(' ')
        .every((term) => words.any((word) => word.startsWith(term)));
  }
}
