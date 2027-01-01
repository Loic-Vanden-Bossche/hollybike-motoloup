import 'package:flutter/services.dart';
import 'package:hollybike/ui/widgets/inputs/ride_switch.dart';
import 'package:material_ui/material_ui.dart';

import 'club_page.dart';

/// The feed is a private bearer link. Never accept a server-supplied origin.
Uri? calendarFeed(String host, String? path) {
  final base = Uri.tryParse(host);
  if (base == null ||
      !base.isScheme('https') ||
      base.host.isEmpty ||
      base.userInfo.isNotEmpty ||
      path == null ||
      !path.startsWith('/api/')) {
    return null;
  }
  final relative = Uri.tryParse(path);
  if (relative == null ||
      relative.hasAuthority ||
      relative.hasScheme ||
      !relative.path.startsWith('/api/') ||
      relative.hasFragment) {
    return null;
  }
  return base.resolveUri(relative);
}

class SubscriptionPage extends StatelessWidget {
  final ClubRequest request;
  final String host;
  const SubscriptionPage({
    super.key,
    required this.request,
    required this.host,
  });

  static Future<void> open(BuildContext context) => openClubPage(
    context,
    (api) => SubscriptionPage(
      request: api.at('/club/calendar'),
      host: api.session.host,
    ),
  );

  Future<void> _copy(BuildContext context, Uri link) async {
    try {
      await Clipboard.setData(ClipboardData(text: link.toString()));
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Lien privé copié. Collez-le dans votre agenda.'),
          ),
        );
      }
    } catch (_) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Copie impossible. Réessayez.')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) => ClubPage(
    title: 'Mes inscriptions',
    request: request,
    content: (data, submit) {
      final entries = rows(data, 'preview').take(3);
      final active = rows(data, 'subscriptions');
      final link = calendarFeed(host, data['path']);
      return ClubList(
        children: [
          ClubCard(
            'Synchroniser mon agenda',
            icon: Icons.calendar_month_outlined,
            highlighted: true,
            children: [
              Text(data['name'], style: Theme.of(context).textTheme.titleLarge),
              const Text(
                'Les noms et horaires de vos sorties suivront les reports et annulations. La fréquence de mise à jour dépend de votre agenda. Gardez les alertes du club pour les changements urgents.',
              ),
              const Text(
                'Pour une seule sortie, choisissez « Ajouter au calendrier » sur sa fiche.',
              ),
            ],
          ),
          if (link != null)
            ClubCard(
              'Votre lien privé',
              highlighted: true,
              children: [
                const Text(
                  'Copiez ce lien maintenant, puis ajoutez un calendrier depuis une URL dans votre agenda. Il ne sera plus affiché après actualisation.',
                ),
                FilledButton.icon(
                  onPressed: () => _copy(context, link),
                  icon: const Icon(Icons.copy_rounded),
                  label: const Text(
                    'Copier le lien privé',
                    textAlign: TextAlign.center,
                  ),
                ),
              ],
            )
          else if (data['path'] != null)
            const Text(
              'Lien non sécurisé. Révoquez cet abonnement et contactez le club.',
            ),
          ClubCard(
            'Prochains rendez-vous',
            children: [
              if (entries.isEmpty)
                const Text(
                  'Aucune inscription à venir. Les prochaines apparaîtront automatiquement.',
                ),
              for (final entry in entries)
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 4,
                  children: [
                    Text(
                      entry['name'],
                      style: Theme.of(context).textTheme.titleSmall,
                    ),
                    Text(clubDate(entry['start'])),
                  ],
                ),
              if (link == null)
                FilledButton.icon(
                  onPressed: () async {
                    if (await confirmClub(
                          context,
                          'Créer un abonnement ?',
                          'Toute personne disposant du lien pourra lire vos rendez-vous. Gardez le lien privé et révoquez-le si nécessaire.',
                          'S’abonner',
                        ) &&
                        context.mounted) {
                      await submit({'action': 'create'});
                    }
                  },
                  icon: const Icon(Icons.add_link_rounded),
                  label: Text(
                    active.isEmpty ? 'S’abonner' : 'Créer un autre lien',
                    textAlign: TextAlign.center,
                  ),
                ),
            ],
          ),
          if (active.isNotEmpty)
            ClubCard(
              'Abonnements actifs',
              children: [
                for (final item in active)
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        'Lien n° ${item['id']} · ${clubDate(item['created'])}',
                      ),
                      TextButton(
                        onPressed: () async {
                          if (await confirmClub(
                                context,
                                'Révoquer le lien n° ${item['id']} ?',
                                'Votre agenda ne recevra plus de données. Supprimez aussi les entrées déjà importées dans votre agenda.',
                                'Révoquer',
                                destructive: true,
                              ) &&
                              context.mounted) {
                            await submit({
                              'action': 'revoke',
                              'id': item['id'],
                            });
                          }
                        },
                        child: const Text('Révoquer le lien'),
                      ),
                    ],
                  ),
              ],
            ),
        ],
      );
    },
  );
}

class MembershipPage extends StatefulWidget {
  final ClubRequest Function(int year) forYear;
  const MembershipPage({super.key, required this.forYear});

  static Future<void> open(BuildContext context) => openClubPage(
    context,
    (api) =>
        MembershipPage(forYear: (year) => api.at('/club/season?year=$year')),
  );

  @override
  State<MembershipPage> createState() => _MembershipState();
}

class _MembershipState extends State<MembershipPage> {
  int year = DateTime.now().year;
  @override
  Widget build(BuildContext context) => ClubPage(
    key: ValueKey(year),
    title: 'Mon adhésion',
    request: widget.forYear(year),
    actions: [
      IconButton(
        tooltip: 'Saison précédente',
        icon: const Icon(Icons.chevron_left),
        onPressed: year > 2000 ? () => setState(() => year--) : null,
      ),
      IconButton(
        tooltip: 'Saison suivante',
        icon: const Icon(Icons.chevron_right),
        onPressed: year < 2100 ? () => setState(() => year++) : null,
      ),
    ],
    content: (data, submit) {
      final me = rows(
        data,
        'members',
      ).where((m) => m['member'] == data['me']).firstOrNull;
      final sections = rows(
        data,
        'sections',
      ).where((s) => me?['sections'].contains(s['id']) == true);
      final until = me?['until'] as int?;
      final expired =
          until != null && until <= DateTime.now().millisecondsSinceEpoch;
      return ClubList(
        children: [
          ClubCard(
            'Saison $year',
            icon: Icons.badge_outlined,
            highlighted: true,
            children: [
              Text(
                until == null
                    ? 'Adhésion à renseigner'
                    : expired
                    ? 'Adhésion échue'
                    : me?['renew'] == true
                    ? 'À renouveler bientôt'
                    : 'Adhésion active',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              if (until != null)
                Text('Échéance · ${clubDate(until, time: false)}'),
              const Text(
                'Pour renouveler votre adhésion, contactez le bureau. Votre compte et votre carnet personnel restent accessibles après l’échéance.',
              ),
            ],
          ),
          ClubCard(
            'Mes sections',
            children: [
              if (sections.isEmpty)
                const Text('Aucune section indiquée pour cette saison.'),
              for (final section in sections) Text(section['name']),
            ],
          ),
          if (me != null)
            ClubCard(
              'Rappels du club',
              children: [
                RideSwitch(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Recevoir les relances'),
                  subtitle: Text('Pour le renouvellement de la saison $year'),
                  value: me['enabled'] == true,
                  onChanged: (enabled) =>
                      submit({'action': 'preference', 'enabled': enabled}),
                ),
              ],
            ),
        ],
      );
    },
  );
}
