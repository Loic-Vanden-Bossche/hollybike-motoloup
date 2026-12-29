import 'dart:convert';

import 'package:hollybike/ui/widgets/modal/glass_confirmation_dialog.dart';
import 'package:hollybike/ui/widgets/unsaved_changes.dart';
import 'package:flutter/services.dart';
import 'package:hollybike/event/types/euros.dart';
import 'package:hollybike/event/types/event_expense.dart';
import 'package:hollybike/event/types/event_summary.dart';
import 'package:hollybike/event/types/expense_sharing.dart';
import 'package:hollybike/ui/widgets/inputs/glass_input_decoration.dart';
import 'package:material_ui/material_ui.dart';

class AddExpenseModal extends StatefulWidget {
  final ExpenseStatement statement;
  final EventExpense? expense;
  final String? day;
  final Future<void> Function(ExpenseDraft) save;

  const AddExpenseModal({
    super.key,
    required this.statement,
    this.expense,
    this.day,
    required this.save,
  });

  @override
  State<AddExpenseModal> createState() => _AddExpenseModalState();
}

class _AddExpenseModalState extends State<AddExpenseModal> {
  late final _name = TextEditingController(text: widget.expense?.name);
  late final _note = TextEditingController(text: widget.expense?.description);
  late final _amount = _money(widget.expense?.amount);
  late final _people = widget.statement.active.toList()
    ..sort(
      (a, b) => widget.statement.name(a).compareTo(widget.statement.name(b)),
    );
  late final _parts = {
    for (final id in _people) id: _money(widget.expense?.split?.shares[id]),
  };
  late final _selected =
      widget.expense?.split?.shares.keys.toSet() ?? _people.toSet();
  late SplitMode _mode = widget.expense?.split?.mode ?? SplitMode.budget;
  late int? _payer =
      widget.expense?.split?.payer ??
      (_people.contains(widget.statement.me) ? widget.statement.me : null);
  late int? _service = widget.expense?.split?.service;
  late final _benefits = widget.statement.benefits.toList()
    ..sort((a, b) {
      final aHere = a['date'] == widget.day, bHere = b['date'] == widget.day;
      if (aHere != bHere) return aHere ? -1 : 1;
      return (a['date'] as String).compareTo(b['date']);
    });
  bool _saving = false;
  late final String _initialValues;

  String _values() => jsonEncode([
    _name.text,
    _amount.text,
    _note.text,
    _mode.name,
    _service,
    if (_mode != SplitMode.budget) ...[
      _payer,
      for (final id in _selected.toList()..sort())
        [id, if (_custom) _parts[id]?.text],
    ],
  ]);

  @override
  void initState() {
    super.initState();
    _initialValues = _values();
  }

  void _fromService(int? id) {
    if (id == null) return;
    setState(() {
      _error = null;
      _service = id == 0 ? null : id;
      if (_service == null) return;
      final item = _benefits.firstWhere((b) => b['id'] == _service);
      if (_name.text.isEmpty) _name.text = item['name'];
      _selected
        ..clear()
        ..addAll((item['users'] as List).cast<int>().where(_people.contains));
      _mode = _selected.length == 1 ? SplitMode.individual : SplitMode.equal;
      if (_selected.isEmpty) {
        _error = 'Aucune place confirmée. Choisissez les bénéficiaires.';
      }
    });
  }

  Future<bool> _review(Map<int, int> shares) async {
    final previous = widget.expense?.split?.shares ?? {};
    final ids = {...shares.keys, ...previous.keys}.toList()..sort();
    return await showGlassConfirmationDialog(
          context: context,
          title: 'Vérifier la répartition',
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 10,
            children: [
              Text(
                'Payé par ${_person(_payer!)} · ${formatEventMoney(_cents)}',
              ),
              for (final id in ids)
                Text(
                  '${_person(id)} · ${previous[id] != null && previous[id] != shares[id] ? "${formatEventMoney(previous[id]!)} → " : ""}${shares[id] == null ? "Retiré" : formatEventMoney(shares[id]!)}',
                ),
              if (!_custom && _cents % shares.length != 0)
                const Text(
                  'Les centimes restants vont aux premiers bénéficiaires dans cette liste.',
                ),
              const Text(
                'Une modification ultérieure des présences ne changera pas ces parts.',
              ),
            ],
          ),
          confirmLabel: 'Enregistrer',
        ) ??
        false;
  }

  String? _error;

  TextEditingController _money(int? value) =>
      TextEditingController(text: editableEuros(value));

  @override
  void dispose() {
    for (final c in [_name, _amount, _note, ..._parts.values]) {
      c.dispose();
    }
    super.dispose();
  }

  int get _cents => euroCents(_amount.text) ?? 0;
  bool get _custom => _mode == SplitMode.custom;
  bool get _individual => _mode == SplitMode.individual;
  Map<int, int> get _shares => _custom
      ? {for (final id in _selected) id: euroCents(_parts[id]?.text) ?? 0}
      : ExpenseSplit.divide(_cents, _selected);

  void _switch(SplitMode mode) {
    setState(() {
      _error = null;
      if (mode == SplitMode.custom && !_custom) {
        for (final e in _shares.entries) {
          if (_parts[e.key]?.text.isEmpty == true) {
            _parts[e.key]!.text = editableEuros(e.value);
          }
        }
      }
      if (mode == SplitMode.individual) {
        _selected.clear();
        if (_payer != null) _selected.add(_payer!);
      } else if ((_individual && _service == null) ||
          _mode == SplitMode.budget) {
        _selected
          ..clear()
          ..addAll(_people);
      }
      if (mode == SplitMode.budget) _service = null;
      _mode = mode;
    });
  }

  Future<void> _submit() async {
    if (_saving) return;
    final amount = _cents;
    final shares = _shares;
    String? error;
    if (_name.text.trim().isEmpty || amount == 0) {
      error = 'Précisez le nom et un montant positif.';
    } else if (_mode != SplitMode.budget) {
      if (!_people.contains(_payer) ||
          !_people.toSet().containsAll(_selected)) {
        error =
            'Rechoisissez le payeur et les bénéficiaires parmi les inscrits.';
      } else if (_individual && _selected.length != 1) {
        error = 'Sélectionnez un bénéficiaire.';
      } else if (!_individual && _selected.length < 2) {
        error = 'Sélectionnez au moins deux bénéficiaires.';
      } else if (shares.values.any((n) => n <= 0) ||
          shares.values.fold<int>(0, (a, b) => a + b) != amount) {
        error = 'Répartissez le montant exact, au moins 0,01 € par personne.';
      }
    }
    setState(() {
      _error = error;
      _saving = error == null;
    });
    if (error != null) return;
    if (_mode != SplitMode.budget &&
        (_service != null || widget.expense?.split?.service != null)) {
      final ok = await _review(shares);
      if (!mounted) return;
      if (!ok) {
        setState(() => _saving = false);
        return;
      }
    }
    try {
      await widget.save((
        name: _name.text.trim(),
        description: _note.text.trim(),
        amount: amount,
        split: _mode == SplitMode.budget
            ? const ExpenseSplit(SplitMode.budget, null, {})
            : ExpenseSplit(_mode, _payer, shares, service: _service),
      ));
      if (mounted) Navigator.of(context).pop(true);
    } catch (_) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = 'Enregistrement impossible. Vérifiez la connexion et les inscrits.';
        });
      }
    }
  }

  Widget _field(
    String label,
    TextEditingController controller, {
    bool money = false,
  }) => TextField(
    controller: controller,
    enabled: !_saving,
    keyboardType: money
        ? const TextInputType.numberWithOptions(decimal: true)
        : TextInputType.text,
    textCapitalization: money
        ? TextCapitalization.none
        : TextCapitalization.sentences,
    inputFormatters: money ? null : [LengthLimitingTextInputFormatter(2048)],
    onChanged: (_) => setState(() => _error = null),
    decoration: buildGlassInputDecoration(context, labelText: label).copyWith(
      suffixText: money ? '€' : null,
      hintText: money ? '25,50' : null,
      errorText:
          money &&
              controller.text.isNotEmpty &&
              euroCents(controller.text) == null
          ? 'Montant attendu en euros, par exemple 25,50'
          : null,
      errorMaxLines: 2,
    ),
  );

  String _person(int id) {
    final name = widget.statement.name(id);
    final suffix =
        widget.statement.members.values.where((n) => n == name).length > 1
        ? ' · #$id'
        : '';
    return '$name$suffix${id == widget.statement.me ? " (moi)" : ""}';
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final shares = _shares;
    final left = _cents - shares.values.fold<int>(0, (a, b) => a + b);
    final absent = _selected.difference(_people.toSet());
    final duration = MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : const Duration(milliseconds: 220);
    return UnsavedChanges(
      isDirty: () => _initialValues != _values(),
      busy: _saving,
      onSave: _submit,
      child: Scaffold(
        backgroundColor: scheme.primary,
        appBar: AppBar(
          title: Text(
            widget.expense == null
                ? 'Ajouter une dépense'
                : 'Modifier la dépense',
            style: Theme.of(context).textTheme.titleMedium,
          ),
        ),
        body: SafeArea(
          child: Column(
            children: [
              Expanded(
                child: AbsorbPointer(
                  absorbing: _saving,
                  child: ListView(
                    padding: const EdgeInsets.all(16),
                    children: [
                      _field('Nom de la dépense', _name),
                      const SizedBox(height: 12),
                      _field('Montant total', _amount, money: true),
                      const SizedBox(height: 12),
                      _field('Description (facultatif)', _note),
                      const SizedBox(height: 20),
                      if (_cents > 0)
                        Text(
                          'Total · ${formatEventMoney(_cents)}',
                          style: Theme.of(context).textTheme.titleSmall
                              ?.copyWith(color: scheme.secondary),
                        ),
                      if (_benefits.isNotEmpty || _service != null) ...[
                        const SizedBox(height: 14),
                        DropdownButtonFormField<int>(
                          key: ValueKey('service-$_service'),
                          initialValue: _service ?? 0,
                          isExpanded: true,
                          decoration: buildGlassInputDecoration(
                            context,
                            labelText: 'Prestation',
                          ),
                          items: [
                            const DropdownMenuItem(
                              value: 0,
                              child: Text('Sans prestation'),
                            ),
                            if (_service != null &&
                                !_benefits.any((b) => b['id'] == _service))
                              DropdownMenuItem(
                                value: _service,
                                enabled: false,
                                child: const Text('Ancienne prestation'),
                              ),
                            for (final b in _benefits)
                              DropdownMenuItem(
                                value: b['id'],
                                child: Text(
                                  "${(b['date'] as String).split('-').reversed.join('/')} · ${b['name']} · ${(b['users'] as List).length}",
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                          ],
                          onChanged: _fromService,
                        ),
                        const SizedBox(height: 8),
                        Text(
                          _service == null
                              ? 'Choisissez une prestation pour proposer les inscrits confirmés.'
                              : 'Vérifiez les personnes présentes et corrigez leurs parts si nécessaire.',
                        ),
                        const SizedBox(height: 16),
                      ],
                      Text(
                        'Répartition',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        runSpacing: 4,
                        children: [
                          for (final mode in SplitMode.values)
                            ChoiceChip(
                              label: Text(mode.label),
                              selected: _mode == mode,
                              showCheckmark: false,
                              onSelected: (_) => _switch(mode),
                            ),
                        ],
                      ),
                      const SizedBox(height: 14),
                      if (_mode == SplitMode.budget)
                        const Text(
                          'Comptabilisée dans le budget de la sortie, sans remboursement entre participants.',
                        )
                      else if (_people.isEmpty)
                        const Text(
                          'Il faut des inscrits pour répartir cette dépense.',
                        )
                      else ...[
                        DropdownButtonFormField<int>(
                          key: ValueKey(_payer),
                          initialValue: _people.contains(_payer)
                              ? _payer
                              : null,
                          isExpanded: true,
                          decoration: buildGlassInputDecoration(
                            context,
                            labelText: 'Payé par',
                          ),
                          items: [
                            for (final id in _people)
                              DropdownMenuItem(
                                value: id,
                                child: Text(
                                  _person(id),
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                          ],
                          onChanged: (id) => setState(() {
                            if (_individual &&
                                _service == null &&
                                _selected.length == 1 &&
                                _selected.contains(_payer) &&
                                id != null) {
                              _selected
                                ..clear()
                                ..add(id);
                            }
                            _payer = id;
                          }),
                        ),
                        const SizedBox(height: 12),
                        if (absent.isNotEmpty ||
                            (_payer != null && !_people.contains(_payer)))
                          TextButton(
                            onPressed: () => setState(() {
                              _selected.removeAll(absent);
                              if (!_people.contains(_payer)) _payer = null;
                            }),
                            child: const Text(
                              'Retirer les anciens inscrits de la répartition',
                            ),
                          ),
                        Wrap(
                          crossAxisAlignment: WrapCrossAlignment.center,
                          spacing: 12,
                          children: [
                            Text(
                              _individual
                                  ? 'Bénéficiaire'
                                  : 'Bénéficiaires · ${_selected.length}',
                              style: Theme.of(context).textTheme.titleSmall,
                            ),
                            if (!_individual)
                              TextButton(
                                onPressed: () => setState(() {
                                  if (_selected.containsAll(_people)) {
                                    _selected.clear();
                                  } else {
                                    _selected.addAll(_people);
                                  }
                                }),
                                child: Text(
                                  _selected.containsAll(_people)
                                      ? 'Désélectionner'
                                      : 'Tout sélectionner',
                                ),
                              ),
                          ],
                        ),
                        for (final id in _people)
                          Padding(
                            padding: const EdgeInsets.only(top: 8),
                            child: AnimatedContainer(
                              duration: duration,
                              decoration: BoxDecoration(
                                color: _selected.contains(id)
                                    ? scheme.secondary.withValues(alpha: .09)
                                    : scheme.primaryContainer,
                                borderRadius: BorderRadius.circular(16),
                              ),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                              ),
                              child: Column(
                                children: [
                                  InkWell(
                                    onTap: () => setState(() {
                                      if (_individual) _selected.clear();
                                      if (!_selected.add(id)) {
                                        _selected.remove(id);
                                      }
                                    }),
                                    child: ConstrainedBox(
                                      constraints: const BoxConstraints(
                                        minHeight: 52,
                                      ),
                                      child: Row(
                                        children: [
                                          Icon(
                                            _selected.contains(id)
                                                ? Icons.check_circle_rounded
                                                : Icons.circle_outlined,
                                            color: _selected.contains(id)
                                                ? scheme.secondary
                                                : scheme.onPrimaryContainer,
                                            size: 21,
                                          ),
                                          const SizedBox(width: 10),
                                          Expanded(child: Text(_person(id))),
                                          if (!_custom &&
                                              shares.containsKey(id))
                                            Flexible(
                                              child: Text(
                                                formatEventMoney(shares[id]!),
                                                textAlign: TextAlign.end,
                                              ),
                                            ),
                                        ],
                                      ),
                                    ),
                                  ),
                                  if (_custom && shares.containsKey(id))
                                    Padding(
                                      padding: const EdgeInsets.only(
                                        bottom: 12,
                                      ),
                                      child: _field(
                                        'Part de ${widget.statement.name(id)}',
                                        _parts[id]!,
                                        money: true,
                                      ),
                                    ),
                                ],
                              ),
                            ),
                          ),
                      ],
                      const SizedBox(height: 14),
                      const Text(
                        'Le justificatif peut être ajouté depuis le menu de la dépense après enregistrement.',
                      ),
                    ],
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (_custom)
                      Text(
                        left == 0
                            ? 'Montant entièrement réparti'
                            : '${left > 0 ? "Reste à répartir" : "En trop"} · ${formatEventMoney(left.abs())}',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: left < 0 ? scheme.error : scheme.secondary,
                        ),
                      ),
                    if (_error != null)
                      Semantics(
                        liveRegion: true,
                        child: Text(
                          _error!,
                          style: TextStyle(color: scheme.error),
                        ),
                      ),
                    const SizedBox(height: 6),
                    FilledButton(
                      onPressed: _saving ? null : _submit,
                      child: Text(
                        _saving
                            ? 'Enregistrement…'
                            : _service != null && _mode != SplitMode.budget
                            ? 'Vérifier la répartition'
                            : 'Enregistrer',
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
