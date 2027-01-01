import 'package:hollybike/theme/holly_theme.dart';
import 'package:hollybike/ui/widgets/content_motion.dart';
import 'package:hollybike/ui/widgets/modal/ride_sheet.dart';
import 'package:intl/intl.dart';
import 'package:hollybike/ui/widgets/menu/glass_popup_menu.dart';
import 'package:material_ui/material_ui.dart';

import 'badge_emblem.dart';
import 'logbook.dart';
import 'rider_atlas.dart';
import 'rider_level.dart';
import 'rider_progress.dart';

class Achievements extends StatefulWidget {
  final Logbook book;
  final RiderAtlas? atlas;
  final DateTime now;
  final VoidCallback journal, garage;
  final ValueChanged<PlaceKind>? discoveries;
  final ValueChanged<int>? maintenance;
  final bool localOnly;

  const Achievements({
    super.key,
    required this.book,
    required this.atlas,
    required this.now,
    required this.journal,
    required this.garage,
    this.discoveries,
    this.maintenance,
    this.localOnly = false,
  });

  @override
  State<Achievements> createState() => _AchievementsState();
}

enum _Filter {
  all('Tous'),
  earned('Obtenus'),
  next('À gagner');

  const _Filter(this.label);
  final String label;
  bool accepts(RiderMedal m) => switch (this) {
    all => true,
    earned => m.earned,
    next => m.count != null && !m.earned,
  };
}

class _AchievementsState extends State<Achievements>
    with AutomaticKeepAliveClientMixin {
  _Filter _filter = _Filter.all;
  MedalCategory? _category;
  late RiderProgress _progress = _compute();

  @override
  bool get wantKeepAlive => true;

  RiderProgress _compute() => RiderProgress.calculate(
    widget.book,
    widget.atlas,
    widget.now,
    localOnly: widget.localOnly,
  );

  @override
  void didUpdateWidget(Achievements oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.book != oldWidget.book ||
        widget.atlas != oldWidget.atlas ||
        widget.localOnly != oldWidget.localOnly ||
        !DateUtils.isSameDay(widget.now, oldWidget.now)) {
      _progress = _compute();
    }
  }

  Future<void> _themes() async {
    final categories = [null, ...MedalCategory.values];
    final index = await showRideSheet<int>(
      context: context,
      builder: (context) => ListView(
        shrinkWrap: true,
        padding: EdgeInsets.zero,
        children: [
          const RideSheetHeader(
            title: 'Par thème',
            icon: Icons.workspace_premium_outlined,
          ),
          for (final (i, topic) in categories.indexed)
            Builder(
              builder: (_) {
                final matches = _progress.medals.where(
                  (m) => topic == null || m.category == topic,
                );
                return RideSheetOption(
                  selected: _category == topic,
                  icon: topic?.icon ?? Icons.apps_rounded,
                  title: topic?.label ?? 'Tous les thèmes',
                  subtitle:
                      '${score(matches.where((m) => m.earned).length, matches.length)} obtenus',
                  onTap: () => Navigator.pop(context, i),
                );
              },
            ),
        ],
      ),
    );
    if (mounted && index != null) setState(() => _category = categories[index]);
  }

  Future<void> _show(RiderMedal medal) async {
    final progress = _progress;
    final garage = medal.category == MedalCategory.garage;
    final place = widget.discoveries == null ? null : medal.place;
    final bike =
        medal.unit == MedalUnit.maintenance && widget.maintenance != null
        ? progress.serviceBike
        : null;
    final action = switch (place) {
      PlaceKind.pass => ('Voir les cols', Icons.terrain_rounded),
      PlaceKind.department => ('Voir les départements', Icons.map_outlined),
      PlaceKind.country => ('Voir les pays', Icons.public_rounded),
      null when bike != null => (
        'Ouvrir le carnet d’entretien',
        Icons.build_outlined,
      ),
      null when garage => ('Ouvrir le garage', Icons.two_wheeler_rounded),
      null => ('Ouvrir le carnet', Icons.auto_stories_outlined),
    };
    final open = await showRideSheet<bool>(
      context: context,
      builder: (_) => _MedalDetails(medal, progress, action),
    );
    if (!mounted || open != true) return;
    if (place != null) {
      widget.discoveries?.call(place);
    } else if (bike != null && widget.book.bike(bike.id) != null) {
      widget.maintenance?.call(bike.id);
    } else {
      (garage ? widget.garage : widget.journal)();
    }
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final theme = Theme.of(context);
    final c = theme.colorScheme;
    final p = _progress;
    final scaler = MediaQuery.textScalerOf(context);
    final columns =
        ((MediaQuery.sizeOf(context).width - 20) / scaler.scale(148))
            .floor()
            .clamp(1, 4);
    final medals = p.medals.where(
      (m) => _category == null || _category == m.category,
    );
    final visible = medals.where(_filter.accepts).toList();
    return CustomScrollView(
      key: ValueKey((_filter, _category)),
      slivers: [
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
          sliver: SliverToBoxAdapter(
            child: ContentReveal(
              ready: !p.pending,
              resize: true,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  RiderLevel(progress: p),
                  if (p.provisional() case final note?)
                    Padding(
                      padding: const EdgeInsets.only(top: 12),
                      child: Text(
                        note,
                        style: TextStyle(
                          color: c.onPrimaryContainer,
                          fontSize: 13,
                        ),
                      ),
                    ),
                  if (p.closest case final next?
                      when !p.pending &&
                          _category == null &&
                          _filter == _Filter.all)
                    _suggestion(next, columns > 1),
                  Padding(
                    padding: const EdgeInsets.only(top: 20, bottom: 4),
                    child: Wrap(
                      alignment: WrapAlignment.spaceBetween,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: 8,
                      children: [
                        Text('Mes badges', style: theme.textTheme.titleMedium),
                        Text(
                          p.pending
                              ? 'Calcul en cours…'
                              : '${p.unlocked} sur ${p.medals.length} débloqués',
                          style: TextStyle(
                            color: c.secondary,
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        _filters(),
        for (final topic in MedalCategory.values)
          if (visible.any((m) => m.category == topic))
            _group(topic, visible, columns),
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 30),
          sliver: SliverToBoxAdapter(
            child: visible.isEmpty
                ? Column(
                    children: [
                      const SizedBox(height: 28),
                      Text(switch (_filter) {
                        _Filter.earned =>
                          'Aucun badge obtenu dans cette sélection.',
                        _Filter.next when medals.any((m) => m.count == null) =>
                          'Des données manquent pour cette sélection.',
                        _ =>
                          'Tous les badges de cette sélection sont obtenus !',
                      }, textAlign: TextAlign.center),
                      TextButton(
                        onPressed: () => setState(() {
                          _category = null;
                          _filter = _Filter.all;
                        }),
                        child: const Text('Voir tous les badges'),
                      ),
                    ],
                  )
                : Text(
                    'Les badges sont privés et calculés à partir du carnet et du garage. Les découvertes géographiques restent des estimations.',
                    style: TextStyle(color: c.onPrimaryContainer, fontSize: 13),
                  ),
          ),
        ),
      ],
    );
  }

  Widget _filters() {
    final theme = Theme.of(context);
    final c = theme.colorScheme;
    void select(_Filter f) => setState(() => _filter = f);
    return PinnedHeaderSliver(
      child: ColoredBox(
        color: theme.scaffoldBackgroundColor,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
          child: Row(
            spacing: 8,
            children: [
              Expanded(
                child: LayoutBuilder(
                  builder: (_, box) {
                    if (box.maxWidth <
                        MediaQuery.textScalerOf(context).scale(255)) {
                      return GlassPopupMenuButton<_Filter>(
                        tooltip: 'Filtrer par statut',

                        onSelected: select,
                        itemBuilder: (_) => [
                          for (final f in _Filter.values)
                            CheckedPopupMenuItem(
                              value: f,
                              checked: f == _filter,
                              child: Text(f.label),
                            ),
                        ],
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 10,
                          ),
                          decoration: BoxDecoration(
                            color: c.secondaryContainer,
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Row(
                            children: [
                              Expanded(
                                child: Text(
                                  _filter.label,
                                  style: TextStyle(
                                    color: c.secondary,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                              Icon(
                                Icons.expand_more_rounded,
                                color: c.secondary,
                              ),
                            ],
                          ),
                        ),
                      );
                    }
                    return Row(
                      spacing: 6,
                      children: [
                        for (final f in _Filter.values)
                          ChoiceChip(
                            labelPadding: const EdgeInsets.symmetric(
                              horizontal: 6,
                            ),
                            label: Text(f.label),
                            selected: _filter == f,
                            showCheckmark: false,
                            labelStyle: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                              color: _filter == f
                                  ? c.onSecondary
                                  : c.onPrimaryContainer,
                            ),
                            selectedColor: c.secondary,
                            backgroundColor: c.primaryContainer,
                            shape: const StadiumBorder(),
                            side: BorderSide.none,
                            onSelected: (_) => select(f),
                          ),
                      ],
                    );
                  },
                ),
              ),
              IconButton.filledTonal(
                tooltip: 'Filtrer par thème',
                onPressed: _themes,
                icon: Icon(_category?.icon ?? Icons.tune_rounded),
                style: IconButton.styleFrom(
                  backgroundColor: _category != null
                      ? c.secondary
                      : c.secondaryContainer,
                  foregroundColor: _category != null
                      ? c.onSecondary
                      : c.secondary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _suggestion(RiderMedal next, bool showGoal) {
    final theme = Theme.of(context);
    final c = theme.colorScheme;
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Material(
        color: c.primaryContainer,
        borderRadius: BorderRadius.circular(20),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          key: const ValueKey('next-badge'),
          onTap: () => _show(next),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              spacing: 12,
              children: [
                SizedBox.square(
                  dimension: 44,
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      Positioned.fill(
                        child: CircularProgressIndicator(
                          value: next.fraction,
                          strokeWidth: 3.5,
                          strokeCap: StrokeCap.round,
                          color: c.tertiary,
                          backgroundColor: c.tertiary.withValues(alpha: .12),
                        ),
                      ),
                      Text(
                        '${(next.fraction * 100).round().clamp(0, 99)} %',
                        textScaler: TextScaler.noScaling,
                        style: TextStyle(
                          color: c.tertiary,
                          fontWeight: FontWeight.w800,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        showGoal
                            ? 'Prochain badge · +${points(next.xp)}'
                            : 'Prochain badge',
                        style: TextStyle(
                          color: c.tertiary,
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      Text(next.title, style: theme.textTheme.titleSmall),
                      if (showGoal)
                        Text(
                          next.goal,
                          style: TextStyle(
                            fontSize: 12,
                            color: c.onPrimaryContainer,
                          ),
                        ),
                    ],
                  ),
                ),
                Icon(
                  Icons.chevron_right_rounded,
                  size: 20,
                  color: c.onPrimaryContainer,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _group(MedalCategory topic, List<RiderMedal> visible, int columns) {
    final theme = Theme.of(context);
    final c = theme.colorScheme;
    final all = _progress.medals.where((m) => m.category == topic);
    // Mix goals across series, then rank unfinished badges by proximity.
    final selected = [
      for (int tier = 1; tier <= 4; tier++)
        ...visible.where((m) => m.category == topic && m.tier == tier),
    ];
    if (_filter == _Filter.next) {
      selected.sort((a, b) => b.fraction.compareTo(a.fraction));
    }
    return SliverPadding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      sliver: SliverList.builder(
        itemCount: 1 + (selected.length / columns).ceil(),
        itemBuilder: (_, index) {
          if (index == 0) {
            return Padding(
              padding: const EdgeInsets.symmetric(vertical: 10),
              child: Row(
                spacing: 8,
                children: [
                  Icon(topic.icon, size: 19, color: c.secondary),
                  Expanded(
                    child: Text(
                      topic.label,
                      style: theme.textTheme.titleMedium,
                    ),
                  ),
                  Text(
                    score(all.where((m) => m.earned).length, all.length),
                    style: theme.textTheme.titleSmall?.copyWith(
                      color: c.onPrimaryContainer,
                    ),
                  ),
                ],
              ),
            );
          }
          final start = (index - 1) * columns;
          return Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: IntrinsicHeight(
              child: Row(
                spacing: 12,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (int j = start; j < start + columns; j++)
                    if (j < selected.length)
                      Expanded(
                        child: _MedalCard(
                          selected[j],
                          _progress.pending,
                          () => _show(selected[j]),
                        ),
                      )
                    else
                      const Spacer(),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

Color _tone(ThemeData theme, RiderMedal m) => switch (m.category) {
  MedalCategory.rides => theme.colorScheme.secondary,
  MedalCategory.atlas => theme.colorScheme.tertiary,
  MedalCategory.crew => theme.colorScheme.scheduled,
  MedalCategory.calendar => theme.colorScheme.gallery,
  MedalCategory.garage => theme.colorScheme.copper,
};

class _MedalCard extends StatelessWidget {
  const _MedalCard(this.medal, this.loading, this.onTap);
  final RiderMedal medal;
  final bool loading;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final c = theme.colorScheme;
    final m = medal;
    final tone = _tone(theme, m);
    final status = m.earned
        ? 'Obtenu'
        : m.count == null
        ? (loading && m.place != null
              ? 'Calcul en cours…'
              : 'Données indisponibles')
        : score(m.count!, m.target);
    return Semantics(
      button: true,
      label: '${m.title}. ${m.goal}. $status. ${points(m.xp)}.',
      excludeSemantics: true,
      onTap: onTap,
      child: Material(
        shape: RoundedRectangleBorder(
          side: BorderSide(
            color: (m.earned ? tone : c.outline).withValues(
              alpha: m.earned ? .36 : .14,
            ),
          ),
          borderRadius: BorderRadius.circular(20),
        ),
        color: c.primaryContainer,
        clipBehavior: Clip.antiAlias,
        child: Ink(
          decoration: BoxDecoration(
            gradient: m.earned
                ? LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [
                      tone.withValues(alpha: .14),
                      tone.withValues(alpha: .01),
                    ],
                  )
                : null,
          ),
          child: InkWell(
            key: ValueKey('badge-${m.title}'),
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(11, 10, 11, 14),
              child: Column(
                children: [
                  Row(
                    children: [
                      Icon(
                        m.earned
                            ? Icons.check_circle_rounded
                            : Icons.lock_outline_rounded,
                        size: 16,
                        color: m.earned ? tone : c.onPrimaryContainer,
                      ),
                      const SizedBox(width: 4),
                      Expanded(
                        child: Text(
                          '+${points(m.xp)}',
                          textAlign: TextAlign.end,
                          style: TextStyle(
                            color: m.earned ? tone : c.onPrimaryContainer,
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ),
                  BadgeEmblem(
                    icon: m.icon,
                    tone: tone,
                    earned: m.earned,
                    tier: m.tier,
                    size: 76,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    m.title,
                    textAlign: TextAlign.center,
                    style: theme.textTheme.titleSmall?.copyWith(height: 1.15),
                  ),
                  const SizedBox(height: 5),
                  Text(
                    m.goal,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: c.onPrimaryContainer,
                      fontSize: 12,
                      height: 1.28,
                    ),
                  ),
                  const Spacer(),
                  const SizedBox(height: 12),
                  Text(
                    status,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: m.earned ? tone : c.onPrimaryContainer,
                      fontWeight: FontWeight.w700,
                      fontSize: 12,
                    ),
                  ),
                  if (!m.earned && m.count != null) ...[
                    const SizedBox(height: 5),
                    LinearProgressIndicator(
                      value: m.fraction,
                      minHeight: 5,
                      color: tone,
                      backgroundColor: tone.withValues(alpha: .12),
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _MedalDetails extends StatelessWidget {
  final RiderMedal medal;
  final RiderProgress progress;
  final (String, IconData) action;
  const _MedalDetails(this.medal, this.progress, this.action);

  String get _explanation => switch (medal.category) {
    MedalCategory.garage when medal.unit == MedalUnit.maintenance => 'Chaque intervention et chaque rappel enregistré comptent pour une entrée. Le calcul retient le carnet qui en contient le plus, y compris pour les motos archivées.',
    MedalCategory.rides => 'Les sorties du club et les balades privées figurent dans votre carnet. Une sortie en plusieurs étapes ne compte qu’une fois.',
    MedalCategory.atlas => 'Les lieux sont estimés à partir des tracés GPS disponibles. Les étapes d’une même sortie sont regroupées.',
    MedalCategory.crew => 'Ces badges utilisent les compagnons et les sorties du club. Une sortie en plusieurs étapes ne compte qu’une fois.',
    MedalCategory.calendar => 'Les jours, mois et saisons peuvent être répartis sur plusieurs années. Aucune série de jours consécutifs n’est nécessaire.',
    MedalCategory.garage => 'Ajoutez une moto dans le garage puis associez-la à vos trajets depuis le carnet. Chaque moto a son propre compteur.',
  };

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final c = theme.colorScheme;
    final m = medal;
    final tone = _tone(theme, m);
    final series = progress.medals.where((e) => e.series == m.series).toList();
    final next = progress.nextFor(m);
    final remaining = next?.remaining;
    final bike = m.unit == MedalUnit.maintenance ? progress.serviceBike : null;
    final step = switch (next) {
      null when progress.nextXp != null =>
        'Encore ${points(progress.nextXp! - progress.xp)} pour atteindre le niveau ${progress.level + 1}.',
      null => 'Niveau maximal atteint.',
      _ when remaining == null =>
        progress.pending && m.place != null
            ? 'Décompte en cours pendant l’analyse des tracés.'
            : 'Actualisez le carnet une fois connecté pour connaître la progression restante.',
      _ =>
        'Encore ${NumberFormat.decimalPattern('fr_FR').format(remaining)} ${next.unit.label(remaining)}${next == m ? '' : ' pour « ${next.title} »'}.',
    };
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            RideSheetHeader(title: m.title, subtitle: m.goal),
            Center(
              child: BadgeEmblem(
                icon: m.icon,
                tier: m.tier,
                size: 110,
                tone: tone,
                earned: m.earned,
              ),
            ),
            const SizedBox(height: 12),
            Text(
              '${m.earned
                  ? 'Obtenu'
                  : m.count == null
                  ? 'En attente'
                  : 'À gagner'} · +${points(m.xp)}',
              style: theme.textTheme.titleSmall?.copyWith(color: tone),
              textAlign: TextAlign.center,
            ),
            if (m.count != null && !m.earned) ...[
              const SizedBox(height: 12),
              LinearProgressIndicator(
                value: m.fraction,
                color: tone,
                minHeight: 7,
                backgroundColor: tone.withValues(alpha: .12),
                borderRadius: BorderRadius.circular(4),
              ),
              const SizedBox(height: 6),
              Text(score(m.count!, m.target), textAlign: TextAlign.center),
            ],
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: tone.withValues(alpha: .09),
                borderRadius: BorderRadius.circular(16),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: 6,
                children: [
                  Text(
                    next == null && progress.nextXp == null
                        ? 'Objectif atteint'
                        : 'Prochaine étape',
                    style: theme.textTheme.titleSmall,
                  ),
                  Text(step),
                  if (bike != null)
                    Text(
                      [
                        bike.title,
                        if (bike.archived) 'Moto archivée',
                        if (bike.services case final n?)
                          '$n entrée${n > 1 ? 's' : ''}',
                      ].join(' · '),
                      style: theme.textTheme.titleSmall?.copyWith(color: tone),
                    ),
                  if (progress.provisional(m) case final note?)
                    Text(
                      note,
                      style: TextStyle(
                        fontSize: 13,
                        color: c.onPrimaryContainer,
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            FilledButton.tonalIcon(
              icon: Icon(action.$2),
              label: Text(action.$1, textAlign: TextAlign.center),
              onPressed: () => Navigator.pop(context, true),
            ),
            const SizedBox(height: 14),
            Text(
              _explanation,
              style: TextStyle(fontSize: 13, color: c.onPrimaryContainer),
            ),
            if (series.length > 1) ...[
              const SizedBox(height: 18),
              Text(m.series, style: theme.textTheme.titleMedium),
              const SizedBox(height: 6),
              for (final level in series)
                Container(
                  padding: const EdgeInsets.symmetric(
                    vertical: 10,
                    horizontal: 8,
                  ),
                  decoration: BoxDecoration(
                    color: m == level ? tone.withValues(alpha: .10) : null,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Row(
                    spacing: 10,
                    children: [
                      BadgeEmblem(
                        icon: level.icon,
                        tier: level.tier,
                        tone: tone,
                        earned: level.earned,
                        size: 42,
                      ),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              level.title,
                              style: theme.textTheme.titleSmall,
                            ),
                            Text(
                              level.goal,
                              style: TextStyle(
                                fontSize: 12,
                                color: c.onPrimaryContainer,
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (level.earned)
                        Icon(
                          Icons.check_circle_rounded,
                          color: tone,
                          semanticLabel: 'Obtenu',
                        )
                      else
                        Text(
                          '+${points(level.xp)}',
                          style: TextStyle(
                            fontSize: 12,
                            color: tone,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                    ],
                  ),
                ),
            ],
          ],
        ),
      ),
    );
  }
}
