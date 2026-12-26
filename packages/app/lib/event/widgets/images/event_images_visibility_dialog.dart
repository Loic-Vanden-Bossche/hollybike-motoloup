/*
  Hollybike Mobile Flutter application
  Made by enzoSoa (Enzo SOARES) and Loïc Vanden Bossche
*/
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:hollybike/image/widgets/image_picker/image_picker_modal.dart';
import 'package:hollybike/image/widgets/photo_sheet_header.dart';
import 'package:hollybike/ui/widgets/modal/ride_sheet.dart';
import 'package:material_ui/material_ui.dart';

import '../../bloc/event_images_bloc/event_my_images_bloc.dart';

String photoAudienceLabel(bool isPublic) =>
    isPublic ? 'Tout le club' : 'Inscrits uniquement';

class PhotoAudienceChoices extends StatelessWidget {
  const PhotoAudienceChoices({
    super.key,
    required this.isPublic,
    required this.onChanged,
  });

  final bool isPublic;
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final choice in [true, false])
          RideSheetOption(
            title: photoAudienceLabel(choice),
            icon: choice ? Icons.groups_outlined : Icons.group_outlined,
            selected: choice == isPublic,
            trailing: Icon(
              choice == isPublic
                  ? Icons.check_circle_rounded
                  : Icons.radio_button_unchecked_rounded,
              color: choice == isPublic
                  ? scheme.secondary
                  : scheme.onPrimaryContainer,
              size: 22,
            ),
            onTap: onChanged == null ? null : () => onChanged!(choice),
          ),
        Text(
          'Ce choix concerne toutes vos photos de cette sortie, même celles déjà importées. Les inscrits les retrouvent aussi dans le film souvenir.',
          style: theme.textTheme.bodySmall?.copyWith(
            color: scheme.onPrimaryContainer,
          ),
        ),
      ],
    );
  }
}

Future<void> showEventImagesVisibilityDialog(
  BuildContext context, {
  required bool isImagesPublic,
  required int eventId,
}) {
  final bloc = context.read<EventMyImagesBloc>();
  return showPhotoSheet<void>(
    context,
    builder: (_) => EventImagesVisibilityDialog(
      isImagesPublic: isImagesPublic,
      onSave: (value) async {
        if (bloc.eventId != eventId) throw StateError('Sortie indisponible');
        await bloc.saveVisibility(value);
      },
    ),
  );
}

class EventImagesVisibilityDialog extends StatefulWidget {
  const EventImagesVisibilityDialog({
    super.key,
    required this.isImagesPublic,
    required this.onSave,
  });

  final bool isImagesPublic;
  final Future<void> Function(bool) onSave;

  @override
  State<EventImagesVisibilityDialog> createState() =>
      _EventImagesVisibilityDialogState();
}

class _EventImagesVisibilityDialogState
    extends State<EventImagesVisibilityDialog> {
  late bool _isPublic = widget.isImagesPublic;
  bool _saving = false;
  bool _failed = false;

  Future<void> _save() async {
    if (_saving) return;
    setState(() => _saving = true);
    try {
      await widget.onSave(_isPublic);
    } catch (_) {
      if (mounted) {
        setState(() {
          _failed = true;
          _saving = false;
        });
      }
      return;
    }
    if (!mounted) return;
    final sheet = ModalRoute.of(context);
    if (sheet != null && sheet.isActive) {
      if (sheet.isCurrent) {
        Navigator.of(context).pop();
      } else {
        Navigator.of(context).removeRoute(sheet);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return PopScope(
      canPop: !_saving,
      child: Material(
        color: scheme.primaryContainer,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(30)),
        clipBehavior: Clip.antiAlias,
        child: SafeArea(
          top: false,
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                PhotoSheetHeader(
                  title: 'Visibilité des photos',
                  showHandle: false,
                  onClose: _saving ? null : () => Navigator.maybePop(context),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    spacing: 16,
                    children: [
                      PhotoAudienceChoices(
                        isPublic: _isPublic,
                        onChanged: _saving
                            ? null
                            : (value) => setState(() => _isPublic = value),
                      ),
                      if (_failed && !_saving)
                        Semantics(
                          liveRegion: true,
                          child: Text(
                            'Visibilité non confirmée. Réessayez.',
                            style: TextStyle(color: scheme.error),
                          ),
                        ),
                      FilledButton(
                        onPressed:
                            _saving ||
                                (!_failed && _isPublic == widget.isImagesPublic)
                            ? null
                            : _save,
                        child: Text(
                          _saving ? 'Enregistrement…' : 'Enregistrer',
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
