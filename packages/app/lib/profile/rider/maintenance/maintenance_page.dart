import 'package:hollybike/season/season.dart';
import 'package:file_picker/file_picker.dart';
import 'package:hollybike/event/trip/trip.dart' show tripDate;
import 'package:hollybike/event/types/event_summary.dart' show formatEventMoney;
import 'package:hollybike/theme/holly_theme.dart';
import 'package:hollybike/ui/widgets/content_motion.dart';
import 'package:hollybike/ui/widgets/unsaved_changes.dart';
import 'package:material_ui/material_ui.dart';

import '../logbook.dart';
import 'maintenance.dart';
import 'live_mileage.dart';
import 'service_editor.dart';

Future<void> openMaintenance(
  BuildContext context,
  MaintenanceSource source,
  int bike,
) => Navigator.push<void>(
  context,
  MaterialPageRoute(
    builder: (_) => MaintenancePage(source: source, bike: bike),
  ),
);

class MaintenancePage extends StatefulWidget {
  final MaintenanceSource source;
  final int bike;
  const MaintenancePage({super.key, required this.source, required this.bike});
  @override
  State<MaintenancePage> createState() => _MaintenancePageState();
}

class _MaintenancePageState extends State<MaintenancePage> with LiveMileage {
  MaintenanceBook? _book;
  MaintenanceBook? get book => updatedMileage(_book);
  set book(MaintenanceBook? value) => _book = value;
  bool busy = false;
  String? error;

  @override
  void initState() {
    super.initState();
    watchMileage(widget.source);
    _load();
  }

  Future<void> _load([RiderJson? change]) async {
    if (busy) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final result = await widget.source.maintenance(
        widget.bike,
        change == null ? null : {'revision': book!.revision, ...change},
      );
      if (result == null) throw StateError('Moto introuvable');
      if (mounted) setState(() => book = result);
    } catch (e) {
      if (mounted) {
        setState(
          () => error = change == null
              ? 'Carnet indisponible. Vérifiez votre connexion.'
              : maintenanceError(e),
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> _counter() async {
    final updated = await showDialog<MaintenanceBook>(
      context: context,
      builder: (_) => _ReadingDialog(book: book!, source: widget.source),
    );
    if (mounted && updated != null) {
      setState(() {
        book = updated;
        error = null;
      });
    }
  }

  Future<void> _edit(bool done, [ServiceEntry? item]) async {
    final result = await Navigator.push<MaintenanceBook>(
      context,
      MaterialPageRoute(
        builder: (_) => ServiceEditor(
          source: widget.source,
          book: book!,
          done: done,
          entry: item,
        ),
      ),
    );
    if (mounted && result != null) {
      setState(() {
        book = result;
        error = null;
      });
    }
  }

  Future<void> _delete(ServiceEntry item) async {
    final remove = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: Text('Supprimer « ${item.kind.label} » ?'),
        content: Text(
          item.invoice == null
              ? item.limits
              : 'La facture sera également supprimée.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog),
            child: const Text('Annuler'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialog, true),
            child: Text(
              'Supprimer',
              style: TextStyle(color: Theme.of(dialog).colorScheme.error),
            ),
          ),
        ],
      ),
    );
    if (mounted && remove == true) {
      await _load({'action': 'delete', 'id': item.id});
    }
  }

  Future<void> _download(ServiceEntry item) async {
    if (busy) return;
    setState(() => busy = true);
    try {
      final bytes = await widget.source.invoice(
        widget.bike,
        item.id,
        item.invoice!,
      );
      if (!mounted) return;
      final path = await FilePicker.saveFile(
        fileName: 'facture-${item.date}-${item.id}.${item.invoice}',
        mimeType: item.invoice == 'pdf' ? 'application/pdf' : 'image/jpeg',
        bytes: bytes,
      );
      if (mounted && path != null) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('Facture enregistrée')));
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Impossible d’enregistrer la facture. Actualisez le carnet et réessayez.',
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final now = DateTime.now();
    final data = book;
    final pending = data?.reminders(now) ?? [];
    final history = data?.history ?? [];
    final items = <Widget>[
      if (error != null) ...[
        Text(error!, style: TextStyle(color: c.error)),
        TextButton(onPressed: _load, child: const Text('Réessayer')),
      ],
      if (data != null) ...[
        if (estimateNotice case final text?) Text(text),
        _Mileage(book: data, correct: _counter),
        Wrap(
          spacing: 8,
          children: [
            TextButton.icon(
              icon: const Icon(Icons.build_outlined),
              label: const Text('Composants'),
              onPressed: () => openSeason(
                context,
                tab: 'Composants',
                bike: 'm:${widget.bike}',
              ),
            ),
            TextButton.icon(
              icon: const Icon(Icons.bolt),
              label: const Text('Consommation'),
              onPressed: () => openSeason(
                context,
                tab: 'Consommation',
                bike: 'm:${widget.bike}',
              ),
            ),
          ],
        ),
        _Section(
          title: 'Échéances',
          action: 'Planifier',
          onTap: () => _edit(false),
        ),
        if (pending.isEmpty)
          const Text(
            'Planifiez un rappel par date ou kilométrage pour être averti avant le départ.',
          ),
        for (final item in pending) _row(item, now, data.meters),
        _Section(
          title: 'Historique',
          action: 'Ajouter',
          onTap: () => _edit(true),
        ),
        if (history.isEmpty)
          const Text(
            'Ajoutez un entretien réalisé et sa facture pour les retrouver ici.',
          ),
        for (final item in history) _row(item, now, data.meters),
      ],
    ];
    return Scaffold(
      appBar: AppBar(
        title: const Text('Entretien'),
        actions: [
          IconButton(
            onPressed: busy ? null : _load,
            icon: const Icon(Icons.refresh),
            tooltip: 'Actualiser le carnet',
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            SizedBox(
              height: 4,
              child: busy ? const LinearProgressIndicator() : null,
            ),
            Expanded(
              child: AbsorbPointer(
                absorbing: busy,
                child: ContentReveal(
                  ready: data != null || error != null,
                  child: ListView.separated(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 36),
                    itemBuilder: (_, i) => items[i],
                    separatorBuilder: (_, _) => const SizedBox(height: 10),
                    itemCount: items.length,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _row(ServiceEntry item, DateTime now, int meters) {
    final theme = Theme.of(context), c = theme.colorScheme;
    final reached = item.due(meters, tripDate(now));
    final color = reached
        ? c.copper
        : item.done
        ? c.onPrimaryContainer
        : c.secondary;
    final icon = switch (item.kind) {
      ServiceKind.oil => Icons.oil_barrel_outlined,
      ServiceKind.tires => Icons.tire_repair,
      ServiceKind.brakes => Icons.motion_photos_off_outlined,
      ServiceKind.chain => Icons.link,
      ServiceKind.service => Icons.build_outlined,
      ServiceKind.inspection => Icons.fact_check_outlined,
      ServiceKind.insurance => Icons.shield_outlined,
    };
    return Material(
      key: ValueKey(item.id),
      color: c.primaryContainer,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(
          color: reached
              ? color.withValues(alpha: .56)
              : c.outlineVariant.withValues(alpha: .38),
        ),
      ),
      child: InkWell(
        onTap: () => _edit(item.done, item),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 10, 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  CircleAvatar(
                    backgroundColor: color.withValues(alpha: .12),
                    foregroundColor: color,
                    child: Icon(icon, size: 22, color: color),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      spacing: 4,
                      children: [
                        Text(
                          item.kind.label,
                          style: theme.textTheme.titleSmall,
                        ),
                        Text(
                          item.limits,
                          style: TextStyle(
                            fontSize: 13,
                            color: c.onPrimaryContainer,
                          ),
                        ),
                      ],
                    ),
                  ),
                  PopupMenuButton<String>(
                    tooltip: 'Gérer · ${item.kind.label}',
                    onSelected: (choice) => choice == 'edit'
                        ? _edit(item.done, item)
                        : _delete(item),
                    itemBuilder: (_) => const [
                      PopupMenuItem(value: 'edit', child: Text('Modifier')),
                      PopupMenuItem(value: 'delete', child: Text('Supprimer')),
                    ],
                  ),
                ],
              ),
              if (item.note.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 8, right: 6),
                  child: Text(item.note),
                ),
              if (item.done && item.invoice == null && item.cents == null)
                const SizedBox(height: 4)
              else
                Padding(
                  padding: const EdgeInsets.only(top: 6, right: 4),
                  child: Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 6,
                    children: [
                      if (!item.done) ...[
                        Text(
                          item.countdown(meters, now),
                          style: theme.textTheme.titleSmall?.copyWith(
                            color: color,
                          ),
                        ),
                        TextButton.icon(
                          onPressed: () => _edit(true, item),
                          icon: const Icon(
                            Icons.check_circle_outline,
                            size: 18,
                          ),
                          label: const Text('Valider'),
                        ),
                      ],
                      if (item.cents != null)
                        Text(
                          formatEventMoney(item.cents!),
                          style: theme.textTheme.titleSmall,
                        ),
                      if (item.invoice != null)
                        TextButton.icon(
                          onPressed: () => _download(item),
                          icon: const Icon(Icons.download_outlined, size: 18),
                          label: Text('Facture ${item.invoice!.toUpperCase()}'),
                        ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Section extends StatelessWidget {
  final String title, action;
  final VoidCallback onTap;
  const _Section({
    required this.title,
    required this.action,
    required this.onTap,
  });
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 6),
    child: Wrap(
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Text(title, style: Theme.of(context).textTheme.titleMedium),
        TextButton.icon(
          onPressed: onTap,
          icon: const Icon(Icons.add, size: 20),
          label: Text(action),
        ),
      ],
    ),
  );
}

class _Mileage extends StatelessWidget {
  final MaintenanceBook book;
  final VoidCallback correct;
  const _Mileage({required this.book, required this.correct});
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context), c = theme.colorScheme;
    final unset = book.reading == null;
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: c.secondary.withValues(alpha: .32)),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [c.secondaryContainer, c.primaryContainer],
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 10,
        children: [
          Row(
            children: [
              Icon(Icons.two_wheeler_rounded, color: c.secondary),
              const SizedBox(width: 10),
              Expanded(
                child: Text(book.name, style: theme.textTheme.titleMedium),
              ),
            ],
          ),
          Text(
            unset ? 'Enregistrés dans HollyBike' : 'Compteur estimé',
            style: theme.textTheme.titleSmall?.copyWith(
              color: c.onPrimaryContainer,
            ),
          ),
          AnimatedSwitcher(
            duration: Duration(
              milliseconds: MediaQuery.disableAnimationsOf(context) ? 0 : 280,
            ),
            child: Align(
              alignment: Alignment.centerLeft,
              key: ValueKey(book.meters),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  kilometers(book.meters),
                  maxLines: 1,
                  style: theme.textTheme.titleLarge?.copyWith(
                    color: c.secondary,
                  ),
                ),
              ),
            ),
          ),
          Text(
            unset
                ? 'Indiquez le compteur réel pour affiner les rappels kilométriques.'
                : '${kilometers(book.reading! * 1000)} le ${serviceDate(tripDate(book.measured!))}  +  ${kilometers(book.recorded)} de trajets',
            style: TextStyle(
              fontSize: 13,
              color: c.onPrimaryContainer,
              height: 1.4,
            ),
          ),
          OutlinedButton.icon(
            onPressed: correct,
            icon: const Icon(Icons.speed),
            label: Text(
              unset ? 'Renseigner le compteur' : 'Corriger le compteur',
            ),
          ),
        ],
      ),
    );
  }
}

class _ReadingDialog extends StatefulWidget {
  final MaintenanceBook book;
  final MaintenanceSource source;
  const _ReadingDialog({required this.book, required this.source});
  @override
  State<_ReadingDialog> createState() => _ReadingDialogState();
}

class _ReadingDialogState extends State<_ReadingDialog> {
  final controller = TextEditingController();
  bool busy = false;
  String? error;

  Future<void> _save() async {
    final reading = int.tryParse(controller.text);
    if (reading == null || busy) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final result = await widget.source.maintenance(widget.book.bike, {
        'revision': widget.book.revision,
        'action': 'counter',
        'reading': reading,
      });
      if (result == null) throw StateError('Moto introuvable');
      if (mounted) Navigator.pop(context, result);
    } catch (e) {
      if (mounted) {
        setState(() {
          busy = false;
          error = maintenanceError(e);
        });
      }
    }
  }

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => UnsavedChanges(
    isDirty: () => controller.text.isNotEmpty,
    busy: busy,
    onSave: _save,
    child: AlertDialog(
      scrollable: true,
      title: const Text('Relevé du compteur'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(widget.book.name, style: Theme.of(context).textTheme.titleSmall),
          const SizedBox(height: 12),
          const Text(
            'Saisissez le kilométrage affiché aujourd’hui. Seuls les nouveaux trajets de cette moto s’y ajouteront, balades privées comprises.',
          ),
          const SizedBox(height: 18),
          AbsorbPointer(
            absorbing: busy,
            child: KilometerInput(
              controller: controller,
              label: 'Compteur réel',
            ),
          ),
          if (error != null)
            Semantics(
              liveRegion: true,
              child: Text(
                error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: busy ? null : () => Navigator.maybePop(context),
          child: const Text('Annuler'),
        ),
        ValueListenableBuilder(
          valueListenable: controller,
          builder: (_, value, _) => TextButton(
            onPressed: busy || value.text.isEmpty ? null : _save,
            child: Text(busy ? 'Enregistrement…' : 'Confirmer'),
          ),
        ),
      ],
    ),
  );
}
