import 'package:hollybike/app/holly_link.dart';
import 'package:hollybike/app/share_link.dart';
import 'package:hollybike/ui/widgets/inputs/glass_input_decoration.dart';
import 'package:hollybike/ui/widgets/modal/ride_sheet.dart';
import 'package:material_ui/material_ui.dart';

import '../types/event_status_state.dart';
import 'club_page.dart';

class DiscoveryRequests extends StatelessWidget {
  final ClubRequest request;
  final EventStatusState status;
  final String name;
  const DiscoveryRequests({
    super.key,
    required this.request,
    required this.name,
    required this.status,
  });

  @override
  Widget build(BuildContext context) => ClubPage(
    title: 'Demandes',
    request: request,
    interval: const Duration(seconds: 30),
    conflict: 'La demande ou les places ont changé. Vérifiez le quota avant de décider.',
    content: (data, submit) {
      final people = rows(data, 'requests');
      final pending = people.where((r) => r['state'] == 'pending');
      final accepted = people.where((r) => r['state'] == 'accepted');
      final others = people.where(
        (r) => !['pending', 'accepted'].contains(r['state']),
      );
      final active = status == EventStatusState.scheduled;
      final remaining = data['remaining'];
      final link = data['link'] as String?;
      final canInvite = canShareLink(context);
      return ClubList(
        children: [
          ClubCard(
            'Pass découverte',
            icon: Icons.confirmation_number_outlined,
            highlighted: true,
            children: [
              Text(name, style: Theme.of(context).textTheme.titleLarge),
              Text(
                [
                  '${pending.length} en attente',
                  if (remaining == null)
                    'Sans limite de places'
                  else
                    '$remaining place${remaining > 1 ? 's' : ''} restante${remaining > 1 ? 's' : ''}',
                ].join(' · '),
              ),
              const Text(
                'Le pass donne accès au programme de cette sortie. L’annuaire, les photos et les positions restent privés.',
              ),
            ],
          ),
          if (pending.isNotEmpty) const EventSectionTitle('À examiner'),
          for (final row in pending.followedBy(accepted))
            _RequestCard(
              key: ValueKey(row['id']),
              person: row,
              submit: submit,
              full: remaining != null && remaining < 1,
              status: status,
            ),
          if (active && (canInvite || link != null))
            ClubCard(
              'Invitation ponctuelle',
              children: [
                if ((data['rules'] as String?)?.isNotEmpty == true)
                  Text(data['rules']),
                if (link != null && canInvite)
                  OutlinedButton.icon(
                    onPressed: () => shareLink(
                      context,
                      Uri.https(
                        HollyLink.site,
                        '/discovery',
                      ).replace(fragment: 'discovery=$link'),
                    ),
                    icon: const Icon(Icons.share_outlined),
                    label: const Text(
                      'Partager le lien',
                      textAlign: TextAlign.center,
                    ),
                  ),
                if (canInvite)
                  TextButton(
                    onPressed: () async {
                      final rules = await _rules(
                        context,
                        data['rules'] ?? '',
                        link != null,
                      );
                      if (rules != null && context.mounted) {
                        await submit({'action': 'open', 'rules': rules});
                      }
                    },
                    child: Text(
                      link == null ? 'Créer un lien' : 'Renouveler le lien',
                    ),
                  ),
                if (link != null)
                  TextButton(
                    onPressed: () async {
                      if (await confirmClub(
                            context,
                            'Fermer les demandes ?',
                            'Les demandes déjà reçues et les pass accordés restent disponibles.',
                            'Fermer le lien',
                            destructive: true,
                          ) &&
                          context.mounted) {
                        await submit({'action': 'close'});
                      }
                    },
                    child: const Text('Fermer les demandes'),
                  ),
              ],
            ),
          if (people.isEmpty)
            const Text(
              'Aucune demande reçue. Les demandes de pass apparaîtront ici.',
            ),
          if (others.isNotEmpty)
            ClubCard(
              'Historique',
              children: [
                for (final r in others)
                  Text(
                    '${r['name']} · ${switch (r['state']) {
                      'refused' => 'Refusé',
                      'revoked' => 'Révoqué',
                      'linked' => 'Adhésion rattachée',
                      _ => 'Clos',
                    }}',
                  ),
              ],
            ),
        ],
      );
    },
  );

  Future<String?> _rules(BuildContext context, String initial, bool renew) {
    var text = initial;
    return showRideSheet<String>(
      context: context,
      builder: (sheet) => SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 12,
          children: [
            const RideSheetHeader(
              title: 'Invitation ponctuelle',
              icon: Icons.link_rounded,
            ),
            Text(
              renew ? 'Le nouveau lien remplacera immédiatement le précédent.' : 'Le club valide chaque demande. Les règles seront visibles avant la demande.',
            ),
            TextFormField(
              initialValue: initial,
              maxLength: 500,
              minLines: 3,
              maxLines: 6,
              onChanged: (value) => text = value,
              decoration: buildGlassInputDecoration(
                sheet,
                labelText: 'Règles de la sortie',
              ),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(sheet, text.trim()),
              child: Text(renew ? 'Renouveler le lien' : 'Créer le lien'),
            ),
          ],
        ),
      ),
    );
  }
}

class _RequestCard extends StatelessWidget {
  final JsonMap person;
  final EventStatusState status;
  final bool full;
  final ClubSubmit submit;
  const _RequestCard({
    super.key,
    required this.person,
    required this.status,
    required this.full,
    required this.submit,
  });

  @override
  Widget build(BuildContext context) {
    final pending = person['state'] == 'pending';
    final name = person['name'];
    final attended = person['attended'] == true;
    final active = status == EventStatusState.scheduled;
    Future<void> act(String action, String title, String message) async {
      if (await confirmClub(
            context,
            '$title · $name ?',
            message,
            title,
            destructive: action == 'revoke' || action == 'refuse',
          ) &&
          context.mounted) {
        await submit({'action': action, 'request': person['id']});
      }
    }

    return ClubCard(
      name,
      icon: pending ? Icons.person_outline : Icons.verified_outlined,
      children: [
        Text(
          pending
              ? 'Demande en attente'
              : attended
              ? 'Présence confirmée'
              : 'Pass accordé',
        ),
        if (pending && active) ...[
          if (full)
            const Text('Il faut libérer une place avant de donner un pass.'),
          Wrap(
            spacing: 8,
            children: [
              FilledButton(
                onPressed: full
                    ? null
                    : () => act(
                        'accept',
                        'Accepter',
                        'Une place sera réservée à cette personne.',
                      ),
                child: const Text('Accepter'),
              ),
              TextButton(
                onPressed: () => act(
                  'refuse',
                  'Refuser',
                  'Cette personne ne pourra plus utiliser cette demande.',
                ),
                child: const Text('Refuser'),
              ),
            ],
          ),
        ] else if (!pending) ...[
          if (!attended &&
              (status == EventStatusState.now ||
                  status == EventStatusState.finished))
            FilledButton(
              onPressed: () => act(
                'attend',
                'Pointer',
                'Confirmez que cette personne était au départ.',
              ),
              child: const Text('Pointer la présence'),
            ),
          if (status != EventStatusState.canceled)
            TextButton(
              onPressed: () => act(
                'revoke',
                'Révoquer',
                'La personne perdra l’accès à cette sortie.',
              ),
              child: const Text('Révoquer le pass'),
            ),
        ],
      ],
    );
  }
}
