import 'package:hollybike/season/season.dart';

import 'dart:convert';
import 'dart:typed_data';

import 'package:hollybike/event/home/departure_weather.dart';
import 'package:hollybike/event/home/home_landscape.dart';
import 'package:hollybike/fuel/fuel_repository.dart';
import 'package:hollybike/image/utils/upload_jpeg.dart';
import 'package:hollybike/image/widgets/image_picker/image_picker_modal.dart';
import 'package:hollybike/theme/holly_theme.dart';
import 'package:hollybike/ui/widgets/inputs/ride_choice_field.dart';
import 'package:hollybike/ui/widgets/modal/glass_confirmation_dialog.dart';
import 'package:flutter/foundation.dart' show listEquals;
import 'package:hollybike/ui/widgets/unsaved_changes.dart';
import 'package:hollybike/ui/widgets/menu/glass_popup_menu.dart';
import 'package:material_ui/material_ui.dart';
import 'package:hollybike/cycling/cycle_picker.dart';

import 'rider_service.dart';

import 'logbook.dart';
import 'maintenance/maintenance.dart';
import 'maintenance/maintenance_page.dart';

typedef SaveRide = Future<bool> Function(RiderJson);

class Garage extends StatelessWidget {
  final Logbook book;
  final SaveRide save;
  final MaintenanceSource source;
  final Future<void> Function()? refresh;
  const Garage({
    super.key,
    required this.book,
    required this.save,
    required this.source,
    this.refresh,
  });

  Future<void> _maintenance(BuildContext context, Bike bike) async {
    await openMaintenance(context, source, bike.id);
    if (context.mounted) await refresh?.call();
  }

  Future<void> _edit(BuildContext context, [Bike? bike]) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => BikeEditor(bike: bike, save: save),
      ),
    );
  }

  Future<void> _remove(
    BuildContext context,
    Bike bike, {
    required bool archive,
  }) async {
    final confirmed = await showGlassConfirmationDialog(
      context: context,
      title: archive ? 'Archiver ${bike.title} ?' : 'Supprimer ${bike.title} ?',
      message: archive
          ? [
              if (bike.active)
                'Vos prochains trajets seront enregistrés sans moto active.',
              'Les trajets, la photo, les entretiens et les factures restent dans le carnet. Vous pourrez restaurer cette moto à tout moment.',
            ].join(' ')
          : 'Sa photo, son carnet d’entretien et ses factures seront définitivement supprimés. Les trajets resteront sans moto associée. Pour conserver ces données, choisissez plutôt « Archiver la moto ».',
      confirmLabel: archive ? 'Archiver' : 'Supprimer',
      destructiveConfirm: !archive,
    );
    if (confirmed == true && context.mounted) {
      await save({'action': archive ? 'archive' : 'delete', 'bike': bike.id});
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final archived = book.bikes.where((bike) => bike.archived);
    final hasSpace = book.available.length < 12;
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 36),
      children: [
        if (source case final RiderService rider) ...[
          OutlinedButton.icon(
            icon: const Icon(Icons.directions_bike_outlined),
            label: const Text('Mes vélos'),
            onPressed: () => chooseCycle(context, rider.session, manage: true),
          ),
          Wrap(
            spacing: 8,
            children: [
              TextButton.icon(
                onPressed: () => openSeason(context, tab: 'Matériel'),
                icon: const Icon(Icons.bluetooth),
                label: const Text('Mon vélo'),
              ),
              TextButton.icon(
                onPressed: () => openSeason(context, tab: 'Composants'),
                icon: const Icon(Icons.build_outlined),
                label: const Text('Composants'),
              ),
              TextButton.icon(
                onPressed: () => openSeason(context, tab: 'Consommation'),
                icon: const Icon(Icons.bolt_outlined),
                label: const Text('Consommation'),
              ),
            ],
          ),
          for (final name
              in book.records.map((r) => r.cycle?.name).nonNulls.toSet())
            ListTile(
              leading: const Icon(Icons.directions_bike_outlined),
              title: Text(name),
              subtitle: Text(
                kilometers(
                  book.records
                      .where((r) => r.cycle?.name == name)
                      .fold<int>(0, (sum, r) => sum + (r.meters ?? 0)),
                ),
              ),
            ),
          const Divider(height: 24),
        ],
        if (book.bikes.isEmpty) ...[
          ClipRRect(
            borderRadius: BorderRadius.circular(22),
            child: HomeLandscape(now: DateTime.now(), sky: Sky.clear),
          ),
          const SizedBox(height: 18),
          Text(
            'Votre première moto',
            style: Theme.of(context).textTheme.titleLarge,
          ),
        ],
        Padding(
          padding: EdgeInsets.only(top: book.bikes.isEmpty ? 8 : 0, bottom: 16),
          child: Text(
            book.bikes.isEmpty
                ? 'Une marque et un modèle suffisent. Votre première moto sera associée à vos prochains trajets.'
                : book.active == null
                ? 'Aucune moto active. Choisissez une moto pour vos prochains trajets.'
                : 'La moto active cumule les kilomètres de vos nouveaux trajets.',
            style: TextStyle(color: c.onPrimaryContainer, height: 1.45),
          ),
        ),
        if (hasSpace)
          FilledButton.icon(
            onPressed: () => _edit(context),
            icon: const Icon(Icons.add_rounded),
            label: const Text('Ajouter une moto'),
          )
        else
          const Text(
            'Garage complet. Archivez une moto pour en ajouter ou en restaurer une autre.',
          ),
        for (final bike in book.available)
          Padding(
            key: ValueKey(bike.id),
            padding: const EdgeInsets.only(top: 16),
            child: Material(
              clipBehavior: Clip.antiAlias,
              color: c.primaryContainer,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(24),
                side: BorderSide(
                  color: bike.active
                      ? c.secondary.withValues(alpha: .56)
                      : c.outlineVariant.withValues(alpha: .5),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Stack(
                    children: [
                      if (bike.photo != null)
                        AspectRatio(
                          aspectRatio: 2.1,
                          child: Image.memory(
                            bike.photo!,
                            fit: BoxFit.cover,
                            semanticLabel: bike.title,
                            errorBuilder: (_, _, _) => const Center(
                              child: Icon(Icons.broken_image_outlined),
                            ),
                          ),
                        )
                      else
                        HomeLandscape(now: DateTime.now(), sky: Sky.clear),
                      if (bike.active)
                        Positioned(
                          left: 12,
                          top: 12,
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              color: c.isClub
                                  ? c.secondary
                                  : const Color(0xee081b24),
                              borderRadius: BorderRadius.circular(30),
                            ),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 7,
                              ),
                              child: Text(
                                '●  Moto active',
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                  color: c.isClub
                                      ? c.onSecondary
                                      : const Color(0xff62efd0),
                                ),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                  Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      spacing: 10,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    bike.title,
                                    style: Theme.of(context)
                                        .textTheme
                                        .titleMedium,
                                  ),
                                  if (bike.details.isNotEmpty)
                                    Text(
                                      bike.details,
                                      style: TextStyle(
                                        color: c.onPrimaryContainer,
                                      ),
                                    ),
                                ],
                              ),
                            ),
                            GlassPopupMenuButton<String>(
                              tooltip: 'Gérer ${bike.title}',

                              onSelected: (choice) {
                                if (choice == 'edit') _edit(context, bike);
                                if (choice == 'archive' || choice == 'delete') {
                                  _remove(
                                    context,
                                    bike,
                                    archive: choice == 'archive',
                                  );
                                }
                                if (choice == 'clear') {
                                  save({'action': 'select'});
                                }
                              },
                              itemBuilder: (_) => [
                                glassPopupMenuItem(
                                  value: 'edit',
                                  label: 'Modifier la fiche',
                                  icon: Icons.edit_rounded,
                                ),
                                if (bike.active)
                                  glassPopupMenuItem(
                                    value: 'clear',
                                    label: 'Désactiver la moto',
                                    icon: Icons.remove_circle_outline_rounded,
                                  ),
                                glassPopupMenuItem(
                                  value: 'archive',
                                  label: 'Archiver la moto',
                                  icon: Icons.archive_outlined,
                                ),
                                const PopupMenuDivider(),
                                glassPopupMenuItem(
                                  value: 'delete',
                                  label: 'Supprimer définitivement',
                                  icon: Icons.delete_rounded,
                                  color: c.error,
                                ),
                              ],
                            ),
                          ],
                        ),
                        Divider(
                          height: 8,
                          color: c.outlineVariant.withValues(alpha: .45),
                        ),
                        Wrap(
                          spacing: 18,
                          runSpacing: 12,
                          children: [
                            for (final (label, value) in [
                              ('Parcourus', kilometers(book.distance(bike.id))),
                              if (bike.tankDl case final tank?)
                                ('Réservoir', '${liters(tank)} L'),
                              if (bike.consumptionDl case final consumption?)
                                ('Conso.', '${liters(consumption)} L/100'),
                            ])
                              Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    label,
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: c.onPrimaryContainer,
                                    ),
                                  ),
                                  Text(
                                    value,
                                    style: TextStyle(
                                      fontWeight: FontWeight.w700,
                                      color: c.onPrimary,
                                    ),
                                  ),
                                ],
                              ),
                          ],
                        ),
                        if (bike.range case final range?)
                          Text(
                            'Autonomie théorique · $range km',
                            style: TextStyle(
                              fontSize: 13,
                              color: c.secondary,
                              fontWeight: FontWeight.w700,
                            ),
                          )
                        else
                          TextButton.icon(
                            onPressed: () => _edit(context, bike),
                            icon: const Icon(Icons.local_gas_station_outlined),
                            label: const Text('Renseigner l’autonomie'),
                          ),
                        OutlinedButton.icon(
                          onPressed: () => _maintenance(context, bike),
                          icon: const Icon(Icons.build_outlined),
                          label: const Text('Carnet d’entretien'),
                        ),
                        if (!bike.active)
                          OutlinedButton.icon(
                            onPressed: () =>
                                save({'action': 'select', 'bike': bike.id}),
                            icon: const Icon(Icons.check_circle_outline),
                            label: const Text('Utiliser cette moto'),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        if (archived.isNotEmpty) ...[
          const SizedBox(height: 24),
          Text(
            'Motos archivées',
            style: Theme.of(context).textTheme.titleLarge,
          ),
          const SizedBox(height: 6),
          const Text(
            'Ces motos restent associées à leurs trajets. Une moto restaurée ne devient pas automatiquement active.',
          ),
          for (final bike in archived)
            Card(
              key: ValueKey(bike.id),
              margin: const EdgeInsets.only(top: 12),
              color: c.primaryContainer,
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: 10,
                  children: [
                    Row(
                      spacing: 12,
                      children: [
                        if (bike.photo case final photo?)
                          ClipRRect(
                            borderRadius: BorderRadius.circular(14),
                            child: Image.memory(
                              photo,
                              width: 66,
                              height: 66,
                              cacheWidth: 200,
                              fit: BoxFit.cover,
                              errorBuilder: (_, _, _) =>
                                  const Icon(Icons.two_wheeler_rounded),
                            ),
                          )
                        else
                          Icon(Icons.inventory_2_outlined, color: c.secondary),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                bike.title,
                                style: Theme.of(context).textTheme.titleMedium,
                              ),
                              Text(kilometers(book.distance(bike.id))),
                            ],
                          ),
                        ),
                      ],
                    ),
                    Wrap(
                      alignment: WrapAlignment.spaceBetween,
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        TextButton.icon(
                          onPressed: () => _maintenance(context, bike),
                          icon: const Icon(Icons.build_outlined),
                          label: const Text('Entretien'),
                        ),
                        OutlinedButton.icon(
                          onPressed: hasSpace
                              ? () =>
                                    save({'action': 'restore', 'bike': bike.id})
                              : null,
                          icon: const Icon(Icons.unarchive_outlined),
                          label: const Text('Restaurer'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
        ],
      ],
    );
  }
}

class BikeEditor extends StatefulWidget {
  final Bike? bike;
  final SaveRide save;
  const BikeEditor({super.key, this.bike, required this.save});
  @override
  State<BikeEditor> createState() => _BikeEditorState();
}

class _BikeEditorState extends State<BikeEditor> {
  final _form = GlobalKey<FormState>();
  late final _original = <String, String>{
    'brand': widget.bike?.brand ?? '',
    'model': widget.bike?.model ?? '',
    'year': widget.bike?.year?.toString() ?? '',
    'cc': widget.bike?.cc?.toString() ?? '',
    'tankDl': widget.bike?.tankDl == null ? '' : liters(widget.bike!.tankDl!),
    'consumptionDl': widget.bike?.consumptionDl == null
        ? ''
        : liters(widget.bike!.consumptionDl!),
  };
  late final _values = {..._original};
  late String? _fuel = widget.bike?.fuel;
  late bool _details = widget.bike != null;
  late Uint8List? _photo = widget.bike?.photo;
  bool _busy = false;
  bool get _photoChanged => !listEquals(_photo, widget.bike?.photo);

  bool _dirty() =>
      _fuel != widget.bike?.fuel ||
      _values.entries.any((e) => e.value.trim() != _original[e.key]) ||
      _photoChanged;
  String? _error;

  Future<void> _pick() async {
    if (_busy) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final file = await pickPhoto(
        context,
        purpose: PhotoPurpose.bike,
        maxDimension: 1400,
      );
      if (file == null || !mounted) return;
      final raw = await file.readAsBytes();
      for (final size in [960, 720, 512]) {
        final bytes = await resizeJpeg(raw, size);
        if (bytes.length <= 196608) {
          if (mounted) {
            setState(() {
              _photo = bytes;
            });
          }
          return;
        }
      }
      throw const FormatException();
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'Photo indisponible. Essayez une autre image.');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  int? _number(String key, String text) {
    final value = text.trim().replaceAll(',', '.');
    if (!key.endsWith('Dl')) return int.tryParse(value);
    if (!RegExp(r'^\d{1,3}(\.\d)?$').hasMatch(value)) return null;
    return (double.parse(value) * 10).round();
  }

  InputDecoration _decoration(String label) {
    final border = OutlineInputBorder(borderRadius: BorderRadius.circular(16));
    return InputDecoration(
      labelText: label,
      counterText: '',
      border: border,
      focusedBorder: border.copyWith(
        borderSide: BorderSide(
          color: Theme.of(context).colorScheme.secondary,
          width: 2,
        ),
      ),
    );
  }

  Widget _field(String key, String label, {int? min, int? max, int? length}) {
    return TextFormField(
      key: ValueKey(key),
      initialValue: _values[key],
      autovalidateMode: AutovalidateMode.onUserInteraction,
      onChanged: (v) => _values[key] = v,
      maxLength: length,
      keyboardType: min == null
          ? TextInputType.text
          : TextInputType.numberWithOptions(decimal: key.endsWith('Dl')),
      textCapitalization: min == null
          ? TextCapitalization.words
          : TextCapitalization.none,
      decoration: _decoration(label),
      validator: (text) {
        if (text == null || text.trim().isEmpty) {
          return min == null ? 'Champ requis' : null;
        }
        if (min == null) {
          return text.contains(RegExp(r'[\x00-\x1F\x7F]'))
              ? 'Texte invalide'
              : null;
        }
        final n = _number(key, text);
        if (n == null || n < min || n > max!) {
          return key.endsWith('Dl')
              ? 'De ${liters(min)} à ${liters(max!)}, une décimale maximum'
              : 'De $min à $max';
        }
        return null;
      },
    );
  }

  Future<void> _submit() async {
    if (_busy || !_form.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _busy = true;
      _error = null;
    });
    var ok = false;
    try {
      ok = await widget.save({
        'action': 'save',
        if (widget.bike != null) 'bike': widget.bike!.id,
        if (_photoChanged) 'photo': _photo == null ? '' : base64Encode(_photo!),
        'spec': {
          'fuel': ?_fuel,
          for (final e in _values.entries)
            if (e.value.trim().isNotEmpty)
              e.key: ['brand', 'model'].contains(e.key)
                  ? e.value.trim()
                  : _number(e.key, e.value),
        },
      });
    } catch (_) {
      // A transport failure leaves the photo and fields available for retry.
    }
    if (!mounted) return;
    if (ok) {
      Navigator.pop(context);
      return;
    }
    setState(() {
      _busy = false;
      _error =
          'Enregistrement impossible. Vérifiez votre connexion et réessayez.';
    });
  }

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    return UnsavedChanges(
      isDirty: _dirty,
      busy: _busy,
      onSave: _submit,
      child: Scaffold(
        appBar: AppBar(
          title: Text(
            widget.bike == null ? 'Ajouter une moto' : 'Modifier la moto',
          ),
        ),
        body: SafeArea(
          child: AbsorbPointer(
            absorbing: _busy,
            child: Form(
              key: _form,
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (_photo != null)
                      ClipRRect(
                        borderRadius: BorderRadius.circular(18),
                        child: Image.memory(
                          _photo!,
                          height: 170,
                          fit: BoxFit.cover,
                          errorBuilder: (_, _, _) =>
                              const Icon(Icons.broken_image_outlined),
                        ),
                      ),
                    if (_photo != null) const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: _pick,
                            icon: const Icon(Icons.add_a_photo_outlined),
                            label: Text(
                              _photo == null
                                  ? 'Ajouter une photo'
                                  : 'Changer la photo',
                              textAlign: TextAlign.center,
                            ),
                          ),
                        ),
                        if (_photo != null) ...[
                          const SizedBox(width: 8),
                          IconButton(
                            tooltip: 'Retirer la photo',
                            onPressed: () => setState(() {
                              _photo = null;
                            }),
                            icon: Icon(Icons.delete_outline, color: c.error),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Photo privée, sans données de localisation.',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: c.onPrimaryContainer,
                        fontSize: 13,
                      ),
                    ),
                    for (final field in [
                      _field('brand', 'Marque', length: 45),
                      _field('model', 'Modèle', length: 65),
                      if (!_details)
                        TextButton.icon(
                          onPressed: () => setState(() => _details = true),
                          label: const Text('Caractéristiques facultatives'),
                          icon: const Icon(Icons.add_rounded),
                        )
                      else ...[
                        Text(
                          'Autonomie · facultative',
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                        const Text(
                          'Le réservoir et la consommation permettent d’estimer la distance avec un plein. Une modification de ces valeurs ou du carburant de la moto active réinitialise le relevé d’autonomie.',
                        ),
                        _field('tankDl', 'Réservoir (L)', min: 10, max: 2000),
                        _field(
                          'consumptionDl',
                          'Consommation (L/100 km)',
                          min: 5,
                          max: 400,
                        ),
                        RideChoiceField<String?>(
                          label: 'Carburant',
                          icon: Icons.local_gas_station_outlined,
                          value: _fuel,
                          options: {
                            null: 'Non précisé',
                            for (final fuel in fuelTypes) fuel: fuel,
                          },
                          onChanged: _busy
                              ? null
                              : (fuel) => setState(() => _fuel = fuel),
                        ),
                        Text(
                          'Fiche technique · facultative',
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                        _field(
                          'year',
                          'Année',
                          min: 1885,
                          max: DateTime.now().year + 1,
                        ),
                        _field('cc', 'Cylindrée (cm³)', min: 1, max: 10000),
                      ],
                    ])
                      Padding(
                        padding: const EdgeInsets.only(top: 14),
                        child: field,
                      ),
                    if (_error != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 12),
                        child: Text(_error!, style: TextStyle(color: c.error)),
                      ),
                    const SizedBox(height: 20),
                    if (_busy)
                      const Center(child: CircularProgressIndicator())
                    else
                      FilledButton.icon(
                        onPressed: _submit,
                        icon: const Icon(Icons.check_rounded),
                        label: const Text('Enregistrer'),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
