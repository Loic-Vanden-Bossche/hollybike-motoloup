import 'package:hollybike/theme/holly_theme.dart';
import 'package:hollybike/ui/widgets/content_motion.dart';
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

  const Achievements({
    super.key,
    required this.book,
    required this.atlas,
    required this.now,
    required this.journal,
    required this.garage,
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

  RiderProgress _compute() =>
      RiderProgress.calculate(widget.book, widget.atlas, widget.now);

  @override
  void didUpdateWidget(Achievements oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.book != oldWidget.book ||
        widget.atlas != oldWidget.atlas ||
        !DateUtils.isSameDay(widget.now, oldWidget.now)) {
      _progress = _compute();
    }
  }

  Future<void> _themes() async {
    final theme = Theme.of(context);
    final categories = [null, ...MedalCategory.values];
    final index = await showModalBottomSheet<int>(
      context: context,
      showDragHandle: true,
      useSafeArea: true,
      isScrollControlled: true,
      backgroundColor: theme.colorScheme.primaryContainer,
      builder: (context) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.fromLTRB(12, 0, 12, 16),
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 14),
              child: Text('Par thème', style: theme.textTheme.titleLarge),
            ),
            for (final (i, topic) in categories.indexed)
              Builder(
                builder: (_) {
                  final matches = _progress.medals.where(
                    (m) => topic == null || m.category == topic,
                  );
                  return ListTile(
                    selected: _category == topic,
                    selectedColor: theme.colorScheme.secondary,
                    leading: Icon(topic?.icon ?? Icons.apps_rounded),
                    title: Text(topic?.label ?? 'Tous les thèmes'),
                    trailing: Text(
                      score(
                        matches.where((m) => m.earned).length,
                        matches.length,
                      ),
                    ),
                    onTap: () => Navigator.pop(context, i),
                  );
                },
              ),
          ],
        ),
      ),
    );
    if (mounted && index != null) setState(() => _category = categories[index]);
  }

  Future<void> _show(RiderMedal medal) async {
    final garage = medal.category == MedalCategory.garage;
    final open = await showModalBottomSheet<bool>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Theme.of(context).colorScheme.primaryContainer,
      builder: (_) => _MedalDetails(medal, _progress),
    );
    if (mounted && open == true) {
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
                  if (p.partial)
                    Padding(
                      padding: const EdgeInsets.only(top: 12),
                      child: Text(
                        'Certains tracés sont indisponibles. Le niveau et les badges d’exploration restent provisoires.',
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
                          'En attente des tracés pour cette sélection.',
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
                      return PopupMenuButton<_Filter>(
                        tooltip: 'Filtrer par statut',
                        initialValue: _filter,
                        onSelected: select,
                        itemBuilder: (_) => [
                          for (final f in _Filter.values)
                            PopupMenuItem(value: f, child: Text(f.label)),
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
  MedalCategory.crew => HollyTheme.scheduled(theme.brightness),
  MedalCategory.calendar => HollyTheme.gallery(theme.brightness),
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
        ? (loading ? 'Calcul en cours…' : 'Tracé indisponible')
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
  const _MedalDetails(this.medal, this.progress);

  String get _explanation => switch (medal.category) {
    MedalCategory.rides => 'Les balades du club et les balades privées figurent dans votre carnet. Les étapes d’une même sortie comptent pour une seule balade.',
    MedalCategory.atlas => 'Les lieux sont estimés à partir des tracés GPS disponibles. Les étapes d’une même sortie sont regroupées.',
    MedalCategory.crew => 'Ces badges utilisent les compagnons et les balades du club. Une sortie en plusieurs étapes ne compte qu’une fois.',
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
    final garage = m.category == MedalCategory.garage;
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: BadgeEmblem(
                icon: m.icon,
                tier: m.tier,
                size: 110,
                tone: tone,
                earned: m.earned,
              ),
            ),
            const SizedBox(height: 10),
            Text(
              m.title,
              style: theme.textTheme.titleLarge,
              textAlign: TextAlign.center,
            ),
            Text(m.goal, textAlign: TextAlign.center),
            const SizedBox(height: 12),
            Text(
              '${m.earned ? 'Obtenu' : 'À gagner'} · +${points(m.xp)}',
              style: theme.textTheme.titleSmall?.copyWith(color: tone),
              textAlign: TextAlign.center,
            ),
            if (m.count == null)
              Text(
                progress.pending ? 'Calcul en cours…' : 'Tracés indisponibles',
                textAlign: TextAlign.center,
              )
            else if (!m.earned) ...[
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
            const SizedBox(height: 16),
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
            const SizedBox(height: 18),
            FilledButton.tonalIcon(
              icon: Icon(
                garage
                    ? Icons.two_wheeler_rounded
                    : Icons.auto_stories_outlined,
              ),
              label: Text(garage ? 'Ouvrir le garage' : 'Ouvrir le carnet'),
              onPressed: () => Navigator.pop(context, true),
            ),
          ],
        ),
      ),
    );
  }
}
