import 'package:dio/dio.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'waitlist.dart';

String waitError(Object e) {
  if (e is DioException &&
      e.response?.statusCode == 409 &&
      e.response?.data is String) {
    return e.response!.data;
  }
  return 'Liste indisponible. Vérifiez votre connexion et actualisez.';
}

Future<bool> confirmWithdrawal(
  BuildContext context,
  String title,
  String action,
) async =>
    await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: Text(title),
        content: const Text(
          'La place éventuelle sera proposée à la prochaine personne compatible.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog),
            child: const Text('Annuler'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialog, true),
            child: Text(action),
          ),
        ],
      ),
    ) ??
    false;

class WaitManager extends StatefulWidget {
  final WaitStatus initial;
  final WaitRequest request;
  const WaitManager({super.key, required this.initial, required this.request});
  @override
  State<WaitManager> createState() => _WaitManagerState();
}

class _WaitManagerState extends State<WaitManager> {
  late WaitStatus data = widget.initial;
  late final people = TextEditingController(text: data.people?.toString());
  late final bikes = TextEditingController(text: data.bikes?.toString());
  late final minutes = TextEditingController(text: data.minutes.toString());
  bool busy = false;
  String? error;

  @override
  void dispose() {
    people.dispose();
    bikes.dispose();
    minutes.dispose();
    super.dispose();
  }

  Future<void> _send([WaitData? change]) async {
    if (busy) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final result = await widget.request(change);
      if (!mounted) return;
      if (!result.manager) {
        Navigator.pop(context);
        return;
      }
      if (change == null || change['action'] == 'limits') {
        people.text = result.people?.toString() ?? '';
        bikes.text = result.bikes?.toString() ?? '';
        minutes.text = result.minutes.toString();
      }
      setState(() => data = result);
      if (change != null) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            duration: const Duration(seconds: 2),
            content: Text(
              change['action'] == 'limits'
                  ? 'Limites enregistrées'
                  : 'Liste mise à jour',
            ),
          ),
        );
      }
    } catch (e) {
      if (mounted) setState(() => error = waitError(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  void _save() {
    final count = int.tryParse(people.text),
        vehicles = int.tryParse(bikes.text),
        duration = int.tryParse(minutes.text);
    if ([count, vehicles].any((n) => n != null && (n < 1 || n > 10000)) ||
        duration == null ||
        duration < 5 ||
        duration > 1440) {
      setState(
        () => error = 'Limites de 1 à 10 000. Délai de 5 à 1 440 minutes.',
      );
      return;
    }
    _send({
      'action': 'limits',
      'version': data.version,
      'people': count,
      'bikes': vehicles,
      'minutes': duration,
    });
  }

  Widget _input(
    TextEditingController controller,
    String label,
    IconData icon,
  ) => TextField(
    controller: controller,
    keyboardType: TextInputType.number,
    inputFormatters: [
      FilteringTextInputFormatter.digitsOnly,
      LengthLimitingTextInputFormatter(5),
    ],
    decoration: InputDecoration(
      prefixIcon: Icon(icon),
      labelText: label,
      border: const OutlineInputBorder(),
      hintText: controller == minutes ? '120' : 'Sans limite',
    ),
  );

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context), c = theme.colorScheme;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Inscriptions'),
        actions: [
          IconButton(
            onPressed: busy ? null : _send,
            icon: const Icon(Icons.refresh),
            tooltip: 'Actualiser la liste',
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            if (busy) const LinearProgressIndicator(),
            if (error != null)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Text(error!, style: TextStyle(color: c.error)),
              ),
            Expanded(
              child: AbsorbPointer(
                absorbing: busy,
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 36),
                  children: [
                    Text(
                      'Capacité de la sortie',
                      style: theme.textTheme.titleMedium,
                    ),
                    const SizedBox(height: 8),
                    Text(
                      '${data.registered} inscrits · ${data.motorcycles} motos · ${data.held} places réservées',
                      style: TextStyle(
                        color: c.secondary,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 12),
                    const Text(
                      'Les passagers comptent pour une personne et aucune moto supplémentaire. Laissez une limite vide pour la désactiver.',
                    ),
                    const SizedBox(height: 18),
                    _input(people, 'Personnes maximum', Icons.groups_outlined),
                    const SizedBox(height: 16),
                    _input(bikes, 'Motos maximum', Icons.two_wheeler_outlined),
                    const SizedBox(height: 16),
                    _input(
                      minutes,
                      'Délai de réponse (min)',
                      Icons.timelapse_outlined,
                    ),
                    const SizedBox(height: 10),
                    Text(
                      'Les nouvelles propositions expirent au plus tard au départ. Un rappel est envoyé avant chaque expiration.',
                      style: TextStyle(
                        fontSize: 13,
                        color: c.onPrimaryContainer,
                      ),
                    ),
                    const SizedBox(height: 16),
                    FilledButton(
                      onPressed: _save,
                      child: const Text('Enregistrer les limites'),
                    ),
                    const SizedBox(height: 24),
                    Text(
                      'Liste d’attente · ${data.waiting}',
                      style: theme.textTheme.titleMedium,
                    ),
                    const SizedBox(height: 8),
                    Text(
                      data.queue.isEmpty ? 'Aucune demande en attente.' : 'Les places vont aux premières demandes compatibles. Donner la priorité conserve les propositions en cours.',
                    ),
                    for (final item in data.queue) ...[
                      const SizedBox(height: 12),
                      Material(
                        color: c.primaryContainer,
                        borderRadius: BorderRadius.circular(18),
                        child: Padding(
                          padding: const EdgeInsets.all(14),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            spacing: 6,
                            children: [
                              Text(
                                item.name,
                                style: theme.textTheme.titleMedium,
                              ),
                              Text(item.label),
                              Text(
                                item.deadline != null
                                    ? 'Réservée jusqu’au ${item.until}'
                                    : item.priority
                                    ? 'Prioritaire'
                                    : 'Rang ${item.position}',
                                style: TextStyle(
                                  color: c.secondary,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              Wrap(
                                spacing: 8,
                                children: [
                                  if (item.deadline == null && !item.priority)
                                    TextButton(
                                      onPressed: () => _send({
                                        'action': 'first',
                                        'request': item.id,
                                      }),
                                      child: const Text('Donner la priorité'),
                                    ),
                                  if (item.deadline != null &&
                                      item.deadline! < data.start)
                                    TextButton(
                                      onPressed: () => _send({
                                        'action': 'extend',
                                        'request': item.id,
                                      }),
                                      child: const Text('Prolonger'),
                                    ),
                                  TextButton(
                                    onPressed: () async {
                                      if (await confirmWithdrawal(
                                            context,
                                            'Retirer ${item.name} de la liste ?',
                                            'Retirer',
                                          ) &&
                                          mounted) {
                                        _send({
                                          'action': 'remove',
                                          'request': item.id,
                                        });
                                      }
                                    },
                                    child: Text(
                                      'Retirer',
                                      style: TextStyle(color: c.error),
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
