import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:hollybike/auth/bloc/auth_bloc.dart';
import 'package:hollybike/shared/http/dio_client.dart';
import 'package:hollybike/theme/holly_theme.dart';
import 'package:hollybike/ui/widgets/inputs/ride_switch.dart';
import 'package:hollybike/ui/widgets/modal/ride_sheet.dart';
import 'package:material_ui/material_ui.dart';

import '../bloc/event_details_bloc/event_details_bloc.dart';
import '../bloc/event_details_bloc/event_details_event.dart';
import '../bloc/event_details_bloc/event_details_state.dart';
import '../services/event/event_repository.dart';
import '../types/minimal_event.dart';
import '../types/event_status_state.dart';
import '../member/club_page.dart';
import '../member/pairs.dart';
import 'management.dart';
import 'waitlist.dart';

class RideRegistration extends StatelessWidget {
  final int event;
  final Widget Function(bool managed)? roster;
  final bool fromOffer;
  const RideRegistration({
    super.key,
    required this.event,
    this.roster,
    this.fromOffer = false,
  });

  static Future<void> openSaddles(BuildContext context, int event) async {
    final bloc = context.read<EventDetailsBloc>();
    final session = context.read<AuthBloc>().state.authSession?.key;
    final details = bloc.state.eventDetails;
    if (details == null ||
        details.event.id != event ||
        details.event.activity != 'moto' ||
        details.event.status != EventStatusState.scheduled) {
      return;
    }
    final repo = context.read<EventRepository?>();
    final auth = context.read<AuthBloc>();
    var changed = false;
    await openClubPage(context, (api) {
      final query = api.at('/events/$event/saddles');
      return SaddlesPage(
        request: ([change]) async {
          final result = await query(change);
          if (result['joined'] != details.isParticipating) changed = true;
          return result;
        },
      );
    });
    if (!changed || auth.state.authSession?.key != session || bloc.isClosed) {
      return;
    }
    bloc.add(LoadEventDetails());
    try {
      await repo?.refreshEvents('participating');
    } catch (_) {
      // The event details are refreshed independently of the agenda.
    }
  }

  static void open(BuildContext context, int event, {bool fromOffer = false}) {
    final bloc = context.read<EventDetailsBloc>();
    final details = bloc.state.eventDetails;
    if (details == null || details.event.id != event) return;
    final session = context.read<AuthBloc?>()?.state.authSession?.key;
    final unavailable = switch (details.event.status) {
      EventStatusState.canceled => 'Cette sortie a été annulée.',
      EventStatusState.finished => 'Cette sortie est terminée.',
      EventStatusState.pending when fromOffer =>
        'Les inscriptions ne sont pas ouvertes.',
      _ => null,
    };
    showRideSheet<void>(
      context: context,
      builder: (sheet) {
        if (sheet.select((AuthBloc? b) => b?.state.authSession?.key) !=
            session) {
          return const RideSheetHeader(title: 'Compte modifié');
        }
        return BlocProvider.value(
          value: bloc,
          child: ListView(
            shrinkWrap: true,
            padding: EdgeInsets.zero,
            children: [
              RideSheetHeader(
                title: 'Mon inscription',
                subtitle: details.event.name,
                icon: Icons.confirmation_number_outlined,
              ),
              if (unavailable != null)
                Text(unavailable)
              else
                RideRegistration(event: event, fromOffer: fromOffer),
            ],
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final session = context.select((AuthBloc? b) => b?.state.authSession?.key);
    final client = context.read<DioClient?>();
    if (session == null || client == null) {
      return roster?.call(false) ?? const Text('Connexion requise.');
    }
    final bloc = context.read<EventDetailsBloc>();
    final details = bloc.state.eventDetails;
    final motorcycle = details?.event.activity == 'moto';
    return RegistrationPanel(
      motorcycle: motorcycle,
      onSaddles:
          motorcycle && details?.event.status == EventStatusState.scheduled
          ? () => openSaddles(context, event)
          : null,
      key: ValueKey((session, event)),
      request: WaitlistApi(client, session, event).call,
      onStatus: (status) {
        final mine = status.mine;
        context.read<EventRepository?>()?.updateRegistration(
          event,
          status.joined
              ? EventRegistration.joined
              : mine == null
              ? null
              : mine.deadline == null
              ? EventRegistration.waiting
              : EventRegistration.offered,
          offerDeadline: mine?.deadline,
        );
      },
      roster: roster,
      fromOffer: fromOffer,
      join: ({pilot, offer}) async {
        if (bloc.isClosed ||
            bloc.state is EventOperationInProgress ||
            context.read<AuthBloc>().state.authSession?.key != session) {
          return false;
        }
        final result = bloc.stream.firstWhere(
          (s) => s is EventOperationSuccess || s is EventOperationFailure,
        );
        bloc.add(JoinEvent(pilot: pilot, offer: offer));
        final success = await result is EventOperationSuccess;
        if (success &&
            roster == null &&
            context.mounted &&
            ModalRoute.isCurrentOf(context) == true) {
          Navigator.pop(context);
        }
        return success;
      },
    );
  }
}

class RegistrationPanel extends StatefulWidget {
  final WaitRequest request;
  final JoinSeat join;
  final bool motorcycle;
  final Future<void> Function()? onSaddles;
  final ValueChanged<WaitStatus>? onStatus;
  final bool fromOffer;
  final Widget Function(bool managed)? roster;
  const RegistrationPanel({
    super.key,
    required this.request,
    required this.join,
    this.motorcycle = true,
    this.onSaddles,
    this.onStatus,
    this.fromOffer = false,
    this.roster,
  });
  @override
  State<RegistrationPanel> createState() => _RegistrationPanelState();
}

class _RegistrationPanelState extends State<RegistrationPanel>
    with WidgetsBindingObserver {
  WaitStatus? data;
  bool busy = false;
  int? pilot;
  String? error, notice;
  int revision = 0;
  Timer? timer, expiration;
  bool expired = false;
  bool active = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _load();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    timer?.cancel();
    expiration?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    active = state == AppLifecycleState.resumed;
    timer?.cancel();
    if (active) _load();
  }

  // Use the server clock. Even a failed refresh or a dialog on top must
  // not leave confirmation enabled after the deadline.
  void _watchDeadline(WaitStatus status) {
    final deadline = status.mine?.deadline;
    // A reply sent before the deadline can arrive after it. Keep the original
    // timer (or its expired state) while the same offer is still reported.
    if (deadline != null &&
        deadline == data?.mine?.deadline &&
        status.mine?.id == data?.mine?.id &&
        status.start == data?.start &&
        status.now < deadline &&
        !status.closed) {
      return;
    }
    expiration?.cancel();
    expired = false;
    if (deadline == null) return;
    final remaining =
        (deadline < status.start ? deadline : status.start) - status.now;
    expired = remaining <= 0;
    if (expired) return;
    expiration = Timer(Duration(milliseconds: remaining), () {
      setState(() => expired = true);
      if (active) _load(silent: true);
    });
  }

  void _schedule() {
    timer?.cancel();
    if (!active || data?.enabled != true || data!.closed) return;
    timer = Timer(const Duration(seconds: 30), () {
      if (ModalRoute.of(context)?.isCurrent == false) {
        _schedule();
      } else {
        _load(silent: true);
      }
    });
  }

  Future<void> _load({WaitData? change, bool silent = false}) async {
    if (busy) return;
    // A user action supersedes a slower background refresh.
    final request = ++revision;
    if (!silent) {
      setState(() {
        busy = true;
        error = null;
        notice = null;
      });
    }
    try {
      final result = await widget.request(change);
      if (!mounted || request != revision) return;
      widget.onStatus?.call(result);
      _watchDeadline(result);
      setState(() {
        final previous = data?.mine;
        if (change?['action'] == 'withdraw') {
          notice = previous?.deadline == null
              ? 'Vous avez quitté la liste d’attente.'
              : 'Vous avez décliné la place.';
        } else if (result.joined || result.mine?.deadline != null) {
          notice = null;
        } else if (result.mine != null) {
          notice =
              (widget.fromOffer && data == null || previous?.deadline != null)
              ? 'La place n’est plus réservée. Vous êtes sur la liste d’attente.'
              : null;
        } else if (change == null &&
            (previous != null || widget.fromOffer && notice == null)) {
          notice =
              previous?.deadline != null && previous!.deadline! <= result.now
              ? 'La proposition a expiré. Votre place a été libérée.'
              : widget.fromOffer
              ? 'La proposition a expiré ou a été retirée. Vous n’êtes pas inscrit.'
              : 'Votre demande n’est plus sur la liste.';
        }
        data = result;
        // A missing seat is not consent to register as a driver.
        if (result.joined || result.mine != null) pilot = null;
        error = null;
      });
    } catch (e) {
      if (mounted && request == revision) setState(() => error = waitError(e));
    } finally {
      if (mounted && request == revision) {
        setState(() => busy = false);
        _schedule();
      }
    }
  }

  Future<void> _join({int? offer}) async {
    if (busy || (offer != null && (expired || data?.mine?.id != offer))) return;
    revision++;
    setState(() => busy = true);
    var success = false;
    try {
      success = await widget.join(
        pilot: offer == null ? pilot : null,
        offer: offer,
      );
    } catch (_) {
      success = false;
    } finally {
      if (mounted) {
        setState(() => busy = false);
        await _load();
        if (!success && mounted) {
          setState(
            () => error =
                'Inscription non confirmée. Vérifiez les places disponibles.',
          );
        }
      }
    }
  }

  Future<void> _selectPilot(WaitStatus status) async {
    final choice = await showRideSheet<int>(
      context: context,
      builder: (sheet) => ListView(
        shrinkWrap: true,
        padding: EdgeInsets.zero,
        children: [
          const RideSheetHeader(
            title: 'Choisir ma place',
            icon: Icons.groups_rounded,
          ),
          for (final option in {0: 'Avec ma moto', ...status.pilots}.entries)
            RideSheetOption(
              icon: option.key == 0
                  ? Icons.two_wheeler
                  : Icons.airline_seat_recline_normal,
              title: option.key == 0 ? option.value : 'Avec ${option.value}',
              subtitle: option.key == 0 ? 'Pilote' : 'Passager',
              selected: option.key == (pilot ?? 0),
              onTap: () => Navigator.pop(sheet, option.key),
            ),
        ],
      ),
    );
    if (!mounted || choice == null) return;
    setState(() => pilot = choice == 0 ? null : choice);
  }

  Future<void> _manage() async {
    timer?.cancel();
    final auth = context.read<AuthBloc?>();
    final session = auth?.state.authSession?.key;
    final nav = Navigator.of(context), origin = ModalRoute.of(context);
    final page = WaitManager(initial: data!, request: widget.request);
    await nav.push<void>(
      MaterialPageRoute(
        builder: (_) => auth == null
            ? page
            : BlocListener<AuthBloc, AuthState>(
                bloc: auth,
                listenWhen: (_, s) => s.authSession?.key != session,
                listener: (_, _) =>
                    nav.popUntil((r) => r == origin || r.isFirst),
                child: page,
              ),
      ),
    );
    if (mounted) await _load();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context), c = theme.colorScheme;
    final d = data;
    final mine = d?.mine;
    final managed = d == null || d.enabled || pilot != null;
    final seatLost = pilot != null && d?.pilots.containsKey(pilot) != true;
    final full = d?.full(pilot) == true;
    final offer = mine?.deadline != null && !expired;
    final closed = d != null && d.closed && (d.enabled || widget.fromOffer);
    final tone = offer ? c.copper : c.secondary;
    final standalone = widget.roster == null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 10,
      children: [
        if (d == null && busy) const LinearProgressIndicator(),
        if (notice != null)
          Semantics(
            liveRegion: true,
            child: Text(notice!, style: TextStyle(color: c.tertiary)),
          ),
        if (error != null)
          TextButton.icon(
            onPressed: _load,
            icon: const Icon(Icons.refresh),
            label: Text(error!),
          ),
        if (d != null && (managed || standalone))
          Material(
            color: c.primaryContainer,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(20),
              side: BorderSide(color: tone.withValues(alpha: .38)),
            ),
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: 10,
                children: [
                  Row(
                    children: [
                      Icon(
                        offer
                            ? Icons.confirmation_number_outlined
                            : Icons.groups_outlined,
                        color: tone,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: AnimatedSwitcher(
                          duration: Duration(
                            milliseconds:
                                MediaQuery.disableAnimationsOf(context)
                                ? 0
                                : 200,
                          ),
                          child: Align(
                            key: ValueKey((mine?.id, offer, full)),
                            alignment: Alignment.centerLeft,
                            child: Text(
                              d.joined && widget.fromOffer
                                  ? 'Inscription confirmée'
                                  : closed
                                  ? 'Inscriptions closes'
                                  : expired
                                  ? 'La proposition a expiré'
                                  : offer
                                  ? 'Place à confirmer'
                                  : mine != null
                                  ? 'Liste d’attente · rang ${mine.position}'
                                  : d.joined
                                  ? 'Inscriptions'
                                  : seatLost
                                  ? 'Place passager indisponible'
                                  : full
                                  ? (d.peopleFull
                                        ? 'Sortie complète'
                                        : 'Quota de motos atteint')
                                  : 'Places disponibles',
                              style: theme.textTheme.titleMedium,
                            ),
                          ),
                        ),
                      ),
                      IconButton(
                        onPressed: busy ? null : _load,
                        tooltip: 'Actualiser les places',
                        icon: const Icon(Icons.refresh, size: 20),
                      ),
                    ],
                  ),
                  RegistrationCapacity(d),
                  if (expired)
                    const Text(
                      'Cette place ne peut plus être confirmée. Actualisez pour vérifier votre inscription.',
                    )
                  else if (mine != null && !closed) ...[
                    Text(
                      mine.pilot == null
                          ? 'Avec ma moto'
                          : 'En passager avec ${mine.pilot}',
                      style: TextStyle(color: c.onPrimaryContainer),
                    ),
                    if (offer) ...[
                      Text(
                        'Confirmez avant le ${mine.until}',
                        style: theme.textTheme.titleSmall?.copyWith(
                          color: tone,
                        ),
                      ),
                      FilledButton(
                        onPressed: busy ? null : () => _join(offer: mine.id),
                        child: const Text('Confirmer ma place'),
                      ),
                    ] else
                      const Text(
                        'Vous recevrez une proposition dès qu’une place compatible se libère.',
                      ),
                    TextButton(
                      onPressed: busy
                          ? null
                          : () async {
                              if (await confirmWithdrawal(
                                    context,
                                    offer
                                        ? 'Décliner la place ?'
                                        : 'Quitter la liste ?',
                                    offer ? 'Décliner' : 'Quitter',
                                  ) &&
                                  mounted &&
                                  !expired &&
                                  data?.mine?.id == mine.id &&
                                  data?.mine?.deadline == mine.deadline) {
                                await _load(
                                  change: {
                                    'action': 'withdraw',
                                    'request': mine.id,
                                  },
                                );
                              }
                            },
                      child: Text(offer ? 'Décliner' : 'Quitter la liste'),
                    ),
                  ] else if (!d.joined && !closed) ...[
                    if (widget.motorcycle &&
                        (d.pilots.isNotEmpty || seatLost)) ...[
                      if (seatLost)
                        Semantics(
                          liveRegion: true,
                          child: Text(
                            'Cette selle n’est plus disponible. ${d.pilots.isEmpty ? 'Attendez une autre selle ou choisissez de venir avec votre moto.' : 'Choisissez une autre selle ou votre moto.'}',
                            style: TextStyle(color: c.tertiary),
                          ),
                        )
                      else
                        Text(
                          pilot == null
                              ? 'Avec ma moto'
                              : 'Avec ${d.pilots[pilot]}',
                          style: theme.textTheme.titleSmall,
                        ),
                      OutlinedButton.icon(
                        onPressed: busy ? null : () => _selectPilot(d),
                        icon: const Icon(
                          Icons.airline_seat_recline_normal,
                          size: 18,
                        ),
                        label: Text(
                          pilot != null
                              ? 'Changer de place'
                              : d.pilots.length == 1
                              ? '1 selle disponible'
                              : '${d.pilots.length} selles disponibles',
                        ),
                      ),
                    ],
                    if (!seatLost && full)
                      Text(
                        '${d.waiting} en attente · ${d.responseTime} pour confirmer au maximum',
                        style: TextStyle(color: c.onPrimaryContainer),
                      ),
                    if (!seatLost)
                      FilledButton(
                        onPressed: busy
                            ? null
                            : () => full
                                  ? _load(
                                      change: {
                                        'action': 'queue',
                                        'pilot': ?pilot,
                                      },
                                    )
                                  : _join(),
                        child: Text(
                          full
                              ? 'Rejoindre la liste d’attente'
                              : pilot == null
                              ? 'Rejoindre'
                              : 'Rejoindre comme passager',
                        ),
                      ),
                  ] else if (widget.motorcycle &&
                      d.joined &&
                      d.seatOpen &&
                      !d.canOfferSeat)
                    const Text('Une demande est en cours pour votre selle.')
                  else if (widget.motorcycle &&
                      d.joined &&
                      d.canOfferSeat &&
                      !d.closed &&
                      d.enabled)
                    RideSwitch(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Proposer ma selle'),
                      subtitle: const Text(
                        'Un membre peut s’inscrire avec vous comme passager.',
                      ),
                      value: d.seatOpen,
                      onChanged: busy
                          ? null
                          : (open) =>
                                _load(change: {'action': 'seat', 'open': open}),
                    ),
                ],
              ),
            ),
          ),
        if (d != null &&
            widget.motorcycle &&
            widget.onSaddles != null &&
            !d.closed &&
            mine == null)
          if (d.seatOpen)
            const Text(
              'Désactivez « Proposer ma selle » pour choisir votre binôme dans la bourse aux selles.',
            )
          else
            OutlinedButton.icon(
              onPressed: busy
                  ? null
                  : () async {
                      await widget.onSaddles!();
                      if (mounted) await _load();
                    },
              icon: const Icon(Icons.handshake_outlined),
              label: const Text(
                'Bourse aux selles',
                textAlign: TextAlign.center,
              ),
            ),
        if (!standalone) widget.roster!(managed),
        if (d?.manager == true && !d!.closed)
          OutlinedButton.icon(
            onPressed: busy ? null : _manage,
            icon: const Icon(Icons.tune),
            label: Text(
              d.enabled
                  ? 'Gérer les inscriptions · ${d.waiting} en attente'
                  : 'Limiter les inscriptions',
            ),
          ),
      ],
    );
  }
}
