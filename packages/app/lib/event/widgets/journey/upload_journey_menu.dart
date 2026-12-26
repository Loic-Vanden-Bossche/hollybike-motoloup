import 'package:hollybike/ui/widgets/modal/ride_sheet.dart';
import 'package:material_ui/material_ui.dart';

import '../../types/event.dart';

enum NewJourneyType {
  roadbook,
  generator,
  library,
  file,
  userJourney,
  external,
}

enum _Source { create, reuse, fromFile }

Future<NewJourneyType?> showUploadJourneyMenu(
  BuildContext context, {
  bool includeLibrary = true,
  String? eventName,
}) {
  _Source? source;
  return showRideSheet<NewJourneyType>(
    context: context,
    builder: (_) => StatefulBuilder(
      builder: (context, update) {
        void select(_Source? next) => update(() => source = next);
        void choose(NewJourneyType type) => Navigator.pop(context, type);

        return SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              RideSheetHeader(
                title: switch (source) {
                  null => 'Ajouter un parcours',
                  _Source.create => 'Créer un parcours',
                  _Source.reuse => 'Réutiliser un parcours',
                  _Source.fromFile => 'Importer un parcours',
                },
                subtitle: eventName,
                icon: Icons.route_rounded,
              ),
              if (source == null) ...[
                RideSheetOption(
                  title: 'Créer',
                  subtitle: 'Tracer le roadbook ou générer un itinéraire',
                  icon: Icons.edit_road_rounded,
                  onTap: () => select(_Source.create),
                ),
                RideSheetOption(
                  title: 'Réutiliser',
                  subtitle: includeLibrary
                      ? 'Bibliothèque ou trajet enregistré'
                      : 'Trajet enregistré',
                  icon: Icons.history_rounded,
                  onTap: () => includeLibrary
                      ? select(_Source.reuse)
                      : choose(NewJourneyType.userJourney),
                ),
                RideSheetOption(
                  title: 'Importer',
                  subtitle: 'Fichier GPX, GeoJSON ou outil externe',
                  icon: Icons.file_upload_outlined,
                  onTap: () => select(_Source.fromFile),
                ),
              ],
              if (source == _Source.create) ...[
                RideSheetOption(
                  title: 'Créer un roadbook',
                  subtitle: 'Placer les étapes sur la carte',
                  icon: Icons.add_location_alt_outlined,
                  onTap: () => choose(NewJourneyType.roadbook),
                ),
                RideSheetOption(
                  title: 'Générer un parcours',
                  icon: Icons.auto_awesome_outlined,
                  onTap: () => choose(NewJourneyType.generator),
                ),
              ],
              if (source == _Source.reuse) ...[
                if (includeLibrary)
                  RideSheetOption(
                    title: 'Bibliothèque de parcours',
                    icon: Icons.collections_bookmark_outlined,
                    onTap: () => choose(NewJourneyType.library),
                  ),
                RideSheetOption(
                  title: 'Mes trajets enregistrés',
                  icon: Icons.two_wheeler_rounded,
                  onTap: () => choose(NewJourneyType.userJourney),
                ),
              ],
              if (source == _Source.fromFile) ...[
                RideSheetOption(
                  title: 'Fichier GPX ou GeoJSON',
                  subtitle: 'Vérifier le tracé avant l’envoi',
                  icon: Icons.folder_open_rounded,
                  onTap: () => choose(NewJourneyType.file),
                ),
                RideSheetOption(
                  title: 'Depuis un outil externe',
                  icon: Icons.open_in_new_rounded,
                  onTap: () => choose(NewJourneyType.external),
                ),
              ],
              if (source != null)
                TextButton.icon(
                  onPressed: () => select(null),
                  icon: const Icon(Icons.arrow_back_rounded),
                  label: const Text('Changer de source'),
                ),
            ],
          ),
        );
      },
    ),
  );
}

class UploadJourneyMenu extends StatelessWidget {
  final Event event;
  final bool includeLibrary;
  final Widget child;
  final void Function(NewJourneyType)? onSelection;

  const UploadJourneyMenu({
    super.key,
    required this.event,
    required this.child,
    this.onSelection,
    this.includeLibrary = true,
  });

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        child,
        Positioned.fill(
          child: Material(
            color: Colors.transparent,
            child: Semantics(
              button: true,
              label: 'Ajouter un parcours',
              child: InkWell(
                onTap: () async {
                  final value = await showUploadJourneyMenu(
                    context,
                    includeLibrary: includeLibrary,
                    eventName: event.name,
                  );
                  if (value != null && context.mounted) {
                    onSelection?.call(value);
                  }
                },
              ),
            ),
          ),
        ),
      ],
    );
  }
}
