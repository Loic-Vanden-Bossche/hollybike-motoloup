import 'dart:math' as math;

import 'package:hollybike/shared/utils/strings.dart';
import 'package:hollybike/ui/widgets/menu/glass_popup_menu.dart';
import 'package:hollybike/ui/widgets/modal/ride_sheet.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import 'atlas_paper.dart';
import 'atlas_sketch.dart';
import 'logbook.dart';
import 'rider_atlas.dart';

extension DiscoveryKind on PlaceKind {
  String get title => switch (this) {
    PlaceKind.department => 'Départements',
    PlaceKind.country => 'Pays',
    PlaceKind.pass => 'Cols repérés',
  };

  IconData get icon => switch (this) {
    PlaceKind.department => Icons.map_outlined,
    PlaceKind.country => Icons.public_rounded,
    PlaceKind.pass => Icons.terrain_rounded,
  };

  String count(int n) {
    final s = n > 1 ? 's' : '';
    return switch (this) {
      PlaceKind.department => '$n traversé$s',
      PlaceKind.country => '$n visité$s',
      PlaceKind.pass => '$n col$s',
    };
  }
}

Future<AtlasPlace?> showDiscoveries(
  BuildContext context, {
  required Logbook book,
  required RiderAtlas atlas,
  required PlaceKind kind,
}) => showRideSheet<AtlasPlace>(
  context: context,
  builder: (_) => _Discoveries(book: book, atlas: atlas, kind: kind),
);

enum _Order {
  recent('Dernier passage', Icons.history_rounded),
  frequent('Nombre de trajets', Icons.route_rounded),
  name('Ordre alphabétique', Icons.sort_by_alpha_rounded);

  const _Order(this.label, this.icon);
  final String label;
  final IconData icon;
}

String _rides(int n) => '$n trajet${n > 1 ? 's' : ''}';

class _Visit {
  final AtlasPlace place;
  final Set<int> ids;
  final String? area;
  final DateTime? last;
  _Visit(this.place, this.ids, this.area, this.last);

  static final _date = DateFormat('d MMM yyyy', 'fr_FR');
  late final String name = foldSearch(place.name);
  late final String search = foldSearch('${place.name} ${area ?? ''}');
  late final String summary = [
    _rides(ids.length),
    if (last != null) _date.format(last!),
  ].join('  ·  ');
}

class _Discoveries extends StatefulWidget {
  const _Discoveries({
    required this.book,
    required this.atlas,
    required this.kind,
  });
  final Logbook book;
  final RiderAtlas atlas;
  final PlaceKind kind;

  @override
  State<_Discoveries> createState() => _DiscoveriesState();
}

class _DiscoveriesState extends State<_Discoveries> {
  final _items = <_Visit>[];
  final _ids = <int>{};
  final _scroll = ScrollController();
  var _order = _Order.recent;
  String _query = '';

  @override
  void initState() {
    super.initState();
    final dates = {for (final r in widget.book.records) r.id: r.date};
    final atlas = widget.atlas;
    for (final entry in atlas.visits.entries) {
      final place = entry.key;
      if (place.kind != widget.kind) continue;
      final ids = entry.value.where(atlas.traces.containsKey).toSet();
      if (ids.isEmpty) continue;
      _ids.addAll(ids);
      DateTime? last;
      for (final id in ids) {
        final date = dates[id];
        if (date != null && (last == null || date.isAfter(last))) last = date;
      }
      _items.add(_Visit(place, ids, atlas.passAreas[place], last));
    }
    _sort();
  }

  void _sort() {
    _items.sort((a, b) {
      final cmp = switch (_order) {
        _Order.recent => (b.last?.millisecondsSinceEpoch ?? 0).compareTo(
          a.last?.millisecondsSinceEpoch ?? 0,
        ),
        _Order.frequent => b.ids.length.compareTo(a.ids.length),
        _Order.name => 0,
      };
      return cmp != 0 ? cmp : a.name.compareTo(b.name);
    });
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  Widget _sortButton() {
    final c = Theme.of(context).colorScheme;
    return GlassPopupMenuButton<_Order>(
      tooltip: 'Trier les lieux',
      padding: EdgeInsets.zero,
      icon: Container(
        width: 48,
        height: 48,
        decoration: BoxDecoration(
          color: c.secondaryContainer,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Icon(Icons.sort_rounded, color: c.secondary),
      ),
      itemBuilder: (_) => [
        for (final order in _Order.values)
          glassPopupMenuItem(
            value: order,
            label: order.label,
            icon: order == _order ? Icons.check_rounded : order.icon,
            color: order == _order ? c.secondary : c.onPrimary,
          ),
      ],
      onSelected: (order) {
        if (_scroll.hasClients) _scroll.jumpTo(0);
        setState(() {
          _order = order;
          _sort();
        });
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final kind = widget.kind;
    final c = Theme.of(context).colorScheme;
    final words = _query.split(' ');
    final rows = _query.isEmpty
        ? _items
        : _items.where((v) => words.every(v.search.contains)).toList();
    final searchable = _items.length >= 5;
    final compact =
        MediaQuery.sizeOf(context).width <
        MediaQuery.textScalerOf(context).scale(212);
    final header = RideSheetHeader(
      title: kind.title,
      icon: kind.icon,
      subtitle: [
        if (_query.isEmpty) ...[
          kind.count(_items.length),
          if (_ids.isNotEmpty) _rides(_ids.length),
        ] else
          '${rows.length} résultat${rows.length > 1 ? 's' : ''}',
      ].join('  ·  '),
      trailing: !searchable && _items.length > 1 ? _sortButton() : null,
    );
    final search = Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: RideSheetSearch(
        hint: switch (kind) {
          PlaceKind.department => 'Chercher un département',
          PlaceKind.country => 'Chercher un pays',
          PlaceKind.pass => 'Col ou département',
        },
        trailing: _sortButton(),
        onChanged: (value) {
          if (_scroll.hasClients) _scroll.jumpTo(0);
          setState(() => _query = foldSearch(value));
        },
      ),
    );
    return CustomScrollView(
      controller: _scroll,
      shrinkWrap: !searchable,
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      slivers: [
        SliverToBoxAdapter(child: header),
        if (searchable)
          PinnedHeaderSliver(
            child: ColoredBox(color: c.primaryContainer, child: search),
          ),
        if (rows.isEmpty)
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 24),
              child: Column(
                spacing: 10,
                children: [
                  Icon(
                    _items.isEmpty ? kind.icon : Icons.search_off_rounded,
                    color: c.secondary,
                    size: 36,
                  ),
                  Text(
                    _items.isEmpty
                        ? 'Aucun lieu identifié pour le moment.'
                        : 'Aucun lieu ne correspond à cette recherche.',
                    textAlign: TextAlign.center,
                  ),
                ],
              ),
            ),
          )
        else if (_items.length == 1)
          SliverToBoxAdapter(child: _single(rows.single))
        else
          SliverList.builder(
            itemCount: rows.length,
            itemBuilder: (_, i) {
              final item = rows[i];
              return RideSheetOption(
                key: ValueKey(item.place),
                title: item.place.name,
                leading: compact
                    ? null
                    : _PlaceMark(place: item.place, atlas: widget.atlas),
                subtitle: [?item.area, item.summary].join('\n'),
                trailing: Icon(
                  Icons.map_outlined,
                  size: 20,
                  color: c.secondary,
                ),
                onTap: () => Navigator.pop(context, item.place),
              );
            },
          ),
        if (widget.atlas.uncharted > 0)
          SliverToBoxAdapter(
            child: Text(
              'Certaines découvertes peuvent manquer. Tracés indisponibles · ${widget.atlas.uncharted}',
              style: TextStyle(color: c.onPrimaryContainer, fontSize: 13),
            ),
          ),
        SliverToBoxAdapter(child: _Sources(kind)),
      ],
    );
  }

  Widget _single(_Visit item) {
    final atlas = widget.atlas;
    final theme = Theme.of(context);
    final c = theme.colorScheme;
    return Material(
      color: c.primary,
      borderRadius: BorderRadius.circular(20),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => Navigator.pop(context, item.place),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(
              height: 178,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  AtlasSketch(
                    atlas: item.ids.length == atlas.traces.length
                        ? atlas
                        : atlas.only(item.ids),
                    preview: true,
                  ),
                  Positioned(
                    top: 10,
                    right: 10,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(18),
                        color: c.primaryContainer,
                      ),
                      child: Padding(
                        padding: const EdgeInsets.all(9),
                        child: Icon(
                          Icons.open_in_full_rounded,
                          size: 18,
                          color: c.secondary,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 5,
                children: [
                  Text(item.place.name, style: theme.textTheme.titleMedium),
                  if (item.area case final area?) Text(area),
                  if (item.last != null)
                    Text(
                      'Dernier passage · ${_Visit._date.format(item.last!)}',
                      style: TextStyle(
                        color: c.onPrimaryContainer,
                        fontSize: 13,
                      ),
                    ),
                  const SizedBox(height: 3),
                  Text(
                    'Voir sur la carte',
                    style: theme.textTheme.titleSmall?.copyWith(
                      color: c.secondary,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Sources extends StatelessWidget {
  const _Sources(this.kind);
  final PlaceKind kind;

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    return ExpansionTile(
      tilePadding: const EdgeInsets.symmetric(horizontal: 6),
      childrenPadding: const EdgeInsets.fromLTRB(6, 0, 6, 12),
      shape: const Border(),
      collapsedShape: const Border(),
      iconColor: c.secondary,
      collapsedIconColor: c.onPrimaryContainer,
      textColor: c.secondary,
      collapsedTextColor: c.onPrimaryContainer,
      leading: const Icon(Icons.info_outline_rounded, size: 20),
      title: const Text(
        'Estimations GPS et sources',
        style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
      ),
      children: [
        Text(
          kind == PlaceKind.pass
              ? 'Passages estimés à moins de 180 m d’un col répertorié. Des cols peuvent manquer, et un tunnel peut fausser le résultat.'
              : 'Au moins deux points GPS du même tronçon doivent se trouver dans la zone. Les frontières sont simplifiées.',
          style: const TextStyle(fontSize: 14),
        ),
        const SizedBox(height: 10),
        Align(
          alignment: Alignment.centerLeft,
          child: Text(
            'Contours administratifs 2025 · Etalab et IGN, Licence Ouverte 2.0\nNatural Earth · Pays\nWikidata · Cols, CC0',
            style: TextStyle(color: c.onPrimaryContainer, fontSize: 12),
          ),
        ),
      ],
    );
  }
}

/// A tiny cutout in the same ink as the paper atlas. Only the visible list
/// rows build paths. Keep the largest polygon and cap its points at this size.
class _PlaceMark extends StatelessWidget {
  const _PlaceMark({required this.place, required this.atlas});
  final AtlasPlace place;
  final RiderAtlas atlas;

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final paper = AtlasPaper(c.brightness == Brightness.light);
    final area = atlas.passAreas[place] ?? place.name;
    final tone = atlas.departmentTones[area];
    final rings = atlas.regions[area];
    final color = tone == null ? c.secondary : paper.visited[tone];
    return Container(
      width: 46,
      height: 46,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(14),
        color: color.withValues(alpha: .15),
      ),
      padding: const EdgeInsets.all(5),
      child: rings == null || rings.isEmpty
          ? Icon(place.kind.icon, color: c.secondary, size: 26)
          : Stack(
              clipBehavior: Clip.none,
              fit: StackFit.expand,
              children: [
                CustomPaint(painter: _Boundary(rings, color, paper.ink)),
                if (place.kind == PlaceKind.pass)
                  Positioned(
                    bottom: -5,
                    right: -5,
                    child: CircleAvatar(
                      radius: 10,
                      backgroundColor: c.primary,
                      child: Icon(
                        place.kind.icon,
                        color: c.secondary,
                        size: 16,
                      ),
                    ),
                  ),
              ],
            ),
    );
  }
}

class _Boundary extends CustomPainter {
  const _Boundary(this.rings, this.color, this.edge);
  final List<RoadLine> rings;
  final Color color, edge;

  @override
  void paint(Canvas canvas, Size size) {
    final ring = rings.reduce((a, b) => a.length > b.length ? a : b);
    if (ring.length < 3) return;
    final stride = (ring.length / 160).ceil();
    final path = Path()
      ..addPolygon([
        for (int i = 0; i < ring.length; i += stride)
          Offset(ring[i].$1, -mercatorNorth(ring[i].$2)),
      ], true);
    final box = path.getBounds();
    if (box.isEmpty) return;
    final scale = math.min(size.width / box.width, size.height / box.height);
    canvas.save();
    canvas.translate(size.width / 2, size.height / 2);
    canvas.scale(scale);
    canvas.translate(-box.center.dx, -box.center.dy);
    canvas.drawPath(path, Paint()..color = color);
    canvas.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeJoin = StrokeJoin.round
        ..strokeWidth = .85 / scale
        ..color = edge,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_Boundary old) =>
      rings != old.rings || color != old.color || edge != old.edge;
}
