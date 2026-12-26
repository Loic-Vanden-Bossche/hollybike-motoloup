import 'package:hollybike/theme/holly_theme.dart';
import 'package:hollybike/theme/widgets/ride_trail.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../widgets/details/event_details_scroll_wrapper.dart';
import 'crew_tracker.dart' show currentSignal;
import 'ride_group.dart';

String groupClock(int time) =>
    DateFormat('HH:mm').format(DateTime.fromMillisecondsSinceEpoch(time));

String ageLabel(int now, int time) {
  final age = Duration(milliseconds: now - time);
  if (age.inSeconds < 10) return 'à l’instant';
  if (age.inMinutes < 1) return 'il y a ${age.inSeconds} s';
  if (age.inHours < 1) return 'il y a ${age.inMinutes} min';
  return 'il y a ${age.inHours} h';
}

IconData signalIcon(String? key) => switch (key) {
  'ok' => Icons.check_circle_outline_rounded,
  'pause' => Icons.local_cafe_outlined,
  'fuel' => Icons.local_gas_station_rounded,
  'mechanical' => Icons.build_rounded,
  'meet' => Icons.assistant_direction_rounded,
  _ => Icons.campaign_outlined,
};

Color signalColor(ColorScheme c, String? key) => switch (key) {
  'mechanical' => c.error,
  'fuel' || 'pause' => c.tertiary,
  'meet' => HollyTheme.scheduled(c.brightness),
  _ => c.secondary,
};

class GroupBoard extends StatefulWidget {
  final Widget? roster, crew;
  final RideGroup group;
  final int now;
  final Map<int, int> positions;
  final Future<void> Function() onRefresh;
  final ValueChanged<RideMember> onAssign, onAttendance;
  final VoidCallback onSignal;
  final bool saving;
  final String? error;

  const GroupBoard({
    super.key,
    this.roster,
    this.crew,
    required this.group,
    required this.now,
    required this.positions,
    required this.onRefresh,
    required this.onAssign,
    required this.onAttendance,
    required this.onSignal,
    this.saving = false,
    this.error,
  });

  @override
  State<GroupBoard> createState() => _GroupBoardState();
}

class _GroupBoardState extends State<GroupBoard> {
  String? _filter;
  bool _myPace = false;
  RideGroup get group => widget.group;
  ColorScheme get c => Theme.of(context).colorScheme;
  Duration get duration => MediaQuery.disableAnimationsOf(context)
      ? Duration.zero
      : const Duration(milliseconds: 260);

  @override
  void didUpdateWidget(GroupBoard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (group.self != oldWidget.group.self ||
        group.phase != oldWidget.group.phase) {
      _filter = null;
      _myPace = false;
    } else if (_myPace && group.members.every((m) => m.pace == group.me.pace)) {
      _myPace = false;
    }
  }

  Iterable<RideMember> _matches(String? filter) => group.members.where((m) {
    if (_myPace && m.pace != group.me.pace) return false;
    return switch (filter) {
      'here' => m.checkedIn,
      'late' => m.late,
      'pending' => m.attendance == 'pending',
      'help' => m.needsHelp && currentSignal(m, widget.now),
      _ => true,
    };
  });

  Widget _refresh() => IconButton(
    tooltip: 'Actualiser le groupe',
    onPressed: widget.saving ? null : widget.onRefresh,
    icon: Icon(Icons.refresh_rounded, color: c.secondary),
  );

  @override
  Widget build(BuildContext context) {
    final all = group.members;
    final visible = _matches(_filter).toSet();
    final paces = ridePaces.keys
        .where((key) => all.any((m) => m.pace == key))
        .toList();
    final me = group.me;
    final list = AbsorbPointer(
      absorbing: widget.saving,
      child: RefreshIndicator(
        onRefresh: widget.onRefresh,
        child: _list([
          if (widget.saving)
            LinearProgressIndicator(color: c.secondary, minHeight: 2),
          if (widget.error != null)
            Padding(
              padding: const EdgeInsets.all(12),
              child: Text(widget.error!, style: TextStyle(color: c.error)),
            ),
          _overview(me),
          if (group.live) ?widget.crew,
          if (widget.roster != null) ...[
            const SizedBox(height: 12),
            widget.roster!,
          ],
          if (paces.length > 1) ...[
            const SizedBox(height: 8),
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 8,
              children: [
                Text(
                  _myPace || _filter != null
                      ? '${visible.length} sur ${all.length} membres'
                      : '${all.length} membres',
                  style: Theme.of(context).textTheme.titleSmall,
                ),
                FilterChip(
                  label: const Text('Mon rythme'),
                  selected: _myPace,
                  onSelected: (value) => setState(() => _myPace = value),
                  avatar: _myPace
                      ? null
                      : Icon(
                          Icons.groups_outlined,
                          size: 18,
                          color: c.secondary,
                        ),
                ),
              ],
            ),
          ] else if (!group.draft)
            const SizedBox(height: 14),
          if (!group.draft) _filters(),
          if (me.organizer && !group.live)
            Padding(
              padding: const EdgeInsets.only(top: 16),
              child: Text(
                'Touchez un membre pour choisir son rôle et son rythme.',
                style: TextStyle(color: c.onPrimaryContainer, fontSize: 13),
              ),
            ),
          if (visible.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 28),
              child: TextButton(
                onPressed: () => setState(() {
                  _myPace = false;
                  _filter = null;
                }),
                child: const Text('Aucun résultat · Afficher tout le groupe'),
              ),
            ),
          for (final key in paces)
            if (visible.any((m) => m.pace == key)) _section(key, visible),
          if (group.live) ...[
            const SizedBox(height: 16),
            Text(
              'GPS · Dernière position volontairement partagée. Une position de plus d’une minute est signalée comme ancienne.',
              style: TextStyle(
                color: c.onPrimaryContainer,
                fontSize: 12,
                height: 1.45,
              ),
            ),
          ],
        ]),
      ),
    );
    if (widget.roster != null) return list;
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(6, 6, 6, 8),
          child: Row(
            children: [
              const BackButton(),
              Expanded(
                child: Text(
                  'Le groupe',
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
              _refresh(),
            ],
          ),
        ),
        Expanded(child: list),
      ],
    );
  }

  Widget _overview(RideMember me) {
    final embedded = widget.roster != null;
    final partner = group.byId(me.pilot) ?? group.passenger(me.id);
    // The attendance tally always describes the ride, even when the member
    // list below is filtered down to one pace or status.
    final total = group.members.length;
    final here = group.members.where((m) => m.checkedIn).length;
    final signal = currentSignal(me, widget.now) ? me.signal : null;
    final muted = TextStyle(fontSize: 13, color: c.onPrimaryContainer);
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [c.secondaryContainer, c.primaryContainer],
        ),
        border: Border.all(color: c.secondary.withValues(alpha: .26)),
        borderRadius: BorderRadius.circular(22),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 12,
        children: [
          LayoutBuilder(
            builder: (context, constraints) {
              // Reserve room for the longest pace and the refresh action
              // before fitting the decorative mountain road.
              final spare =
                  constraints.maxWidth -
                  MediaQuery.textScalerOf(context).scale(208) -
                  (embedded ? 48 : 0);
              return Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      spacing: 4,
                      children: [
                        Text(
                          group.live
                              ? 'EN ROUTE'
                              : group.draft
                              ? 'PRÉPARATION'
                              : 'RENDEZ-VOUS',
                          style: TextStyle(
                            fontSize: 11,
                            color: c.secondary,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 1,
                          ),
                        ),
                        Semantics(
                          header: true,
                          child: Text(
                            ridePaces[me.pace] ?? 'Mon équipage',
                            style: const TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 23,
                              letterSpacing: -.5,
                              height: 1.1,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (spare >= 68)
                    SizedBox(
                      width: spare > 144 ? 144 : spare,
                      child: const AspectRatio(
                        aspectRatio: 2.5,
                        child: RideTrail(),
                      ),
                    ),
                  if (embedded) _refresh(),
                ],
              );
            },
          ),
          Row(
            spacing: 8,
            children: [
              Icon(_roleIcon(me), color: c.secondary, size: 20),
              Expanded(
                child: Text(
                  partner == null ? me.role : '${me.role} avec ${partner.name}',
                  style: TextStyle(
                    color: c.secondary,
                    fontWeight: FontWeight.w700,
                    fontSize: 14,
                  ),
                ),
              ),
            ],
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 6,
            children: [
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 8,
                children: [
                  Text(
                    group.draft
                        ? 'Départ à ${groupClock(group.start)}'
                        : 'Présences confirmées',
                    style: muted,
                  ),
                  AnimatedSwitcher(
                    duration: duration,
                    child: Text(
                      group.draft
                          ? '$total inscrit${total > 1 ? 's' : ''}'
                          : '$here / $total',
                      key: ValueKey((here, total)),
                      style: const TextStyle(fontWeight: FontWeight.w800),
                    ),
                  ),
                ],
              ),
              if (!group.draft)
                TweenAnimationBuilder<double>(
                  tween: Tween(begin: 0, end: here / total),
                  duration: duration,
                  builder: (context, value, _) => LinearProgressIndicator(
                    value: value,
                    minHeight: 5,
                    borderRadius: BorderRadius.circular(8),
                    color: c.secondary,
                    backgroundColor: c.onPrimary.withValues(alpha: .09),
                  ),
                ),
            ],
          ),
          if (group.draft)
            Text(
              me.organizer
                  ? 'Répartissez les équipages avant de publier la sortie.'
                  : 'L’organisation prépare les équipages.',
              style: muted,
            )
          else ...[
            if (group.live)
              FilledButton.icon(
                onPressed: widget.onSignal,
                icon: Icon(signalIcon(signal)),
                label: Text(
                  signal == null ? 'Envoyer un statut' : 'Modifier mon statut',
                  textAlign: TextAlign.center,
                ),
              ),
            if (!group.live || !me.checkedIn || me.late)
              _attendanceAction(me)
            else
              _personal(me),
          ],
        ],
      ),
    );
  }

  IconData _roleIcon(RideMember rider) => rider.pilot != null
      ? Icons.airline_seat_recline_normal_rounded
      : switch (rider.duty) {
          'lead' => Icons.flag_rounded,
          'sweep' => Icons.shield_outlined,
          _ => Icons.two_wheeler_rounded,
        };

  Widget _list(List<Widget> children) {
    const padding = EdgeInsets.fromLTRB(16, 0, 16, 24);
    if (widget.roster == null) {
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: padding,
        children: children,
      );
    }
    return EventDetailsTabScrollWrapper(
      scrollViewKey: 'event_group',
      sliverChild: true,
      child: SliverPadding(
        padding: padding,
        sliver: SliverList.list(children: children),
      ),
    );
  }

  Widget _attendanceAction(RideMember me) {
    final label = me.checkedIn
        ? 'Présence confirmée'
        : me.late
        ? 'Retard · ${groupClock(me.arrival!)}'
        : 'Signaler ma présence';
    if (group.live || me.checkedIn || me.late) {
      return OutlinedButton.icon(
        onPressed: () => widget.onAttendance(me),
        icon: Icon(
          me.checkedIn ? Icons.check_circle_outline : Icons.schedule_rounded,
          color: me.late ? c.tertiary : c.secondary,
        ),
        label: Text(
          label,
          style: TextStyle(color: c.onPrimary),
          textAlign: TextAlign.center,
        ),
      );
    }
    return FilledButton.icon(
      onPressed: () => widget.onAttendance(me),
      icon: const Icon(Icons.how_to_reg_rounded),
      label: const Text('Signaler ma présence'),
    );
  }

  Widget _personal(RideMember me) => InkWell(
    borderRadius: BorderRadius.circular(12),
    onTap: () => widget.onAttendance(me),
    child: Padding(
      padding: const EdgeInsets.symmetric(vertical: 9),
      child: Row(
        spacing: 8,
        children: [
          Icon(Icons.check_circle_rounded, color: c.secondary, size: 17),
          Expanded(
            child: Text(
              'Présence confirmée',
              style: TextStyle(
                color: c.secondary,
                fontSize: 13,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          Icon(Icons.edit_outlined, color: c.onPrimaryContainer, size: 16),
        ],
      ),
    ),
  );

  Widget _filters() {
    final buttons = [
      if (group.live)
        _filterButton('help', 'À aider', Icons.priority_high_rounded, c.error),
      _filterButton('late', 'En retard', Icons.schedule_rounded, c.tertiary),
      _filterButton(
        'pending',
        'À confirmer',
        Icons.more_horiz_rounded,
        c.onPrimaryContainer,
      ),
      _filterButton('here', 'Sur place', Icons.check_rounded, c.secondary),
    ];
    return LayoutBuilder(
      builder: (context, constraints) {
        final minWidth = MediaQuery.textScalerOf(context).scale(70) + 10;
        final cols =
            constraints.maxWidth >=
                minWidth * buttons.length + 6 * (buttons.length - 1)
            ? buttons.length
            : constraints.maxWidth >= minWidth * 2 + 6
            ? 2
            : 1;
        return Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (final button in buttons)
              SizedBox(
                width: (constraints.maxWidth - 6 * (cols - 1)) / cols,
                child: button,
              ),
          ],
        );
      },
    );
  }

  Widget _filterButton(String key, String label, IconData icon, Color color) {
    final count = _matches(key).length, selected = key == _filter;
    return Semantics(
      selected: selected,
      button: true,
      child: AnimatedContainer(
        duration: duration,
        decoration: BoxDecoration(
          color: color.withValues(alpha: selected ? 0.17 : .065),
          borderRadius: BorderRadius.circular(15),
          border: Border.all(
            color: color.withValues(alpha: selected ? 0.9 : .2),
          ),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(15),
          onTap: () => setState(() => _filter = selected ? null : key),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 2),
            child: Column(
              spacing: 4,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  spacing: 4,
                  children: [
                    Icon(
                      selected ? Icons.close_rounded : icon,
                      size: 16,
                      color: color,
                    ),
                    Flexible(
                      child: Text(
                        '$count',
                        style: TextStyle(
                          color: color,
                          fontSize: 17,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ],
                ),
                Text(
                  label,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    color: color,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _section(String key, Set<RideMember> visible) {
    final members = group.forPace(key);
    final list = members.where(visible.contains).toList();
    return Padding(
      padding: const EdgeInsets.only(top: 22),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            spacing: 8,
            children: [
              Container(
                width: 3,
                height: 15,
                decoration: BoxDecoration(
                  color: c.secondary,
                  borderRadius: BorderRadius.circular(3),
                ),
              ),
              Expanded(
                child: Text(
                  ridePaces[key]!.toUpperCase(),
                  style: TextStyle(
                    color: c.secondary,
                    fontSize: 12,
                    letterSpacing: 1,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              Text(
                _filter == null
                    ? '${members.length}'
                    : '${list.length} / ${members.length}',
                style: TextStyle(
                  color: c.onPrimaryContainer,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
          if (group.me.organizer && !group.live) ...[
            const SizedBox(height: 7),
            Text(
              [
                if (group.holder(key, 'lead') == null) 'Ouvreur à désigner',
                if (group.holder(key, 'sweep') == null) 'Serre-file à désigner',
                if (group.holder(key, 'lead') != null &&
                    group.holder(key, 'sweep') != null)
                  'Encadrement complet',
              ].join(' · '),
              style: TextStyle(color: c.onPrimaryContainer, fontSize: 12),
            ),
          ],
          const SizedBox(height: 10),
          Material(
            color: c.primaryContainer,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(20),
              side: BorderSide(color: c.onPrimary.withValues(alpha: .10)),
            ),
            clipBehavior: Clip.antiAlias,
            child: Column(
              children: [
                for (final m in list) ...[
                  if (m != list.first)
                    Divider(
                      height: 1,
                      indent: 16,
                      endIndent: 16,
                      color: c.onPrimary.withValues(alpha: .09),
                    ),
                  _member(m),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _member(RideMember m) {
    final pilot = group.byId(m.pilot);
    final passenger = group.passenger(m.id);
    final organizer = group.me.organizer;
    final linked = pilot != null
        ? 'Avec ${pilot.name}'
        : passenger != null
        ? 'Avec ${passenger.name}'
        : null;
    final own = m.id == group.self;
    final time = widget.positions[m.id];
    final fresh =
        time != null &&
        widget.now - time <= sharedPositionLifetimeMs &&
        time <= widget.now + 3000;
    final roleColor = m.duty == 'lead'
        ? c.secondary
        : m.duty == 'sweep'
        ? HollyTheme.gallery(c.brightness)
        : HollyTheme.scheduled(c.brightness);
    final selected = group.live && currentSignal(m, widget.now);
    final tap = organizer
        ? () => widget.onAssign(m)
        : own && !group.draft
        ? () => widget.onAttendance(m)
        : null;
    return InkWell(
      onTap: tap,
      child: AnimatedContainer(
        duration: duration,
        color: selected && m.needsHelp
            ? signalColor(c, m.signal).withValues(alpha: .055)
            : Colors.transparent,
        padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 13),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 11,
          children: [
            Container(
              width: 39,
              height: 39,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: roleColor.withValues(alpha: .11),
                shape: BoxShape.circle,
                border: Border.all(color: roleColor.withValues(alpha: .25)),
              ),
              child: Icon(_roleIcon(m), size: 21, color: roleColor),
            ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 5,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          m.name + (own ? ' · Moi' : ''),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 15,
                          ),
                        ),
                      ),
                      if (!group.draft)
                        Icon(
                          m.checkedIn
                              ? Icons.check_circle_rounded
                              : m.late
                              ? Icons.access_time_rounded
                              : Icons.pending_outlined,
                          semanticLabel: m.checkedIn
                              ? 'Présence confirmée'
                              : m.late
                              ? 'En retard'
                              : 'À confirmer',
                          color: m.checkedIn
                              ? c.secondary
                              : m.late
                              ? c.tertiary
                              : c.onPrimaryContainer,
                          size: 17,
                        ),
                    ],
                  ),
                  Text(
                    [
                      m.role,
                      ?linked,
                      if (m.organizer) 'Organisateur de la sortie',
                    ].join(' · '),
                    style: TextStyle(
                      color: c.onPrimaryContainer,
                      fontSize: 12,
                      height: 1.4,
                    ),
                  ),
                  if (m.late)
                    Text(
                      'En retard · Arrivée prévue à ${groupClock(m.arrival!)}',
                      style: TextStyle(
                        color: c.tertiary,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  if (selected)
                    Row(
                      spacing: 6,
                      children: [
                        Icon(
                          signalIcon(m.signal),
                          color: signalColor(c, m.signal),
                          size: 17,
                        ),
                        Expanded(
                          child: Text(
                            '${rideSignals[m.signal]} · ${ageLabel(widget.now, m.reported!)}',
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: signalColor(c, m.signal),
                            ),
                          ),
                        ),
                      ],
                    ),
                  if (group.live)
                    Row(
                      spacing: 5,
                      children: [
                        Icon(
                          fresh
                              ? Icons.gps_fixed_rounded
                              : Icons.gps_not_fixed_rounded,
                          color: fresh ? c.secondary : c.onPrimaryContainer,
                          size: 14,
                        ),
                        Expanded(
                          child: Text(
                            time == null || time > widget.now + 3000
                                ? 'Aucune position reçue'
                                : 'GPS ${fresh ? '' : 'ancien · '}${ageLabel(widget.now, time)}',
                            style: TextStyle(
                              fontSize: 12,
                              color: time != null && !fresh
                                  ? c.tertiary
                                  : c.onPrimaryContainer,
                            ),
                          ),
                        ),
                      ],
                    ),
                ],
              ),
            ),
            if (organizer)
              Padding(
                padding: const EdgeInsets.only(top: 10),
                child: Icon(
                  Icons.chevron_right_rounded,
                  size: 18,
                  color: c.onPrimaryContainer,
                ),
              ),
          ],
        ),
      ),
    );
  }
}
