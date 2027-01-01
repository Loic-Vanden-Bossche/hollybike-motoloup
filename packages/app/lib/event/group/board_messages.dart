import 'package:hollybike/ui/widgets/inputs/ride_switch.dart';
import 'package:hollybike/ui/widgets/modal/glass_confirmation_dialog.dart';
import 'package:intl/intl.dart';
import 'package:hollybike/ui/widgets/menu/glass_popup_menu.dart';
import 'package:material_ui/material_ui.dart';

import '../widgets/event_workspace.dart';
import 'board_editor.dart';
import 'outing_board.dart';
import 'ride_group.dart';

class BoardMessages extends StatelessWidget {
  final OutingBoard data;
  final BoardSave save;
  const BoardMessages({super.key, required this.data, required this.save});

  @override
  Widget build(BuildContext context) => ListView.separated(
    physics: const AlwaysScrollableScrollPhysics(),
    padding: const EdgeInsets.all(14),
    itemCount: data.posts.isEmpty ? 2 : data.posts.length + 1,
    separatorBuilder: (_, _) => const SizedBox(height: 12),
    itemBuilder: (_, index) {
      if (index == 0) {
        return RideSwitch(
          contentPadding: EdgeInsets.zero,
          title: const Text('Alertes du groupe'),
          subtitle: Text(
            data.group.live
                ? 'Consultez les messages à l’arrêt.'
                : 'Pour cette sortie uniquement',
          ),
          value: !data.muted,
          onChanged: (value) async {
            if (!value) {
              final accepted = await showGlassConfirmationDialog(
                context: context,
                title: 'Couper les alertes du groupe ?',
                message: 'Vous ne recevrez plus les alertes des messages, des demandes d’assistance, des regroupements et du plan B de cette sortie. Les changements d’horaire restent actifs.',
                confirmLabel: 'Couper les alertes',
              );
              if (!context.mounted || accepted != true) return;
            }
            await save({'action': 'mute', 'value': !value});
          },
        );
      }
      if (data.posts.isEmpty) {
        return const EventPanel(
          child: Text(
            'Aucun message pour le moment. Lancez une discussion ou proposez un sondage aux inscrits.',
          ),
        );
      }
      final post = data.posts[index - 1];
      return _PostCard(
        key: ValueKey((post.id, post.version)),
        post: post,
        group: data.group,
        save: save,
      );
    },
  );
}

class _PostCard extends StatelessWidget {
  final BoardPost post;
  final RideGroup group;
  final BoardSave save;
  const _PostCard({
    super.key,
    required this.post,
    required this.group,
    required this.save,
  });

  Future<void> _act(BuildContext context, String action) async {
    if (action == 'edit') {
      await composePost(context, group, save, post: post);
    } else if (action == 'delete') {
      if (await showGlassConfirmationDialog(
                context: context,
                title: 'Supprimer ce message ?',
                message:
                    'Le message de ${post.name} et ses réponses seront retirés pour tous les inscrits.',
                destructiveConfirm: true,
                confirmLabel: 'Supprimer',
              ) ==
              true &&
          context.mounted) {
        await save(post.change(action));
      }
    } else if (action == 'pin') {
      await save({...post.change(action), 'value': !post.pinned});
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final accent = theme.colorScheme.secondary;
    final mine = post.author == group.self;
    final manager = group.me.organizer;
    final liked = post.likes.contains(group.self);
    final time = DateFormat('dd/MM · HH:mm')
        .format(DateTime.fromMillisecondsSinceEpoch(post.at));
    final labels = [
      if (post.pinned) 'Épinglé',
      if (post.announcement) 'Annonce',
      if (post.options.isNotEmpty) 'Sondage',
      if (post.branch != null)
        post.branch == group.me.branch
            ? 'Mon départ'
            : 'Départ n° ${post.branch}'
      else
        ridePaces[post.pace] ?? 'Tous les inscrits',
    ];
    return EventPanel(
      highlighted: post.announcement || post.pinned,
      child: Column(
        spacing: 10,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            spacing: 8,
            children: [
              Icon(
                post.pinned
                    ? Icons.push_pin_outlined
                    : post.announcement
                    ? Icons.campaign_outlined
                    : Icons.chat_bubble_outline_rounded,
                color: accent,
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(post.name, style: theme.textTheme.titleSmall),
                    Text(
                      post.version > 1
                          ? '$time · Version ${post.version}'
                          : time,
                      style: theme.textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
              if (manager || mine)
                GlassPopupMenuButton<String>(
                  tooltip: 'Options du message',
                  onSelected: (a) => _act(context, a),
                  itemBuilder: (_) => [
                    if (mine)
                      glassPopupMenuItem(
                        value: 'edit',
                        label: 'Modifier',
                        icon: Icons.edit_rounded,
                      ),
                    if (manager)
                      glassPopupMenuItem(
                        value: 'pin',
                        label: post.pinned ? 'Désépingler' : 'Épingler',
                        icon: post.pinned
                            ? Icons.push_pin_rounded
                            : Icons.push_pin_outlined,
                      ),
                    glassPopupMenuItem(
                      value: 'delete',
                      label: 'Supprimer',
                      icon: Icons.delete_rounded,
                      color: theme.colorScheme.error,
                    ),
                  ],
                ),
            ],
          ),
          Text(
            labels.join(' · '),
            style: theme.textTheme.labelLarge?.copyWith(color: accent),
          ),
          Text(post.text),
          for (final (i, label) in post.options.indexed)
            OutlinedButton(
              onPressed: () => save({
                ...post.change('vote'),
                'choice': post.choice == i ? -1 : i,
              }),
              child: Row(
                spacing: 8,
                children: [
                  Icon(
                    post.choice == i
                        ? Icons.check_circle
                        : Icons.radio_button_unchecked_rounded,
                    size: 19,
                  ),
                  Expanded(child: Text(label)),
                  Text('${post.votes[i]}'),
                ],
              ),
            ),
          if (post.choice != null)
            Text(
              'Touchez votre choix pour retirer votre vote.',
              style: theme.textTheme.bodySmall,
            ),
          if (post.required && post.concerns(group.me))
            if (post.confirmed.contains(group.self))
              Text(
                'Lecture confirmée · Version ${post.version}',
                style: theme.textTheme.labelLarge,
              )
            else
              FilledButton.icon(
                onPressed: () => save(post.change('confirm')),
                icon: const Icon(Icons.done_all_rounded),
                label: Text('J’ai lu la version ${post.version}'),
              ),
          if (post.required && manager) _confirmations(context),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: () => save({...post.change('like'), 'value': !liked}),
              icon: Icon(
                liked ? Icons.favorite_rounded : Icons.favorite_border_rounded,
              ),
              label: Text('J’aime · ${post.likes.length}'),
            ),
          ),
        ],
      ),
    );
  }

  Widget _confirmations(BuildContext context) {
    final targets = group.members.where(post.concerns);
    final pending = targets
        .where((m) => !post.confirmed.contains(m.id))
        .toList();
    final count = targets.length - pending.length;
    return Column(
      spacing: 6,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        LinearProgressIndicator(
          value: targets.isEmpty ? 0 : count / targets.length,
        ),
        Text('Lecture confirmée · $count sur ${targets.length}'),
        if (pending.isNotEmpty) ...[
          Text(
            'En attente · ${pending.map((m) => m.name).join(', ')}',
            style: Theme.of(context).textTheme.bodySmall,
          ),
          OutlinedButton.icon(
            onPressed: () => save(post.change('remind')),
            icon: const Icon(Icons.notifications_active_outlined),
            label: const Text('Relancer les personnes en attente'),
          ),
        ],
      ],
    );
  }
}
