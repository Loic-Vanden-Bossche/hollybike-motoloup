import 'package:hollybike/ui/widgets/modal/ride_sheet.dart';
import 'package:material_ui/material_ui.dart';

import 'group_sheets.dart';
import 'outing_board.dart';
import 'ride_group.dart';

Future<void> composePost(
  BuildContext context,
  RideGroup group,
  BoardSave save, {
  BoardPost? post,
  int? branch,
  String? branchTitle,
}) => showGroupSheet<void>(
  context,
  _PostEditor(
    group: group,
    save: save,
    post: post,
    branch: branch,
    branchTitle: branchTitle,
  ),
);

class _PostEditor extends StatefulWidget {
  final RideGroup group;
  final BoardSave save;
  final BoardPost? post;
  final int? branch;
  final String? branchTitle;
  const _PostEditor({
    required this.group,
    required this.save,
    this.post,
    this.branch,
    this.branchTitle,
  });
  @override
  State<_PostEditor> createState() => _PostEditorState();
}

class _PostEditorState extends State<_PostEditor> {
  late final _body = TextEditingController(text: widget.post?.text);
  final _before = TextEditingController(), _after = TextEditingController();
  final _options = List.generate(5, (_) => TextEditingController());
  int _count = 2;
  late bool _announcement = widget.branch != null;
  bool _required = false, _pinned = false;
  bool _meeting = false, _poll = false, _saving = false;
  String? _pace, _error;

  @override
  void dispose() {
    for (final c in [_body, _before, _after, ..._options]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _send() async {
    if (_saving) return;
    void fail(String error) => setState(() => _error = error);
    if (_meeting &&
        (_before.text.trim().isEmpty || _after.text.trim().isEmpty)) {
      return fail('Précisez les deux rendez-vous.');
    }
    final text = [
      if (_meeting) ...[
        'Ancien rendez-vous · ${_before.text.trim()}',
        'Nouveau rendez-vous · ${_after.text.trim()}',
      ],
      _body.text.trim(),
    ].join('\n').trim();
    if (text.isEmpty || text.length > 1000) {
      return fail('Saisissez entre 1 et 1 000 caractères au total.');
    }
    final options = [for (final c in _options.take(_count)) c.text.trim()];
    if (_poll &&
        (options.any((o) => o.isEmpty || o.length > 80) ||
            options.map((o) => o.toLowerCase()).toSet().length != _count)) {
      return fail('Saisissez des choix différents de 1 à 80 caractères.');
    }
    setState(() => _saving = true);
    final post = widget.post;
    final error = await widget.save({
      if (post != null)
        ...post.change('edit')
      else ...{
        'action': 'post',
        if (_pace != null) 'pace': _pace,
        'branch': ?widget.branch,
        if (_announcement) 'announcement': true,
        if (_announcement && _required) 'required': true,
        if (_pinned) 'pinned': true,
        if (_poll) 'options': options,
      },
      'text': text,
    });
    if (!mounted) return;
    if (error == null) {
      Navigator.pop(context);
    } else {
      setState(() {
        _saving = false;
        _error = error;
      });
    }
  }

  Widget _toggle(String label, bool value, ValueChanged<bool> update) =>
      SwitchListTile(
        contentPadding: EdgeInsets.zero,
        title: Text(label),
        value: value,
        onChanged: (v) => setState(() => update(v)),
      );

  Widget _field(
    String label,
    TextEditingController c, {
    int limit = 80,
    int lines = 1,
  }) => TextField(
    controller: c,
    minLines: lines,
    maxLines: lines == 1 ? 1 : 7,
    maxLength: limit,
    decoration: InputDecoration(labelText: label, counterText: ''),
  );

  @override
  Widget build(BuildContext context) {
    final editing = widget.post != null;
    final manager = !editing && widget.group.me.organizer;
    return AbsorbPointer(
      absorbing: _saving,
      child: Column(
        spacing: 10,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          RideSheetHeader(
            title: editing ? 'Modifier le message' : 'Écrire un message',
          ),
          if (manager)
            _toggle('Changement de rendez-vous', _meeting, (v) {
              _meeting = v;
              _announcement = _required = v;
            }),
          if (_meeting) ...[
            _field('Ancien rendez-vous', _before, limit: 200),
            _field('Nouveau rendez-vous', _after, limit: 200),
          ],
          _field(
            _meeting ? 'Note facultative' : 'Message',
            _body,
            limit: 1000,
            lines: 3,
          ),
          if (widget.post?.required == true)
            const Text('La nouvelle version devra être confirmée à nouveau.'),
          if (manager) ...[
            if (widget.branch != null)
              Text('Destinataires · ${widget.branchTitle}')
            else
              DropdownButtonFormField<String>(
                initialValue: _pace ?? 'all',
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Destinataires'),
                items: [
                  const DropdownMenuItem(
                    value: 'all',
                    child: Text('Tous les inscrits'),
                  ),
                  for (final entry in ridePaces.entries)
                    if (widget.group.members.any((m) => m.pace == entry.key))
                      DropdownMenuItem(
                        value: entry.key,
                        child: Text(entry.value),
                      ),
                ],
                onChanged: (v) => setState(() => _pace = v == 'all' ? null : v),
              ),
            if (widget.branch == null)
              _toggle('Annonce', _announcement, (v) => _announcement = v),
            if (_announcement)
              _toggle(
                'Demander une confirmation de lecture',
                _required,
                (v) => _required = v,
              ),
            _toggle('Épingler', _pinned, (v) => _pinned = v),
          ],
          if (!editing) _toggle('Ajouter un sondage', _poll, (v) => _poll = v),
          if (_poll) ...[
            for (final (i, c) in _options.take(_count).indexed)
              _field('Choix ${i + 1}', c),
            Wrap(
              children: [
                if (_count < 5)
                  TextButton(
                    onPressed: () => setState(() => _count++),
                    child: const Text('Ajouter un choix'),
                  ),
                if (_count > 2)
                  TextButton(
                    onPressed: () => setState(() => _count--),
                    child: const Text('Retirer le dernier choix'),
                  ),
              ],
            ),
          ],
          if (_error case final message?)
            Text(
              message,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          FilledButton(
            onPressed: _saving ? null : _send,
            child: Text(editing ? 'Enregistrer' : 'Envoyer'),
          ),
        ],
      ),
    );
  }
}
