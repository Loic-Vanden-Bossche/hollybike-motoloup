import 'package:hollybike/ui/widgets/inputs/glass_input_decoration.dart';
import 'package:hollybike/ui/widgets/inputs/glass_picker_field.dart';
import 'package:hollybike/ui/widgets/inputs/ride_switch.dart';
import 'package:hollybike/ui/widgets/modal/ride_sheet.dart';
import 'package:material_ui/material_ui.dart';

import 'club_page.dart';

const _conflict =
    'Le binôme ou les places ont changé. Vérifiez la fiche avant de réessayer.';

class SaddlesPage extends StatelessWidget {
  final ClubRequest request;
  const SaddlesPage({super.key, required this.request});

  static String _journey(JsonMap listing) {
    final back = listing['back'];
    return '${listing['sector']} · Aller ${minuteText(listing['outbound'])} · ${back == null ? 'Sans retour' : 'Retour ${minuteText(back)}'}';
  }

  @override
  Widget build(BuildContext context) => ClubPage(
    title: 'Bourse aux selles',
    request: request,
    interval: const Duration(seconds: 15),
    conflict: _conflict,
    content: (data, submit) {
      final mine = data['mine'] as JsonMap?;
      final pair = data['pair'] as JsonMap?;
      final matches = rows(data, 'matches');
      final id = data['pairId'] as int?;
      final other = pair?['other'] as JsonMap?;
      final pilot = other == null
          ? data['canOffer'] == true
          : other['offer'] == false;
      final paired = pair?['state'] == 'confirmed';
      final accepted = pair?['state'] == 'accepted';
      Future<void> post(bool offer) async {
        final draft = await showRideSheet<JsonMap>(
          context: context,
          builder: (_) => _ListingForm(offer: offer),
        );
        if (draft != null && context.mounted) await submit(draft);
      }

      Future<void> agree(
        String action,
        String title,
        String description,
      ) async {
        if (await confirmClub(context, title, description, 'Confirmer') &&
            context.mounted) {
          await submit({'action': action, 'pairId': ?id});
        }
      }

      return ClubList(
        children: [
          if (pair != null && other != null) ...[
            ClubCard(
              paired
                  ? 'Binôme confirmé'
                  : accepted
                  ? 'Accord du pilote'
                  : 'Demande envoyée',
              icon: paired ? Icons.verified_outlined : Icons.handshake_outlined,
              highlighted: true,
              children: [
                Text(
                  other['name'],
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                Text(_journey(other)),
                if (mine != null) Text('Ma proposition · ${_journey(mine)}'),
                if (paired)
                  const Text(
                    'Vous êtes inscrits ensemble. Pour quitter la sortie, utilisez la fiche de la sortie.',
                  )
                else if (pilot && !accepted)
                  FilledButton(
                    onPressed: () => agree(
                      'accept',
                      'Donner mon accord ?',
                      '${other['name']} devra confirmer avant que la place soit attribuée.',
                    ),
                    child: const Text(
                      'Donner mon accord',
                      textAlign: TextAlign.center,
                    ),
                  )
                else if (!pilot && accepted)
                  FilledButton(
                    onPressed: () => agree(
                      'confirm',
                      'Confirmer avec ${other['name']} ?',
                      'Votre inscription comme passager sera confirmée si la place est toujours disponible.',
                    ),
                    child: const Text(
                      'Confirmer le binôme',
                      textAlign: TextAlign.center,
                    ),
                  )
                else
                  Text(
                    pilot
                        ? 'En attente de l’accord du passager.'
                        : 'En attente de l’accord du pilote.',
                  ),
              ],
            ),
            if (id != null)
              _PrivateChat(
                key: ValueKey(id),
                id: id,
                messages: rows(pair, 'messages'),
                submit: submit,
              ),
          ] else if (mine != null) ...[
            ClubCard(
              mine['offer'] ? 'Ma selle disponible' : 'Ma recherche',
              icon: Icons.two_wheeler,
              highlighted: true,
              children: [
                Text(_journey(mine)),
                const Text(
                  'Les horaires compatibles sont à une heure près, dans le même secteur, avec le même besoin de retour.',
                ),
              ],
            ),
            if (matches.isEmpty)
              const Text(
                'Aucune proposition compatible pour le moment. Votre annonce reste visible.',
              ),
            for (final match in matches)
              ClubCard(
                match['name'],
                icon: Icons.person_outline,
                children: [
                  Text(_journey(match)),
                  OutlinedButton(
                    onPressed: () async {
                      if (await confirmClub(
                            context,
                            'Échanger avec ${match['name']} ?',
                            'Seul ce binôme verra vos messages. La place reste à confirmer à deux.',
                            'Envoyer la demande',
                          ) &&
                          context.mounted) {
                        await submit({
                          'action': 'request',
                          'member': match['member'],
                        });
                      }
                    },
                    child: const Text('Échanger en privé'),
                  ),
                ],
              ),
          ] else
            ClubCard(
              'Faire route à deux',
              icon: Icons.two_wheeler,
              highlighted: true,
              children: [
                const Text(
                  'Indiquez le secteur de départ et les horaires. Convenez du rendez-vous en privé. La place est attribuée après vos deux accords.',
                ),
                if (data['canOffer'] == true)
                  FilledButton(
                    onPressed: () => post(true),
                    child: const Text('Proposer une selle'),
                  ),
                if (data['canSearch'] == true)
                  FilledButton(
                    onPressed: () => post(false),
                    child: const Text('Chercher une selle'),
                  ),
                if (data['canOffer'] != true && data['canSearch'] != true)
                  const Text(
                    'Aucune place à proposer. Une selle ouverte à tous ou un équipage existant empêche une nouvelle annonce.',
                  ),
              ],
            ),
          if (!paired && (mine != null || pair != null))
            TextButton(
              onPressed: () => agree(
                'cancel',
                pair != null ? 'Annuler l’échange ?' : 'Retirer mon annonce ?',
                pair != null
                    ? 'Le binôme ne sera pas confirmé.'
                    : 'Les autres membres ne verront plus votre proposition.',
              ),
              child: Text(
                pair != null ? 'Annuler l’échange' : 'Retirer mon annonce',
              ),
            ),
        ],
      );
    },
  );
}

class _ListingForm extends StatefulWidget {
  final bool offer;
  const _ListingForm({required this.offer});
  @override
  State<_ListingForm> createState() => _ListingState();
}

class _ListingState extends State<_ListingForm> {
  int outbound = 480, back = 1080;
  bool roundTrip = true;
  String sector = '';
  @override
  Widget build(BuildContext context) {
    final valid =
        sector.length >= 2 &&
        RegExp(r"\p{L}", unicode: true).hasMatch(sector) &&
        RegExp(r"^[\p{L} '\u2019-]+$", unicode: true).hasMatch(sector);
    return RideSheetForm(
      title: widget.offer ? 'Proposer une selle' : 'Chercher une selle',
      icon: Icons.two_wheeler,
      subtitle: 'Indiquez seulement une commune ou un quartier, sans adresse précise.',
      footer: FilledButton(
        onPressed: valid
            ? () => Navigator.pop(context, {
                'action': widget.offer ? 'offer' : 'search',
                'sector': sector,
                'outbound': outbound,
                if (roundTrip) 'back': back,
              })
            : null,
        child: const Text('Publier mon annonce', textAlign: TextAlign.center),
      ),
      children: [
        TextFormField(
          maxLength: 48,
          textInputAction: TextInputAction.done,
          textCapitalization: TextCapitalization.words,
          decoration:
              buildGlassInputDecoration(
                context,
                labelText: 'Secteur de départ',
              ).copyWith(
                errorText: sector.length >= 2 && !valid
                    ? 'Utilisez des lettres, espaces, apostrophes ou tirets.'
                    : null,
              ),
          onChanged: (s) => setState(() => sector = s.trim()),
        ),
        GlassPickerField(
          labelText: 'Aller',
          text: minuteText(outbound),
          icon: Icons.schedule_rounded,
          onTap: () async {
            FocusScope.of(context).unfocus();
            final value = await pickMinute(context, outbound);
            if (value != null && mounted) setState(() => outbound = value);
          },
        ),
        RideSwitch(
          contentPadding: EdgeInsets.zero,
          title: const Text('Retour ensemble'),
          value: roundTrip,
          onChanged: (value) => setState(() => roundTrip = value),
        ),
        if (roundTrip)
          GlassPickerField(
            labelText: 'Retour',
            text: minuteText(back),
            icon: Icons.schedule_rounded,
            onTap: () async {
              FocusScope.of(context).unfocus();
              final value = await pickMinute(context, back);
              if (value != null && mounted) setState(() => back = value);
            },
          ),
      ],
    );
  }
}

class WelcomePage extends StatelessWidget {
  final ClubRequest request;
  final DateTime start;
  const WelcomePage({super.key, required this.request, required this.start});

  static Future<void> open(BuildContext context, int event, DateTime start) =>
      openClubPage(
        context,
        (api) => WelcomePage(
          request: api.at('/events/$event/welcome'),
          start: start,
        ),
      );

  @override
  Widget build(BuildContext context) => ClubPage(
    title: 'Accueil au départ',
    request: request,
    interval: const Duration(seconds: 15),
    conflict: _conflict,
    content: (data, submit) {
      final waiting = rows(data, 'waiting');
      final partner = data['partner'] as JsonMap?;
      final id = data['pairId'] as int?;
      final requested = data['requested'] == true;
      final volunteer = data['volunteer'] == true;
      final first = data['first'] == true;
      Future<void> stop(String action, String title) async {
        if (await confirmClub(
              context,
              '$title ?',
              action == 'relay' || action == 'change'
                  ? 'La demande sera reproposée aux bénévoles. L’inscription est conservée.'
                  : 'Votre inscription à la sortie est conservée.',
              'Confirmer',
            ) &&
            context.mounted) {
          await submit({'action': action, 'pairId': ?id});
        }
      }

      return ClubList(
        children: [
          ClubCard(
            partner != null
                ? volunteer
                      ? 'Mon invité'
                      : 'Mon référent'
                : volunteer
                ? 'Mon rendez-vous'
                : first
                ? 'Première sortie'
                : 'Accueillir un membre',
            icon: Icons.waving_hand_outlined,
            highlighted: true,
            children: [
              if (partner != null)
                Text(
                  partner['name'],
                  style: Theme.of(context).textTheme.titleLarge,
                ),
              if (data['place'] case final String place) Text(place),
              if (data['time'] case final int time) Text(clubDate(time)),
              if (partner == null && !volunteer) ...[
                if (requested)
                  const Text(
                    'Demande envoyée. Vous restez inscrit même si aucun bénévole n’est disponible.',
                  )
                else if (first) ...[
                  const Text(
                    'Un bénévole peut vous retrouver avant le départ. Votre inscription est déjà confirmée.',
                  ),
                  FilledButton(
                    onPressed: () => submit({'action': 'request'}),
                    child: const Text(
                      'Demander un accueil',
                      textAlign: TextAlign.center,
                    ),
                  ),
                ],
                if (!requested) ...[
                  const Text(
                    'Fixez un point de rencontre et accueillez une personne pour sa première sortie.',
                  ),
                  FilledButton(
                    onPressed: () async {
                      final result = await showRideSheet<JsonMap>(
                        context: context,
                        builder: (_) => _WelcomeForm(start),
                      );
                      if (result != null && context.mounted) {
                        await submit(result);
                      }
                    },
                    child: const Text('Devenir référent'),
                  ),
                ],
              ],
            ],
          ),
          if (partner != null && id != null)
            _PrivateChat(
              key: ValueKey(id),
              id: id,
              messages: rows(data, 'messages'),
              submit: submit,
            ),
          if (partner != null)
            OutlinedButton(
              onPressed: () => volunteer
                  ? stop('relay', 'Proposer un relais')
                  : stop('change', 'Changer de référent'),
              child: Text(
                volunteer ? 'Proposer un relais' : 'Changer de référent',
                textAlign: TextAlign.center,
              ),
            ),
          if (volunteer && partner == null)
            ClubCard(
              'Demandes d’accueil',
              children: [
                if (waiting.isEmpty) const Text('Aucun membre en attente.'),
                for (final row in waiting)
                  OutlinedButton(
                    onPressed: () =>
                        submit({'action': 'accept', 'member': row['member']}),
                    child: Text(
                      'Accueillir ${row['name']}',
                      textAlign: TextAlign.center,
                    ),
                  ),
              ],
            ),
          if (volunteer || requested || partner != null)
            TextButton(
              onPressed: () => stop(
                'cancel',
                volunteer
                    ? 'Me retirer'
                    : requested && partner == null
                    ? 'Retirer ma demande'
                    : 'Continuer seul',
              ),
              child: Text(
                volunteer
                    ? 'Me retirer'
                    : requested && partner == null
                    ? 'Retirer ma demande'
                    : 'Continuer seul',
              ),
            ),
        ],
      );
    },
  );
}

class _WelcomeForm extends StatefulWidget {
  final DateTime start;
  const _WelcomeForm(this.start);
  @override
  State<_WelcomeForm> createState() => _WelcomeFormState();
}

class _WelcomeFormState extends State<_WelcomeForm> {
  String place = '';
  late DateTime time = widget.start.toLocal().subtract(
    const Duration(minutes: 15),
  );
  @override
  Widget build(BuildContext context) => RideSheetForm(
    title: 'Mon rendez-vous',
    icon: Icons.waving_hand_outlined,
    footer: FilledButton(
      onPressed: place.length >= 2
          ? () => Navigator.pop(context, {
              'action': 'volunteer',
              'place': place,
              'time': time.millisecondsSinceEpoch,
            })
          : null,
      child: const Text('Proposer cet accueil', textAlign: TextAlign.center),
    ),
    children: [
      TextFormField(
        maxLength: 80,
        textCapitalization: TextCapitalization.sentences,
        decoration: buildGlassInputDecoration(
          context,
          labelText: 'Lieu de rencontre',
        ),
        onChanged: (s) => setState(() => place = s.trim()),
      ),
      GlassPickerField(
        labelText: 'Rendez-vous',
        text: clubDate(time.millisecondsSinceEpoch),
        icon: Icons.schedule_rounded,
        onTap: () async {
          FocusScope.of(context).unfocus();
          final minute = await pickMinute(
            context,
            time.hour * 60 + time.minute,
          );
          if (minute == null || !mounted) return;
          final start = widget.start.toLocal();
          final candidate = DateTime(
            start.year,
            start.month,
            start.day,
            minute ~/ 60,
            minute % 60,
          );
          setState(() => time = candidate);
        },
      ),
    ],
  );
}

class _PrivateChat extends StatefulWidget {
  final int id;
  final List<JsonMap> messages;
  final ClubSubmit submit;
  const _PrivateChat({
    super.key,
    required this.id,
    required this.messages,
    required this.submit,
  });
  @override
  State<_PrivateChat> createState() => _ChatState();
}

class _ChatState extends State<_PrivateChat> {
  final text = TextEditingController();
  @override
  void dispose() {
    text.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final content = text.text.trim();
    if (content.isEmpty) return;
    if (await widget.submit({
          'action': 'message',
          'pairId': widget.id,
          'text': content,
        }) &&
        mounted) {
      text.clear();
    }
  }

  @override
  Widget build(BuildContext context) => ClubCard(
    'Échange privé',
    children: [
      const Text('Seul votre binôme voit ces messages.'),
      for (final msg in widget.messages)
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.secondary
                .withValues(alpha: .07),
            borderRadius: BorderRadius.circular(14),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 4,
            children: [
              Text(
                '${msg['name']} · ${clubDate(msg['at'])}',
                style: Theme.of(context).textTheme.labelMedium?.copyWith(
                  color: Theme.of(context).colorScheme.onPrimaryContainer,
                  fontWeight: FontWeight.w600,
                ),
              ),
              Text(msg['text']),
            ],
          ),
        ),
      TextField(
        controller: text,
        maxLines: 3,
        minLines: 1,
        maxLength: 500,
        textCapitalization: TextCapitalization.sentences,
        decoration: buildGlassInputDecoration(
          context,
          labelText: 'Mon message',
          suffixIcon: ValueListenableBuilder(
            valueListenable: text,
            builder: (_, value, _) => IconButton(
              tooltip: 'Envoyer',
              color: Theme.of(context).colorScheme.secondary,
              disabledColor: Theme.of(context).colorScheme.onPrimary
                  .withValues(alpha: .4),
              onPressed: value.text.trim().isEmpty ? null : _send,
              icon: const Icon(Icons.send_rounded),
            ),
          ),
        ),
      ),
    ],
  );
}
