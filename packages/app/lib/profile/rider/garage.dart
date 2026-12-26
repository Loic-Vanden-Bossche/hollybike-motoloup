import 'dart:convert';
import 'dart:typed_data';

import 'package:hollybike/event/home/departure_weather.dart';
import 'package:hollybike/event/home/home_landscape.dart';
import 'package:hollybike/fuel/fuel_repository.dart';
import 'package:hollybike/image/utils/upload_jpeg.dart';
import 'package:hollybike/image/widgets/image_picker/image_picker_modal.dart';
import 'package:material_ui/material_ui.dart';

import 'logbook.dart';
import 'maintenance/maintenance.dart';
import 'maintenance/maintenance_page.dart';

typedef SaveRide = Future<bool> Function(RiderJson);

class Garage extends StatelessWidget {
  final Logbook book;
  final SaveRide save;
  final MaintenanceSource source;
  const Garage({
    super.key,
    required this.book,
    required this.save,
    required this.source,
  });

  Future<void> _edit(BuildContext context, [Bike? bike]) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => BikeEditor(bike: bike, save: save),
      ),
    );
  }

  Future<void> _delete(BuildContext context, Bike bike) async {
    final result = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: Text('Retirer ${bike.title} du garage ?'),
        content: const Text(
          'La fiche, sa photo, le carnet d’entretien et ses factures seront supprimés. Vos trajets resteront dans le carnet, sans moto associée.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog),
            child: const Text('Annuler'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialog, true),
            child: Text(
              'Retirer',
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          ),
        ],
      ),
    );
    if (result == true && context.mounted) {
      await save({'action': 'delete', 'bike': bike.id});
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 36),
      children: [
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
            'La moto active cumule les kilomètres des nouveaux trajets et configure l’assistant carburant.',
            style: TextStyle(color: c.onPrimaryContainer, height: 1.45),
          ),
        ),
        if (book.bikes.length < 12)
          FilledButton.icon(
            onPressed: () => _edit(context),
            icon: const Icon(Icons.add_rounded),
            label: const Text('Ajouter une moto'),
          ),
        for (final bike in book.bikes)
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
                              color: const Color(0xee081b24),
                              borderRadius: BorderRadius.circular(30),
                            ),
                            child: const Padding(
                              padding: EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 7,
                              ),
                              child: Text(
                                '●  Moto active',
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                  color: Color(0xff62efd0),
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
                                  Text(
                                    '${bike.year}  ·  ${bike.cc} cm³  ·  ${bike.fuel}',
                                    style: TextStyle(
                                      color: c.onPrimaryContainer,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            PopupMenuButton<String>(
                              tooltip: 'Gérer ${bike.title}',
                              icon: const Icon(Icons.more_vert),
                              onSelected: (choice) {
                                if (choice == 'edit') _edit(context, bike);
                                if (choice == 'delete') _delete(context, bike);
                                if (choice == 'clear') {
                                  save({'action': 'select'});
                                }
                              },
                              itemBuilder: (_) => [
                                const PopupMenuItem(
                                  value: 'edit',
                                  child: Text('Modifier la fiche'),
                                ),
                                if (bike.active)
                                  const PopupMenuItem(
                                    value: 'clear',
                                    child: Text('Désactiver la moto'),
                                  ),
                                const PopupMenuItem(
                                  value: 'delete',
                                  child: Text('Retirer du garage'),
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
                              ('Réservoir', '${liters(bike.tankDl)} L'),
                              ('Conso.', '${liters(bike.consumptionDl)} L/100'),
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
                        Text(
                          'Autonomie théorique · ${bike.range} km',
                          style: TextStyle(
                            fontSize: 13,
                            color: c.secondary,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        OutlinedButton.icon(
                          onPressed: () =>
                              openMaintenance(context, source, bike.id),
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
  late final _values = <String, String>{
    'brand': widget.bike?.brand ?? '',
    'model': widget.bike?.model ?? '',
    'year': widget.bike?.year.toString() ?? '',
    'cc': widget.bike?.cc.toString() ?? '',
    'tankDl': widget.bike == null ? '' : liters(widget.bike!.tankDl),
    'consumptionDl': widget.bike == null
        ? ''
        : liters(widget.bike!.consumptionDl),
  };
  late String _fuel = widget.bike?.fuel ?? fuelTypes.first;
  late Uint8List? _photo = widget.bike?.photo;
  bool _changed = false, _busy = false;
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
              _changed = true;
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
        if (text == null || text.trim().isEmpty) return 'Champ requis';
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
    if (!_form.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _busy = true;
      _error = null;
    });
    final ok = await widget.save({
      'action': 'save',
      if (widget.bike != null) 'bike': widget.bike!.id,
      if (_changed) 'photo': _photo == null ? '' : base64Encode(_photo!),
      'spec': {
        'fuel': _fuel,
        for (final e in _values.entries)
          e.key: ['brand', 'model'].contains(e.key)
              ? e.value.trim()
              : _number(e.key, e.value),
      },
    });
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
    return PopScope(
      canPop: !_busy,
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
                              _changed = true;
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
                      _field(
                        'year',
                        'Année',
                        min: 1885,
                        max: DateTime.now().year + 1,
                      ),
                      _field('cc', 'Cylindrée (cm³)', min: 1, max: 10000),
                      _field('tankDl', 'Réservoir (L)', min: 10, max: 2000),
                      _field(
                        'consumptionDl',
                        'Consommation (L/100 km)',
                        min: 5,
                        max: 400,
                      ),
                      DropdownButtonFormField<String>(
                        initialValue: _fuel,
                        decoration: _decoration('Carburant'),
                        items: [
                          for (final f in fuelTypes)
                            DropdownMenuItem(value: f, child: Text(f)),
                        ],
                        onChanged: (f) => setState(() => _fuel = f!),
                      ),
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
