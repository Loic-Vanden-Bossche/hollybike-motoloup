import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart';
import 'package:hollybike/event/group/signal_sheet.dart';
import 'package:hollybike/ui/widgets/qr_painter.dart';
import 'package:material_ui/material_ui.dart';

import 'group_plan_store.dart';

String meetingServer(String host) =>
    sha256.convert(utf8.encode(host)).toString().substring(0, 16);

/// A QR references the downloaded plan. The exact same place must be present
/// in that copy, so even an altered code cannot redirect the rider elsewhere.
class MeetingCode {
  final String server, place;
  final int event, step, version, expires;
  const MeetingCode(
    this.server,
    this.event,
    this.step,
    this.version,
    this.expires,
    this.place,
  );

  String get label => 'Sortie $event · Étape $step · Version $version';
  String get text =>
      jsonEncode(['HB-RDV-1', server, event, step, version, expires, place]);

  static MeetingCode parse(String text, String server, int event, int now) {
    if (text.length > 900) throw const FormatException('Code trop long.');
    Object? raw;
    try {
      raw = jsonDecode(text);
    } catch (_) {
      throw const FormatException('Code de rendez-vous illisible.');
    }
    if (raw case [
      'HB-RDV-1',
      String host,
      int id,
      int step,
      int version,
      int expires,
      String place,
    ]) {
      if (host != server || id != event) {
        throw const FormatException(
          'Ce code concerne une autre sortie ou un autre serveur.',
        );
      }
      if (expires <= now) {
        throw const FormatException('Code expiré. Demandez un nouveau code.');
      }
      if (expires <= now + 600000 &&
          step > 0 &&
          version > 0 &&
          place.trim().isNotEmpty &&
          place.length <= 250 &&
          !place.runes.any((r) => r < 32 || r == 127)) {
        return MeetingCode(host, id, step, version, expires, place);
      }
    }
    throw const FormatException('Référence de rendez-vous incorrecte.');
  }

  String? compare(int local, String meeting, bool published) {
    if (version != local) {
      return 'Version reçue $version · copie locale $local. Vérifiez le plan avec le groupe.';
    }
    if (!published) {
      return 'Cette copie n’a pas été publiée. Vérifiez-la en ligne.';
    }
    if (place != meeting) return 'Le lieu ne correspond pas à la copie locale.';
    return null;
  }
}

class ShareMeeting extends StatefulWidget {
  final Future<GroupPlanStore> Function() store;
  final int event;
  final String host;
  final bool Function() current;
  const ShareMeeting({
    super.key,
    required this.store,
    required this.event,
    required this.host,
    required this.current,
  });

  @override
  State<ShareMeeting> createState() => _ShareMeetingState();
}

class _ShareMeetingState extends State<ShareMeeting> {
  bool _busy = false;
  String? _notice;
  int get _now => DateTime.now().millisecondsSinceEpoch;
  bool get _active => mounted && widget.current();
  static const _scanner = MethodChannel('com.hollybike/qr');

  Future<void> _open(bool scan) async {
    if (_busy ||
        !await confirmGroupStop(context, 'Partager sur place') ||
        !_active) {
      return;
    }
    setState(() {
      _busy = true;
      _notice = null;
    });
    try {
      final store = await widget.store();
      final plans = await store.list(event: widget.event);
      if (!mounted || !_active) return;
      if (plans.isEmpty) {
        throw const FormatException(
          'Téléchargez un plan B pour cette sortie avant l’échange.',
        );
      }
      final host = meetingServer(widget.host);
      if (scan) {
        final raw = await _scanner.invokeMethod<String>('scan');
        if (raw == null || !_active) return;
        final code = MeetingCode.parse(raw, host, widget.event, _now);
        final versions = plans.where((p) => p.step == code.step).toList()
          ..sort((a, b) => b.version.compareTo(a.version));
        if (versions.isEmpty) {
          throw const FormatException(
            'Cette étape ne figure pas dans vos copies.',
          );
        }
        final plan = versions.first;
        final details = await plan.details();
        final error = code.compare(
          plan.version,
          details.meeting,
          plan.published,
        );
        if (error != null) throw FormatException(error);
        await plan.track();
        if (!_active || code.expires <= _now) return;
        await _show(code, false);
      } else {
        final choices = plans.where((p) => p.published).toList();
        if (choices.isEmpty) {
          throw const FormatException(
            'Aucune variante publiée dans les copies locales.',
          );
        }
        final plan = choices.length == 1
            ? choices.first
            : await showModalBottomSheet<SavedGroupPlan>(
                context: context,
                builder: (ctx) => SafeArea(
                  child: ListView(
                    shrinkWrap: true,
                    children: [
                      for (final p in choices)
                        ListTile(
                          title: Text('Étape ${p.step} · Version ${p.version}'),
                          onTap: () => Navigator.pop(ctx, p),
                        ),
                    ],
                  ),
                ),
              );
        if (plan == null || !_active) return;
        final details = await plan.details();
        if (details.meeting.trim().isEmpty) {
          throw const FormatException(
            'Cette variante ne contient pas de rendez-vous.',
          );
        }
        await plan.track();
        if (!_active) return;
        final code = MeetingCode(
          host,
          plan.event,
          plan.step,
          plan.version,
          _now + 600000,
          details.meeting,
        );
        await _show(code, true);
      }
    } on FormatException catch (e) {
      _notice = e.message;
    } catch (_) {
      _notice = 'Lecture indisponible. Comparez ensemble le lieu, l’étape et la version de vos copies.';
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _show(MeetingCode code, bool share) => showDialog<void>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(
        share ? 'Rendez-vous sur place' : 'Même copie sur les deux appareils',
      ),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          spacing: 12,
          children: [
            if (share)
              SizedBox(
                width: 240,
                child: AspectRatio(
                  aspectRatio: 1,
                  child: CustomPaint(painter: QrPainter(code.text)),
                ),
              ),
            Text(code.place, style: Theme.of(ctx).textTheme.titleMedium),
            SelectableText(code.label),
            Text(
              'Code valable jusqu’à ${TimeOfDay.fromDateTime(DateTime.fromMillisecondsSinceEpoch(code.expires)).format(ctx)}.',
            ),
            const Text(
              'Aucun partage de position. Seul le serveur confirme la publication au groupe.',
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx),
          child: const Text('Fermer'),
        ),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) => ExpansionTile(
    tilePadding: EdgeInsets.zero,
    leading: const Icon(Icons.qr_code_rounded),
    title: const Text('Rendez-vous'),
    subtitle: const Text('Partager sur place'),
    children: [
      const Text(
        'Comparez vos copies du plan B, même sans réseau. Le code expire après 10 minutes.',
      ),
      FilledButton.tonalIcon(
        onPressed: _busy ? null : () => _open(false),
        icon: const Icon(Icons.qr_code),
        label: const Text('Afficher le code QR'),
      ),
      OutlinedButton.icon(
        onPressed: _busy ? null : () => _open(true),
        icon: const Icon(Icons.qr_code_scanner),
        label: const Text('Lire un rendez-vous'),
      ),
      if (_notice != null)
        Text(
          _notice!,
          style: TextStyle(color: Theme.of(context).colorScheme.tertiary),
        ),
    ],
  );
}
