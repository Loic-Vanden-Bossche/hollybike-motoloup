import 'package:file_picker/file_picker.dart';
import 'package:hollybike/offline/library.dart';
import 'package:hollybike/shared/widgets/app_toast.dart';
import 'package:hollybike/ui/widgets/modal/glass_confirmation_dialog.dart';
import 'package:material_ui/material_ui.dart';

import 'solo_ride.dart';

Future<void> exportPersonalGpx(
  BuildContext context,
  OfflineLibrary library,
  SoloRide ride,
) async {
  bool available() =>
      context.mounted &&
      !library.closed &&
      ride.saved &&
      library.soloRides.contains(ride) &&
      (library.session == null || library.personalOwner == ride.owner);
  if (!available()) return;
  var times = false;
  final ok = await showGlassConfirmationDialog(
    context: context,
    title: 'Exporter ma balade privée',
    content: StatefulBuilder(
      builder: (_, update) => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(ride.name, style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 10),
          const Text(
            'Le GPX contient le tracé exact, avec le départ, l’arrivée et les altitudes. Seul le fichier choisi sera enregistré. Rien ne sera envoyé au club.',
          ),
          CheckboxListTile(
            contentPadding: EdgeInsets.zero,
            value: times,
            onChanged: (v) => update(() => times = v == true),
            title: const Text('Inclure les dates et heures de passage'),
          ),
        ],
      ),
    ),
    confirmLabel: 'Enregistrer le GPX',
  );
  if (ok != true || !available()) return;
  try {
    final bytes = await ride.gpxBytes(includeTime: times);
    if (!available()) return;
    final path = await FilePicker.saveFile(
      fileName: 'HollyBike-prive.gpx',
      bytes: bytes,
    );
    if (path != null && context.mounted) {
      Toast.showSuccessToast(context, 'GPX enregistré.');
    }
  } catch (_) {
    if (context.mounted && available()) {
      Toast.showErrorToast(
        context,
        'Export impossible. Vérifiez le tracé et le stockage.',
      );
    }
  }
}
