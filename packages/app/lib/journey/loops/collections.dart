import 'package:hollybike/event/widgets/event_workspace.dart';
import 'package:hollybike/offline/library.dart';
import 'package:hollybike/solo/solo_destination.dart';
import 'package:hollybike/ui/widgets/modal/glass_confirmation_dialog.dart';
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
  String? _error;
  @override
  void dispose() {
    _name.dispose();
    _lat.dispose();
    _lon.dispose();
    super.dispose();
  }

  void _save() {
    final lat = double.tryParse(_lat.text.trim().replaceAll(',', '.'));
    final lon = double.tryParse(_lon.text.trim().replaceAll(',', '.'));
    if (_name.text.trim().isEmpty ||
        _name.text.trim().length > 80 ||
        lat == null ||
        lon == null ||
        !lat.isFinite ||
        !lon.isFinite ||
        lat.abs() > 85 ||
        lon.abs() > 180) {
      setState(
        () => _error = 'Indiquez un nom, une latitude entre −85 et 85 et une longitude entre −180 et 180.',
      );
      return;
    }
    Navigator.pop(context, LoopPlace(_name.text.trim(), [lon, lat], _kind));
  }

  @override
  Widget build(BuildContext context) => EventWorkspace(
    title: 'Choisir un lieu',
    body: ListView(
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      padding: const EdgeInsets.all(16),
      children: [
        const Text(
          'Recherchez un lieu avec l’IGN ou renseignez directement ses coordonnées.',
        ),
        const SizedBox(height: 12),
        SoloPlaceSearch(
          enabled: true,
          onSelect: (p) {
            _name.text = p.$1;
            _lat.text = p.$2[1].toString();
            _lon.text = p.$2[0].toString();
            setState(() => _error = null);
          },
        ),
        const Divider(height: 32),
        TextField(
          controller: _name,
          textCapitalization: TextCapitalization.words,
          textInputAction: TextInputAction.next,
          maxLength: 80,
          decoration: const InputDecoration(labelText: 'Nom du lieu'),
        ),
        Wrap(
          spacing: 6,
          children: [
            for (final k in placeKinds.entries)
              ChoiceChip(
                label: Text(k.value),
                selected: _kind == k.key,
                onSelected: (_) => setState(() => _kind = k.key),
              ),
          ],
        ),
        for (final (label, controller) in [
          ('Latitude', _lat),
          ('Longitude', _lon),
        ])
          Padding(
            padding: const EdgeInsets.only(top: 14),
            child: TextField(
              controller: controller,
              textInputAction: controller == _lat
                  ? TextInputAction.next
                  : TextInputAction.done,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
                signed: true,
              ),
              decoration: InputDecoration(labelText: label),
            ),
          ),
        if (_error != null)
          Text(
            _error!,
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
        const SizedBox(height: 16),
        FilledButton(onPressed: _save, child: const Text('Retenir ce lieu')),
      ],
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

  Future<void> _request([Json? action]) async {
    if (_busy || !_active) return;
    setState(() {
      _busy = true;
      _error = null;
      _link = null;
    });
    try {
      final data = await widget.library.api('/rider/collections', action);
      if (!_active) return;
      final rows = (data['collections'] as List).cast<Json>();
      final ids = _rows.map((row) => row['id']).toSet();
      _rows = rows;
      if (action?['action'] == 'save' && action?['id'] == null) {
        _id = rows.firstWhere((r) => !ids.contains(r['id']))['id'];
      }
      if (_current == null) _id = rows.firstOrNull?['id'];
      if (action?['action'] == 'save') _pending = null;
      if (action?['action'] != 'share' && action?['action'] != 'revoke') {
        _selection.clear();
      }
      if (data['token'] case final String token) {
        _link = collectionLink(widget.library.session?.host ?? '', token);
        if (_link == null) _error = 'Lien indisponible sur ce serveur. Révoquez le partage avant de réessayer.';
      }
    } catch (e) {
      if (_active) _error = loopIssue(e);
    } finally {
      if (_active) {
        setState(() {
          _busy = false;
          _loading = false;
        });
      }
    }
  }

  Json _command(String action) => {
    'action': action,
    'id': _current!['id'],
    'revision': _current!['revision'],
  };
  Future<void> _save(List<LoopPlace> points, {String? title}) async {
    await _request({
      ..._command('save'),
      'name': title ?? _current!['name'],
      'places': [for (final p in points) p.json()],
    });
  }

  Future<void> _name(bool create) async {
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
                initialValue: initial,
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
    if (!_active || result == null) return;
    if (create) {
      await _request({
        'action': 'save',
        'name': result,
        'places': [if (_pending != null) _pending!.json()],
      });
    } else {
      await _save(_places, title: result);
    }
  }

  Future<void> _edit([int? index]) async {
    final next = _places;
    final value = await choosePlace(
      context,
      initial: index == null ? _pending : next[index],
    );
    if (!_active || value == null) return;
    if (index == null) {
      next.add(value);
    } else {
      next[index] = value;
    }
    await _save(next);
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
      await _request(_command('delete'));
    } else {
      await _save(places..removeAt(index));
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
      _selection
        ..clear()
        ..addAll(approval);
    });
    await _request({..._command('share'), 'selection': approval});
  }

  @override
  Widget build(BuildContext context) {
    final item = _current, places = _places;
    final theme = Theme.of(context);
    return EventWorkspace(
      title: 'Collections',
      actions: [
        IconButton(
          onPressed: _busy ? null : () => _request(),
          tooltip: 'Actualiser',
          icon: const Icon(Icons.refresh_rounded),
        ),
      ],
      body: AbsorbPointer(
        absorbing: _busy,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 34),
          children: [
            Text('Mes envies de balade', style: theme.textTheme.titleLarge),
            const Text(
              'Listes privées synchronisées sur votre compte. Choisissez jusqu’à dix lieux à relier dans l’ordre affiché.',
            ),
            if (_pending != null)
              Text(
                'À ajouter · ${_pending!.name}',
                style: theme.textTheme.titleMedium,
              ),
            const SizedBox(height: 10),
            if (_busy) const LinearProgressIndicator(),
            if (_error != null)
              Text(_error!, style: TextStyle(color: theme.colorScheme.error)),
            if (!_loading)
              Wrap(
                spacing: 8,
                children: [
                  for (final row in _rows)
                    ChoiceChip(
                      label: Text(row['name']),
                      selected: row['id'] == _id,
                      onSelected: (_) => setState(() {
                        _id = row['id'];
                        _selection.clear();
                        _link = null;
                        _error = null;
                      }),
                    ),
                  ActionChip(
                    avatar: const Icon(Icons.add),
                    label: const Text('Nouvelle collection'),
                    onPressed: () => _name(true),
                  ),
                ],
              ),
            if (item != null) ...[
              if (item['shared'] == true)
                EventPanel(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: ListTile(
                    title: const Text('Lien actif'),
                    subtitle: const Text(
                      'Une modification ou une suppression désactive ce lien.',
                    ),
                    trailing: IconButton(
                      tooltip: 'Révoquer le lien',
                      icon: const Icon(Icons.link_off_rounded),
                      onPressed: () => _request(_command('revoke')),
                    ),
                  ),
                ),
              if (_link != null) ...[
                SelectableText(_link!.toString()),
                FilledButton.tonalIcon(
                  icon: const Icon(Icons.share_outlined),
                  label: const Text('Partager le lien'),
                  onPressed: () => SharePlus.instance.share(
                    ShareParams(text: _link.toString()),
                  ),
                ),
              ],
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
              OutlinedButton.icon(
                onPressed: places.length >= 80 ? null : _edit,
                icon: const Icon(Icons.add_location_alt_outlined),
                label: Text(
                  _pending == null
                      ? 'Ajouter un lieu'
                      : 'Ajouter à cette collection',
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
                          title: Text('${i + 1}. ${p.name}'),
                          subtitle: Text('${placeKinds[p.kind]} · ${p.label}'),
                          onChanged:
                              !_selection.contains(i) && _selection.length >= 10
                              ? null
                              : (v) => setState(() {
                                  if (v == true) {
                                    _selection.add(i);
                                  } else {
                                    _selection.remove(i);
                                  }
                                  _link = null;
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
                                    : () {
                                        final next = _places;
                                        next.insert(
                                          i + delta,
                                          next.removeAt(i),
                                        );
                                        _save(next);
                                      },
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
              const SizedBox(height: 14),
              FilledButton.icon(
                onPressed: _selection.isEmpty
                    ? null
                    : () => Navigator.pop(context, [
                        for (final (i, p) in places.indexed)
                          if (_selection.contains(i)) p,
                      ]),
                icon: const Icon(Icons.route_outlined),
                label: const Text('Relier ces lieux'),
              ),
              TextButton.icon(
                onPressed: _selection.isEmpty ? null : _preview,
                icon: const Icon(Icons.ios_share_rounded),
                label: const Text('Aperçu du partage'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
