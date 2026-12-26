import 'package:dio/dio.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:hollybike/shared/http/auth_interceptor.dart';
import 'package:hollybike/shared/http/dio_client.dart';
import 'package:hollybike/shared/widgets/app_toast.dart';
import 'package:hollybike/ui/widgets/menu/glass_popup_menu.dart';
import 'package:hollybike/ui/widgets/modal/ride_sheet.dart';
import 'package:material_ui/material_ui.dart';

enum ReportAction {
  event('event', 'Signaler cette sortie'),
  profile('user', 'Signaler ce profil'),
  photo('photo', 'Signaler cette photo');

  const ReportAction(this.kind, this.label);

  final String kind;
  final String label;

  PopupMenuItem<T> menuItem<T>(BuildContext context, T value) =>
      glassPopupMenuItem(
        value: value,
        icon: Icons.flag_outlined,
        label: label,
        color: Theme.of(context).colorScheme.onPrimary.withValues(alpha: .72),
      );

  Future<void> show(
    BuildContext context,
    int target, {
    required String targetLabel,
  }) async {
    final client = context.read<DioClient>();
    final auth = client.authPersistence;
    final session = (await auth?.currentSession.catchError((_) => null))?.key;
    if (!context.mounted) return;
    if (auth != null && session == null) {
      Toast.showErrorToast(context, 'Session indisponible. Reconnectez-vous.');
      return;
    }
    final sent = await showRideSheet<bool>(
      context: context,
      builder: (_) => _ReportSheet(
        title: label,
        target: targetLabel,
        submit: (reason) async {
          if (auth != null && (await auth.currentSession)?.key != session) {
            throw StateError('Session indisponible');
          }
          await client.dio.post(
            '/reports',
            data: {'kind': kind, 'target': target, 'reason': reason},
            options: Options(
              extra: {AuthInterceptor.sessionKey: ?session},
              receiveTimeout: const Duration(seconds: 15),
            ),
          );
        },
      ),
    );
    if (sent == true && context.mounted) {
      Toast.showSuccessToast(context, 'Signalement envoyé');
    }
  }
}

class _ReportSheet extends StatefulWidget {
  const _ReportSheet({
    required this.title,
    required this.target,
    required this.submit,
  });

  final String title;
  final String target;
  final Future<void> Function(String reason) submit;

  @override
  State<_ReportSheet> createState() => _ReportSheetState();
}

class _ReportSheetState extends State<_ReportSheet> {
  static const _reasons = {
    'harassment': 'Harcèlement ou intimidation',
    'inappropriate': 'Contenu violent, haineux ou sexuel',
    'privacy': 'Atteinte à la vie privée',
    'spam': 'Spam ou fraude',
    'other': 'Autre abus',
  };

  String? _reason;
  bool _sending = false;
  String? _error;

  Future<void> _send() async {
    final reason = _reason;
    if (_sending || reason == null) return;
    setState(() {
      _error = null;
      _sending = true;
    });
    try {
      await widget.submit(reason);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error is StateError
            ? 'Compte modifié. Rouvrez ce contenu avec le bon compte.'
            : 'Échec de l’envoi. Votre choix est conservé. Réessayez.';
        _sending = false;
      });
      return;
    }
    if (mounted) Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return PopScope(
      canPop: !_sending,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Flexible(
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  RideSheetHeader(
                    title: widget.title,
                    subtitle: widget.target,
                    icon: Icons.flag_outlined,
                  ),
                  const Text(
                    'Les administrateurs de votre association recevront ce signalement.',
                  ),
                  const SizedBox(height: 16),
                  Text('Motif', style: theme.textTheme.titleSmall),
                  const SizedBox(height: 8),
                  for (final entry in _reasons.entries)
                    RideSheetOption(
                      title: entry.value,
                      selected: _reason == entry.key,
                      trailing: Icon(
                        _reason == entry.key
                            ? Icons.radio_button_checked_rounded
                            : Icons.radio_button_unchecked_rounded,
                        color: _reason == entry.key
                            ? colors.secondary
                            : colors.onPrimaryContainer,
                      ),
                      onTap: _sending
                          ? null
                          : () => setState(() {
                              _reason = entry.key;
                              _error = null;
                            }),
                    ),
                  TextButton(
                    onPressed: _sending ? null : () => Navigator.pop(context),
                    child: const Text('Annuler'),
                  ),
                ],
              ),
            ),
          ),
          if (_error case final message?)
            Semantics(
              liveRegion: true,
              child: Text(
                message,
                style: theme.textTheme.bodySmall?.copyWith(color: colors.error),
              ),
            ),
          const SizedBox(height: 8),
          FilledButton(
            onPressed: _reason == null || _sending ? null : _send,
            child: Text(
              _sending ? 'Envoi en cours…' : 'Envoyer le signalement',
              textAlign: TextAlign.center,
            ),
          ),
        ],
      ),
    );
  }
}
