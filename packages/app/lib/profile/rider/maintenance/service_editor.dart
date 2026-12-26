import 'dart:convert';
import 'dart:typed_data' show BytesBuilder;

import 'package:dio/dio.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';
import 'package:hollybike/event/trip/trip.dart' show tripDate;
import 'package:hollybike/event/widgets/expenses/currency_input.dart';
import 'package:hollybike/image/utils/upload_jpeg.dart';
import 'package:hollybike/image/widgets/image_picker/image_picker_modal.dart';
import 'package:hollybike/ui/widgets/unsaved_changes.dart';
import 'package:material_ui/material_ui.dart';

import 'maintenance.dart';

String maintenanceError(Object e) =>
    switch (e is DioException ? e.response?.statusCode : null) {
      409 => 'Le carnet a changé. Revenez en arrière et actualisez-le avant de réessayer.',
      400 => 'Vérifiez les données saisies et le format de la facture.',
      413 => 'La facture est trop volumineuse.',
      403 => 'Cette moto ou ce document n’est plus accessible.',
      _ => 'Connexion interrompue. Actualisez le carnet pour vérifier les modifications.',
    };

class ServiceEditor extends StatefulWidget {
  final MaintenanceSource source;
  final MaintenanceBook book;
  final ServiceEntry? entry;
  final bool done;
  const ServiceEditor({
    super.key,
    required this.source,
    required this.book,
    required this.done,
    this.entry,
  });

  @override
  State<ServiceEditor> createState() => _ServiceEditorState();
}

class _ServiceEditorState extends State<ServiceEditor> {
  ServiceEntry? get entry => widget.entry;
  bool get done => widget.done;
  bool get completing => done && entry?.done == false;
  late ServiceKind kind = entry?.kind ?? ServiceKind.oil;
  late String? day = done && entry?.done != true
      ? tripDate(DateTime.now())
      : entry?.date;
  String? nextDay, error;
  bool busy = false;
  late final km = TextEditingController(
    text:
        (entry?.done == done
                ? entry?.km
                : done && widget.book.reading != null
                ? widget.book.meters ~/ 1000
                : null)
            ?.toString(),
  );
  late final note = TextEditingController(text: entry?.note);
  late final price = TextEditingController(
    text: entry?.cents == null
        ? ''
        : CurrencyInputFormatter.defaultFormat(entry!.cents.toString()),
  );
  final nextKm = TextEditingController();
  String? attachment;
  late String? format = entry?.invoice;

  (ServiceKind, String?, String, String, String, String?, String) get _values =>
      (kind, day, km.text, note.text, price.text, nextDay, nextKm.text);
  late final (ServiceKind, String?, String, String, String, String?, String)
  _original;

  @override
  void initState() {
    super.initState();
    _original = _values;
  }

  @override
  void dispose() {
    for (final c in [km, note, price, nextKm]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _pick({required bool photo}) async {
    if (busy) return;
    FocusScope.of(context).unfocus();
    setState(() {
      busy = true;
      error = null;
    });
    try {
      Uint8List bytes;
      bool pdf = false;
      if (photo) {
        final image = await pickPhoto(context, purpose: PhotoPurpose.service);
        if (image == null || !mounted) return;
        bytes = await uploadJpeg(image);
      } else {
        final file = await FilePicker.pickFile(
          type: FileType.custom,
          allowedExtensions: ['pdf', 'jpg', 'jpeg', 'png'],
        );
        if (file == null) return;
        pdf = file.extension?.toLowerCase() == 'pdf';
        // Storage providers can return a content URI without a local path or length.
        final buffer = BytesBuilder(copy: false);
        await for (final part in file.readAsByteStream()) {
          if (buffer.length + part.length > (pdf ? 4 : 20) * 1024 * 1024) {
            throw FormatException(
              pdf ? 'PDF limité à 4 Mo.' : 'Image limitée à 20 Mo.',
            );
          }
          buffer.add(part);
        }
        bytes = buffer.takeBytes();
        if (!pdf) bytes = await resizeJpeg(bytes, 2048);
      }
      if (bytes.length > 4194304) {
        throw const FormatException('Facture limitée à 4 Mo.');
      }
      if (!mounted) return;
      attachment = base64Encode(bytes);
      format = pdf ? 'pdf' : 'jpg';
    } on FormatException catch (e) {
      error = e.message;
    } catch (_) {
      error = 'Facture illisible. Choisissez un PDF ou une photo.';
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> _save() async {
    if (busy) return;
    final value = int.tryParse(km.text), next = int.tryParse(nextKm.text);
    final cents = CurrencyInputFormatter.cents(price.text);
    if (!done && day == null && value == null) {
      setState(() => error = 'Indiquez une date ou un kilométrage cible.');
      return;
    }
    if ((nextDay != null && nextDay!.compareTo(day!) <= 0) ||
        (next != null && value != null && next <= value)) {
      setState(
        () => error =
            'La prochaine échéance doit être postérieure à l’intervention.',
      );
      return;
    }
    if (price.text.isNotEmpty && (cents == null || cents > 99999999)) {
      setState(() => error = 'Montant maximum de 999 999,99 €.');
      return;
    }
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final result = await widget.source.maintenance(widget.book.bike, {
        'revision': widget.book.revision,
        'action': 'save',
        if (entry != null) 'id': entry!.id,
        'entry': {
          'kind': kind.name,
          'done': done,
          'date': day,
          'km': value,
          'note': note.text.trim(),
          'cents': cents,
        },
        if (attachment != null) 'invoice': attachment,
        if (done && (nextDay != null || next != null))
          'next': {
            'kind': kind.name,
            'done': false,
            'date': nextDay,
            'km': next,
          },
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

  Widget _date({bool next = false}) {
    final date = next ? nextDay : day;
    void assign(String? value) => setState(() {
      if (next) {
        nextDay = value;
      } else {
        day = value;
      }
    });
    final actual = done && !next;
    final today = DateTime.now();
    return Row(
      children: [
        Expanded(
          child: OutlinedButton.icon(
            onPressed: () async {
              final last = actual ? today : DateTime(2200, 12, 31);
              final initial = date == null ? today : DateTime.parse(date);
              final picked = await showDatePicker(
                context: context,
                firstDate: DateTime(1900),
                lastDate: last,
                initialDate: initial.isAfter(last) ? last : initial,
                builder: (context, child) {
                  final theme = Theme.of(context), c = theme.colorScheme;
                  return Theme(
                    data: theme.copyWith(
                      colorScheme: c.copyWith(
                        primary: c.secondary,
                        onPrimary: c.onSecondary,
                      ),
                    ),
                    child: child!,
                  );
                },
              );
              if (mounted && picked != null) {
                final chosen = tripDate(picked);
                // A prefilled reading belongs to today, never to a past invoice.
                if (actual &&
                    entry?.done != true &&
                    chosen != day &&
                    km.text == (widget.book.meters ~/ 1000).toString()) {
                  km.clear();
                }
                assign(chosen);
              }
            },
            icon: const Icon(Icons.calendar_today_outlined, size: 18),
            label: Text(date == null ? 'Choisir une date' : serviceDate(date)),
          ),
        ),
        if (date != null && !actual)
          IconButton(
            onPressed: () => assign(null),
            tooltip: 'Effacer la date',
            icon: const Icon(Icons.close),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) => UnsavedChanges(
    isDirty: () => _original != _values || attachment != null,
    busy: busy,
    onSave: _save,
    child: _editor(context),
  );

  Widget _editor(BuildContext context) {
    final theme = Theme.of(context), c = theme.colorScheme;
    final title = completing
        ? 'Entretien réalisé'
        : entry != null
        ? 'Modifier'
        : done
        ? 'Nouvel entretien'
        : 'Nouvelle échéance';
    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: SafeArea(
        child: AbsorbPointer(
          absorbing: busy,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(18, 8, 18, 32),
            children: [
              Text(widget.book.name, style: theme.textTheme.titleMedium),
              const SizedBox(height: 18),
              if (completing)
                Text(
                  kind.label,
                  style: theme.textTheme.titleMedium?.copyWith(
                    color: c.secondary,
                  ),
                )
              else
                DropdownButtonFormField<ServiceKind>(
                  initialValue: kind,
                  isExpanded: true,
                  dropdownColor: c.primaryContainer,
                  decoration: const InputDecoration(
                    labelText: 'Poste',
                    border: OutlineInputBorder(),
                  ),
                  items: [
                    for (final k in ServiceKind.values)
                      DropdownMenuItem(
                        value: k,
                        child: Text(k.label, overflow: TextOverflow.ellipsis),
                      ),
                  ],
                  onChanged: (k) => setState(() => kind = k!),
                ),
              const SizedBox(height: 18),
              Text(
                done ? 'Date de l’intervention' : 'Au premier seuil atteint',
                style: theme.textTheme.titleSmall,
              ),
              const SizedBox(height: 10),
              _date(),
              const SizedBox(height: 16),
              KilometerInput(
                controller: km,
                label: done ? 'Compteur ce jour-là' : 'Compteur cible',
              ),
              if (!done) ...[
                const SizedBox(height: 8),
                Text(
                  'Indiquez le kilométrage total à atteindre, une date ou les deux.',
                  style: TextStyle(color: c.onPrimaryContainer),
                ),
              ],
              if (done) ...[
                const SizedBox(height: 16),
                TextField(
                  controller: price,
                  keyboardType: TextInputType.number,
                  inputFormatters: [
                    FilteringTextInputFormatter.digitsOnly,
                    CurrencyInputFormatter(),
                  ],
                  decoration: const InputDecoration(
                    labelText: 'Montant payé',
                    border: OutlineInputBorder(),
                  ),
                ),
              ],
              const SizedBox(height: 16),
              TextField(
                controller: note,
                minLines: 2,
                maxLines: 5,
                maxLength: 500,
                decoration: const InputDecoration(
                  labelText: 'Notes',
                  hintText: 'Garage, référence, détails…',
                  border: OutlineInputBorder(),
                ),
              ),
              if (done) ...[
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () => _pick(photo: false),
                        icon: const Icon(Icons.attach_file),
                        label: Text(
                          format == null
                              ? 'Joindre une facture'
                              : 'Remplacer le ${format!.toUpperCase()}',
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    IconButton.filledTonal(
                      onPressed: () => _pick(photo: true),
                      tooltip: 'Choisir une photo de la facture',
                      icon: const Icon(Icons.add_a_photo_outlined),
                      style: IconButton.styleFrom(
                        backgroundColor: c.secondaryContainer,
                        foregroundColor: c.secondary,
                      ),
                    ),
                    if (format != null)
                      IconButton(
                        onPressed: () => setState(() {
                          format = null;
                          attachment = entry?.invoice == null ? null : '';
                        }),
                        tooltip: 'Retirer la facture',
                        icon: const Icon(Icons.close),
                      ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  'PDF ou photo · 4 Mo maximum après conversion',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: c.onPrimaryContainer,
                  ),
                ),
                if (entry?.done != true)
                  ExpansionTile(
                    tilePadding: EdgeInsets.zero,
                    title: const Text('Prochaine échéance'),
                    subtitle: const Text('Facultatif'),
                    textColor: c.secondary,
                    iconColor: c.secondary,
                    childrenPadding: const EdgeInsets.only(bottom: 16),
                    children: [
                      _date(next: true),
                      const SizedBox(height: 16),
                      KilometerInput(
                        controller: nextKm,
                        label: 'Prochain compteur cible',
                      ),
                    ],
                  ),
              ],
              if (error != null)
                Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: Text(error!, style: TextStyle(color: c.error)),
                ),
              const SizedBox(height: 16),
              FilledButton(
                onPressed: busy ? null : _save,
                child: Text(busy ? 'Patientez…' : 'Enregistrer'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class KilometerInput extends StatelessWidget {
  final TextEditingController controller;
  final String label;
  const KilometerInput({
    super.key,
    required this.controller,
    required this.label,
  });
  @override
  Widget build(BuildContext context) => TextField(
    controller: controller,
    keyboardType: TextInputType.number,
    inputFormatters: [
      FilteringTextInputFormatter.digitsOnly,
      LengthLimitingTextInputFormatter(7),
    ],
    decoration: InputDecoration(
      labelText: label,
      suffixText: 'km',
      border: const OutlineInputBorder(),
    ),
  );
}
