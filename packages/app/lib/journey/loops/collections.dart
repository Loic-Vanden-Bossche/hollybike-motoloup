import 'package:hollybike/event/widgets/event_workspace.dart';
import 'package:hollybike/offline/library.dart';
import 'package:hollybike/solo/solo_destination.dart';
import 'package:hollybike/ui/widgets/inputs/ride_choice_field.dart';
import 'package:hollybike/ui/widgets/modal/glass_confirmation_dialog.dart';
import 'package:hollybike/ui/widgets/unsaved_changes.dart';
import 'package:hollybike/ui/widgets/modal/ride_sheet.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

import 'models.dart';

Uri? collectionLink(String host, String token) {
  final base = Uri.tryParse(host);
  if (base == null ||
      !base.isScheme('https') ||
      base.host.isEmpty ||
      base.userInfo.isNotEmpty ||
      !RegExp(r'^[a-zA-Z0-9-]{16,80}$').hasMatch(token)) {
    return null;
  }
  return base.resolve('/collection#places=$token');
}

Future<LoopPlace?> choosePlace(BuildContext context, {LoopPlace? initial}) =>
    Navigator.push<LoopPlace>(
      context,
      MaterialPageRoute(builder: (_) => _PointForm(initial: initial)),
    );

class _PointForm extends StatefulWidget {
  final LoopPlace? initial;
  const _PointForm({this.initial});
  @override
  State<_PointForm> createState() => _PointFormState();
}

class _PointFormState extends State<_PointForm> {
  late final _name = TextEditingController(text: widget.initial?.name);
  late final _lat = TextEditingController(
    text: widget.initial?.point[1].toString(),
  );
  late final _lon = TextEditingController(
    text: widget.initial?.point[0].toString(),
  );
  late String _kind = widget.initial?.kind ?? 'other';
  final _form = GlobalKey<FormState>();
  final _nameFocus = FocusNode(),
      _latFocus = FocusNode(),
      _lonFocus = FocusNode();

  @override
  void dispose() {
    _name.dispose();
    _lat.dispose();
    _lon.dispose();
    _nameFocus.dispose();
    _latFocus.dispose();
    _lonFocus.dispose();
    super.dispose();
  }

  double? _value(TextEditingController field) =>
      double.tryParse(field.text.trim().replaceAll(',', '.'));

  bool _dirty() {
    final initial = widget.initial;
    return _name.text.trim() != (initial?.name ?? '') ||
        _kind != (initial?.kind ?? 'other') ||
        _lat.text != (initial?.point[1].toString() ?? '') ||
        _lon.text != (initial?.point[0].toString() ?? '');
  }

  Future<void> _save() async {
    final invalid = _form.currentState!.validateGranularly();
    if (invalid.isNotEmpty) {
      final first = invalid.first;
      final field = first.widget as TextFormField;
      FocusScope.of(context).requestFocus(switch (field.controller) {
        final c when c == _name => _nameFocus,
        final c when c == _lat => _latFocus,
        _ => _lonFocus,
      });
      return;
    }
    Navigator.pop(
      context,
      LoopPlace(_name.text.trim(), [_value(_lon)!, _value(_lat)!], _kind),
    );
  }

  @override
  Widget build(BuildContext context) => UnsavedChanges(
    isDirty: _dirty,
    busy: false,
    onSave: _save,
    child: EventWorkspace(
      title: 'Choisir un lieu',
      body: SingleChildScrollView(
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        padding: const EdgeInsets.all(16),
        child: Form(
          key: _form,
          autovalidateMode: AutovalidateMode.onUserInteractionIfError,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 16,
            children: [
              const Text(
                'Recherchez un lieu avec l’IGN ou renseignez directement ses coordonnées.',
              ),
              SoloPlaceSearch(
                enabled: true,
                onSelect: (p) {
                  _name.text = p.$1;
                  _lat.text = p.$2[1].toString();
                  _lon.text = p.$2[0].toString();
                  FocusScope.of(context).unfocus();
                  WidgetsBinding.instance.addPostFrameCallback((_) {
                    final target = _nameFocus.context;
                    if (mounted && target != null) {
                      Scrollable.ensureVisible(target, alignment: .12);
                    }
                  });
                },
              ),
              EventPanel(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: 16,
                  children: [
                    const EventSectionTitle('Lieu à retenir'),
                    TextFormField(
                      focusNode: _nameFocus,
                      controller: _name,
                      textCapitalization: TextCapitalization.words,
                      textInputAction: TextInputAction.next,
                      maxLength: 80,
                      decoration: const InputDecoration(
                        labelText: 'Nom du lieu',
                        errorMaxLines: 5,
                      ),
                      validator: (v) =>
                          v == null || v.trim().isEmpty || v.trim().length > 80
                          ? 'Indiquez un nom de 1 à 80 caractères.'
                          : null,
                    ),
                    RideChoiceField(
                      icon: Icons.category_outlined,
                      label: 'Catégorie',
                      value: _kind,
                      options: placeKinds,
                      onChanged: (v) => setState(() => _kind = v),
                    ),
                    for (final (label, field, node, limit) in [
                      ('Latitude', _lat, _latFocus, 85),
                      ('Longitude', _lon, _lonFocus, 180),
                    ])
                      TextFormField(
                        controller: field,
                        focusNode: node,
                        textInputAction: field == _lat
                            ? TextInputAction.next
                            : TextInputAction.done,
                        onFieldSubmitted: field == _lon ? (_) => _save() : null,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                          signed: true,
                        ),
                        decoration: InputDecoration(
                          labelText: label,
                          errorMaxLines: 5,
                        ),
                        validator: (_) {
                          final number = _value(field);
                          return number == null ||
                                  !number.isFinite ||
                                  number.abs() > limit
                              ? 'Valeur attendue entre −$limit et $limit.'
                              : null;
                        },
                      ),
                  ],
                ),
              ),
              FilledButton.icon(
                onPressed: _save,
                icon: const Icon(Icons.check_rounded),
                label: const Text('Retenir ce lieu'),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

Future<List<LoopPlace>?> chooseCollection(
  BuildContext context,
  OfflineLibrary library, {
  LoopPlace? add,
}) => Navigator.push<List<LoopPlace>>(
  context,
  MaterialPageRoute(
    builder: (_) => LoopCollections(library: library, add: add),
  ),
);

class LoopCollections extends StatefulWidget {
  final OfflineLibrary library;
  final LoopPlace? add;
  const LoopCollections({super.key, required this.library, this.add});
  @override
  State<LoopCollections> createState() => _LoopCollectionsState();
}

class _LoopCollectionsState extends State<LoopCollections> {
  List<Json> _rows = [];
  final _selection = <int>{};
  int? _id;
  bool _busy = false, _loading = true;
  String? _error;
  VoidCallback? _resume;
  Uri? _link;
  late LoopPlace? _pending = widget.add;
  Json? get _current => _rows.where((c) => c['id'] == _id).firstOrNull;
  List<LoopPlace> get _places => [
    for (final raw in _current?['places'] ?? const []) LoopPlace.read(raw),
  ];
  bool get _active => mounted && !widget.library.closed;

  @override
  void initState() {
    super.initState();
    _request();
  }

  final _scroll = ScrollController();

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _request({
    Json? action,
    Set<int>? afterSave,
    VoidCallback? resume,
    bool adding = false,
  }) async {
    if (_busy || !_active) return;
    final previous = _current;
    setState(() {
      _busy = true;
      _error = null;
      _resume = null;
    });
    try {
      final data = await widget.library.api('/rider/collections', action);
      if (!_active) return;
      final rows = (data['collections'] as List).cast<Json>();
      final creating = action?['action'] == 'save' && action?['id'] == null;
      if (creating) {
        final ids = _rows.map((row) => row['id']).toSet();
        _id = rows.firstWhere((r) => !ids.contains(r['id']))['id'];
      }
      _rows = rows;
      if (_current == null) _id = rows.firstOrNull?['id'];
      if (adding) _pending = null;
      // Shares reference positions, not place IDs. Only apply the new order
      // once the server accepts it. Never reuse positions from another list.
      final same = previous?['id'] == _id;
      final changed = !same || previous?['revision'] != _current?['revision'];
      if (!same || (action == null && changed)) {
        _selection.clear();
      } else if (afterSave != null) {
        _selection
          ..clear()
          ..addAll(afterSave);
      }
      if (changed || action != null) _link = null;
      if (data['token'] case final String token) {
        _link = collectionLink(widget.library.session?.host ?? '', token);
        if (_link == null) _error = 'Lien indisponible sur ce serveur. Révoquez le partage avant de réessayer.';
      }
    } catch (e) {
      if (_active) {
        _error = loopIssue(e);
        _resume = resume;
      }
    } finally {
      if (_active) {
        setState(() {
          _busy = false;
          _loading = false;
        });
        if ((_error != null || _link != null) && _scroll.hasClients) {
          _scroll.jumpTo(0);
        }
      }
    }
  }

  Json _command(String action) => {
    'action': action,
    'id': _current!['id'],
    'revision': _current!['revision'],
  };
  Future<void> _save(
    List<LoopPlace> points, {
    String? title,
    List<int>? order,
    VoidCallback? resume,
    bool adding = false,
  }) => _request(
    action: {
      ..._command('save'),
      'name': title ?? _current!['name'],
      'places': [for (final p in points) p.json()],
    },
    adding: adding,
    resume: resume,
    afterSave: order == null
        ? null
        : {
            for (final (newIndex, oldIndex) in order.indexed)
              if (_selection.contains(oldIndex)) newIndex,
          },
  );

  Future<void> _move(int index, int delta) {
    final points = _places;
    final order = points.asMap().keys.toList();
    order.insert(index + delta, order.removeAt(index));
    return _save([for (final i in order) points[i]], order: order);
  }

  Future<void> _name(bool create, {String? draft}) async {
    final initial = create ? '' : _current!['name'] as String;
    final form = GlobalKey<FormState>();
    final result = await showRideSheet<String>(
      context: context,
      enableDrag: false,
      builder: (sheet) {
        void submit() {
          if (form.currentState!.validate()) form.currentState!.save();
        }

        return Form(
          key: form,
          child: RideSheetForm(
            title: create ? 'Nouvelle collection' : 'Renommer la collection',
            icon: create
                ? Icons.create_new_folder_outlined
                : Icons.drive_file_rename_outline,
            subtitle: !create && _current?['shared'] == true
                ? 'Renommer cette collection désactivera son lien de partage.'
                : 'Liste privée synchronisée sur votre compte.',
            footer: FilledButton(
              onPressed: submit,
              child: const Text('Enregistrer'),
            ),
            children: [
              TextFormField(
                initialValue: draft ?? initial,
                autovalidateMode: AutovalidateMode.onUserInteraction,
                autofocus: true,
                maxLength: 80,
                textCapitalization: TextCapitalization.sentences,
                textInputAction: TextInputAction.done,
                onFieldSubmitted: (_) => submit(),
                decoration: const InputDecoration(
                  labelText: 'Nom privé',
                  prefixIcon: Icon(Icons.lock_outline_rounded),
                ),
                validator: (v) => v == null || v.trim().isEmpty
                    ? 'Donnez un nom à votre collection.'
                    : null,
                onSaved: (v) => Navigator.pop(sheet, v!.trim()),
              ),
            ],
          ),
        );
      },
    );
    if (!_active || result == null || result == initial) return;
    void resume() => _name(create, draft: result);
    if (create) {
      await _request(
        resume: resume,
        adding: _pending != null,
        action: {
          'action': 'save',
          'name': result,
          'places': [if (_pending != null) _pending!.json()],
        },
      );
    } else {
      await _save(_places, title: result, resume: resume);
    }
  }

  Future<void> _edit([int? index, LoopPlace? draft]) async {
    final next = _places;
    final value = await choosePlace(
      context,
      initial: draft ?? (index == null ? _pending : next[index]),
    );
    if (!_active || value == null) return;
    if (index == null) {
      next.add(value);
    } else {
      final before = next[index];
      // Saving an untouched place would revoke the active sharing link.
      if (before.name == value.name &&
          before.kind == value.kind &&
          before.point[0] == value.point[0] &&
          before.point[1] == value.point[1]) {
        return;
      }
      next[index] = value;
    }
    await _save(next, adding: index == null, resume: () => _edit(index, value));
  }

  Future<void> _remove([int? index]) async {
    final places = _places;
    final ok = await showGlassConfirmationDialog(
      context: context,
      title: index == null
          ? 'Supprimer cette collection ?'
          : 'Retirer ce lieu ?',
      message: index == null
          ? 'La collection « ${_current!['name']} » et son éventuel lien seront supprimés.'
          : '« ${places[index].name} » sera retiré de cette liste.${_current!['shared'] == true ? ' Le lien de partage sera désactivé.' : ''}',
      confirmLabel: index == null ? 'Supprimer' : 'Retirer',
      destructiveConfirm: true,
    );
    if (ok != true || !_active) return;
    if (index == null) {
      await _request(action: _command('delete'));
    } else {
      final order = places.asMap().keys.toList()..removeAt(index);
      await _save(places..removeAt(index), order: order);
    }
  }

  Future<void> _preview() async {
    final places = _places;
    final selected = [
      for (final i in places.asMap().keys)
        if (_selection.contains(i)) i,
    ];
    final approval = await showRideSheet<List<int>>(
      context: context,
      builder: (sheet) => StatefulBuilder(
        builder: (_, rebuild) => RideSheetForm(
          title: 'Aperçu du partage',
          icon: Icons.ios_share_rounded,
          subtitle:
              '${selected.length} ${selected.length == 1 ? 'lieu sélectionné' : 'lieux sélectionnés'}',
          footer: FilledButton.icon(
            icon: const Icon(Icons.link_rounded),
            onPressed: selected.isEmpty
                ? null
                : () => Navigator.pop(sheet, selected),
            label: const Text('Créer le lien'),
          ),
          children: [
            if (selected.isEmpty)
              const Text(
                'Aucun lieu à partager. Fermez l’aperçu pour modifier la sélection.',
              )
            else
              const Text(
                'Toute personne disposant du lien verra ces lieux, leur catégorie et leurs coordonnées. Le lien précédent sera désactivé.',
              ),
            for (final i in selected)
              EventPanel(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 4,
                ),
                child: ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(places[i].name),
                  subtitle: Text(
                    '${placeKinds[places[i].kind]} · ${places[i].label}',
                  ),
                  trailing: IconButton(
                    tooltip: 'Retirer de l’aperçu',
                    icon: const Icon(Icons.remove_circle_outline),
                    onPressed: () => rebuild(() => selected.remove(i)),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
    if (!_active || approval == null) return;
    setState(() {
      _link = null;
      _selection
        ..clear()
        ..addAll(approval);
    });
    await _request(action: {..._command('share'), 'selection': approval});
  }

  Widget _selectionBar(List<LoopPlace> places) {
    final count = _selection.length;
    final compact =
        MediaQuery.sizeOf(context).height < 470 ||
        MediaQuery.textScalerOf(context).scale(330) >
            MediaQuery.sizeOf(context).width;
    void connect() => Navigator.pop(context, [
      for (final (i, p) in places.indexed)
        if (_selection.contains(i)) p,
    ]);
    final clear = IconButton(
      tooltip: 'Tout décocher',
      icon: const Icon(Icons.close_rounded),
      onPressed: _busy
          ? null
          : () => setState(() {
              _selection.clear();
              _link = null;
            }),
    );
    final action = FilledButton.icon(
      onPressed: _busy ? null : connect,
      icon: compact ? null : const Icon(Icons.route_outlined),
      label: Text(
        compact ? 'Relier ($count)' : 'Relier ces lieux',
        textAlign: TextAlign.center,
      ),
    );
    if (compact) {
      return Row(
        children: [
          clear,
          Expanded(child: action),
          IconButton(
            tooltip: 'Aperçu du partage',
            icon: const Icon(Icons.ios_share_rounded),
            onPressed: _busy ? null : _preview,
          ),
        ],
      );
    }
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 4,
      children: [
        Row(
          children: [
            clear,
            Semantics(
              liveRegion: true,
              label: '$count sur 10',
              excludeSemantics: true,
              child: Text(
                '$count / 10',
                style: Theme.of(context).textTheme.titleSmall,
              ),
            ),
            const Spacer(),
            TextButton.icon(
              onPressed: _busy ? null : _preview,
              icon: const Icon(Icons.ios_share_rounded),
              label: const Text('Aperçu du partage'),
            ),
          ],
        ),
        action,
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final item = _current, places = _places;
    final theme = Theme.of(context);
    final c = theme.colorScheme;
    return EventWorkspace(
      title: 'Collections',
      actions: [
        IconButton(
          onPressed: _busy ? null : _request,
          tooltip: 'Actualiser',
          icon: const Icon(Icons.refresh_rounded),
        ),
      ],
      bottomBar: _selection.isEmpty ? null : _selectionBar(places),
      body: AbsorbPointer(
        absorbing: _busy,
        child: ListView(
          controller: _scroll,
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
          children: [
            if (_busy) const LinearProgressIndicator(),
            if (_error case final message?)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Semantics(
                  liveRegion: true,
                  child: Text(message, style: TextStyle(color: c.error)),
                ),
              ),
            if (_resume case final resume?)
              OutlinedButton.icon(
                onPressed: resume,
                icon: const Icon(Icons.edit_note_rounded),
                label: const Text('Reprendre la saisie'),
              ),
            if (!_loading) ...[
              if (item == null) ...[
                Text('Mes envies de balade', style: theme.textTheme.titleLarge),
                const SizedBox(height: 8),
                const Text(
                  'Créez une liste privée pour retrouver vos lieux préférés et préparer une boucle.',
                ),
              ] else
                RideChoiceField<int>(
                  label: 'Collection privée',
                  icon: Icons.folder_special_outlined,
                  value: _id!,
                  options: {
                    for (final row in _rows)
                      row['id'] as int: row['name'] as String,
                  },
                  onChanged: (id) => setState(() {
                    _id = id;
                    _resume = null;
                    _selection.clear();
                    _link = null;
                    _error = null;
                  }),
                ),
              if (_pending case final point?)
                Padding(
                  padding: const EdgeInsets.only(top: 10),
                  child: Text(
                    'À ajouter · ${point.name}',
                    style: theme.textTheme.titleMedium,
                  ),
                ),
              if (_rows.length < 40)
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton.icon(
                    icon: const Icon(Icons.create_new_folder_outlined),
                    label: const Text('Nouvelle collection'),
                    onPressed: () => _name(true),
                  ),
                )
              else
                const Text('Vous avez atteint la limite de 40 collections.'),
            ],
            if (item != null) ...[
              if (item['shared'] == true)
                EventPanel(
                  highlighted: true,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    spacing: 6,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              'Lien actif',
                              style: theme.textTheme.titleMedium,
                            ),
                          ),
                          IconButton(
                            tooltip: 'Révoquer le lien',
                            icon: const Icon(Icons.link_off_rounded),
                            onPressed: () =>
                                _request(action: _command('revoke')),
                          ),
                        ],
                      ),
                      const Text(
                        'Modifier la liste ou son ordre désactive le lien.',
                      ),
                      if (_link case final link?) ...[
                        SelectableText(
                          link.toString(),
                          style: theme.textTheme.bodySmall,
                        ),
                        FilledButton.tonalIcon(
                          icon: const Icon(Icons.share_outlined),
                          label: const Text('Partager le lien'),
                          onPressed: () => SharePlus.instance.share(
                            ShareParams(text: link.toString()),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      '${places.length} lieu${places.length > 1 ? 'x' : ''}',
                      style: theme.textTheme.titleMedium,
                    ),
                  ),
                  IconButton(
                    tooltip: 'Renommer',
                    onPressed: () => _name(false),
                    icon: const Icon(Icons.edit_outlined),
                  ),
                  IconButton(
                    tooltip: 'Supprimer la collection',
                    onPressed: _remove,
                    icon: const Icon(Icons.delete_outline),
                  ),
                ],
              ),
              if (places.length < 80)
                OutlinedButton.icon(
                  onPressed: _edit,
                  icon: const Icon(Icons.add_location_alt_outlined),
                  label: Text(
                    _pending == null
                        ? 'Ajouter un lieu'
                        : 'Ajouter à cette collection',
                  ),
                )
              else
                const Text('Cette collection contient déjà 80 lieux.'),
              if (places.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 10),
                  child: Text(
                    _selection.length == 10
                        ? 'Dix lieux sélectionnés. Décochez un lieu pour en ajouter un autre.'
                        : 'Cochez jusqu’à dix lieux. Les flèches règlent l’ordre des visites.',
                    style: theme.textTheme.bodySmall,
                  ),
                ),
              for (final (i, p) in places.indexed)
                Padding(
                  padding: const EdgeInsets.only(top: 10),
                  child: EventPanel(
                    highlighted: _selection.contains(i),
                    padding: EdgeInsets.zero,
                    child: Column(
                      children: [
                        CheckboxListTile(
                          value: _selection.contains(i),
                          title: Text(
                            '${i + 1}. ${p.name}',
                            style: theme.textTheme.titleSmall,
                          ),
                          subtitle: Text('${placeKinds[p.kind]} · ${p.label}'),
                          onChanged:
                              !_selection.contains(i) && _selection.length >= 10
                              ? null
                              : (v) => setState(() {
                                  _link = null;
                                  if (v == true) {
                                    _selection.add(i);
                                  } else {
                                    _selection.remove(i);
                                  }
                                }),
                        ),
                        Wrap(
                          children: [
                            for (final delta in [-1, 1])
                              IconButton(
                                tooltip: delta < 0 ? 'Monter' : 'Descendre',
                                icon: Icon(
                                  delta < 0
                                      ? Icons.arrow_upward
                                      : Icons.arrow_downward,
                                ),
                                onPressed:
                                    i + delta < 0 || i + delta >= places.length
                                    ? null
                                    : () => _move(i, delta),
                              ),
                            IconButton(
                              tooltip: 'Modifier le lieu',
                              icon: const Icon(Icons.edit_outlined),
                              onPressed: () => _edit(i),
                            ),
                            IconButton(
                              tooltip: 'Retirer le lieu',
                              icon: const Icon(Icons.remove_circle_outline),
                              onPressed: () => _remove(i),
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
    );
  }
}
