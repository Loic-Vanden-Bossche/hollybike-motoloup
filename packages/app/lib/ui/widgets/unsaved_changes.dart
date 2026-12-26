import 'package:material_ui/material_ui.dart';

import 'modal/ride_sheet.dart';

enum _Choice { save, discard }

/// Read the live form at exit, including text changes that did not rebuild the
/// page. Successful submissions own their pop and any typed route result.
class UnsavedChanges extends StatefulWidget {
  const UnsavedChanges({
    super.key,
    required this.isDirty,
    required this.busy,
    required this.onSave,
    required this.child,
    this.onLeave,
  });

  final bool Function() isDirty;
  final bool busy;
  final Future<void> Function() onSave;
  final Widget child;
  final VoidCallback? onLeave;

  @override
  State<UnsavedChanges> createState() => _UnsavedChangesState();
}

class _UnsavedChangesState extends State<UnsavedChanges> {
  bool _resolving = false;

  Future<void> _exit() async {
    if (_resolving || widget.busy || ModalRoute.isCurrentOf(context) != true) {
      return;
    }
    _resolving = true;
    try {
      if (widget.isDirty()) {
        FocusScope.of(context).unfocus();
        final choice = await showRideSheet<_Choice>(
          context: context,
          builder: (sheet) => SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 8,
              children: [
                const RideSheetHeader(
                  title: 'Enregistrer les modifications ?',
                  subtitle: 'Si vous abandonnez, votre saisie sera perdue.',
                  icon: Icons.edit_note_rounded,
                ),
                FilledButton.icon(
                  onPressed: () => Navigator.pop(sheet, _Choice.save),
                  icon: const Icon(Icons.save_outlined),
                  label: const Text('Enregistrer', textAlign: TextAlign.center),
                ),
                OutlinedButton(
                  onPressed: () => Navigator.pop(sheet),
                  child: const Text(
                    'Continuer la saisie',
                    textAlign: TextAlign.center,
                  ),
                ),
                TextButton(
                  style: TextButton.styleFrom(
                    foregroundColor: Theme.of(sheet).colorScheme.error,
                  ),
                  onPressed: () => Navigator.pop(sheet, _Choice.discard),
                  child: const Text('Abandonner', textAlign: TextAlign.center),
                ),
              ],
            ),
          ),
        );
        if (!mounted ||
            choice == null ||
            widget.busy ||
            ModalRoute.isCurrentOf(context) != true) {
          return;
        }
        if (choice == _Choice.save) {
          await widget.onSave();
          return;
        }
      }
      final leave = widget.onLeave;
      if (leave != null) {
        leave();
      } else {
        Navigator.of(context).pop();
      }
    } finally {
      _resolving = false;
    }
  }

  @override
  Widget build(BuildContext context) => PopScope<Object?>(
    canPop: false,
    onPopInvokedWithResult: (didPop, _) {
      if (!didPop) _exit();
    },
    child: widget.child,
  );
}
