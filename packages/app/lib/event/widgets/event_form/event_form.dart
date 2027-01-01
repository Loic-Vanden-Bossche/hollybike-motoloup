/*
  Hollybike Mobile Flutter application
  Made by enzoSoa (Enzo SOARES) and Loïc Vanden Bossche
*/

import 'package:hollybike/event/practice/sections.dart';
import 'package:hollybike/theme/spacing.dart';
import 'package:hollybike/ui/widgets/modal/ride_sheet.dart';
import 'package:hollybike/ui/widgets/unsaved_changes.dart';
import 'package:material_ui/material_ui.dart';
import 'package:hollybike/event/types/event_form_data.dart';
import 'package:hollybike/event/polls/ride_poll.dart';
import 'package:hollybike/event/widgets/event_form/event_date_input.dart';
import 'package:hollybike/event/widgets/event_form/event_form_description_field.dart';
import 'package:hollybike/ui/widgets/inputs/ride_switch.dart';
import 'package:hollybike/ui/widgets/ride_actions.dart';

import '../../../shared/utils/dates.dart';
import 'event_date_range_input.dart';
import 'event_date_warning_dialog.dart';
import 'event_form_name_field.dart';
import 'event_time_input.dart';

class EventForm extends StatefulWidget {
  final Future<bool> Function(EventFormData) onSubmit;

  final String submitButtonText;
  final ValueChanged<PollProposal>? onPoll;
  final bool canEditDates;
  final bool enforceNoPastDates;
  final EventFormData? initialData;

  const EventForm({
    super.key,
    required this.onSubmit,
    required this.submitButtonText,
    required this.canEditDates,
    this.enforceNoPastDates = false,
    this.initialData,
    this.onPoll,
  });

  @override
  State<EventForm> createState() => _EventFormState();
}

class _EventFormState extends State<EventForm> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _descriptionController = TextEditingController();

  bool _revealDates = false;
  final ScrollController _scrollController = ScrollController();

  var _dateRange = DateTimeRange(start: DateTime.now(), end: DateTime.now());
  var _date = DateTime.now();
  var _startTime = TimeOfDay.now();
  var _endTime = TimeOfDay.now();
  var _selectEndDate = false;

  late String _activity = widget.initialData?.activity ?? 'moto';
  late int? _section = widget.initialData?.sectionId;
  bool _saving = false;
  bool _failed = false;
  late final (String, String, DateTime, TimeOfDay, DateTime?, TimeOfDay?)
  _original;

  // Compare only editable values, not the focus, cursor or hidden end time.
  (String, String, DateTime, TimeOfDay, DateTime?, TimeOfDay?) get _values => (
    _nameController.text,
    _descriptionController.text,
    DateUtils.dateOnly(_dateRange.start),
    _startTime,
    _selectEndDate ? DateUtils.dateOnly(_dateRange.end) : null,
    _selectEndDate ? _endTime : null,
  );

  @override
  void dispose() {
    _nameController.dispose();
    _descriptionController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();

    if (widget.initialData != null) {
      _initInitialValues();
    } else {
      _initDefaultValues();
    }

    _original = _values;
  }

  @override
  Widget build(BuildContext context) => UnsavedChanges(
    isDirty: () =>
        _values != _original ||
        _activity != (widget.initialData?.activity ?? 'moto') ||
        _section != widget.initialData?.sectionId,
    busy: _saving,
    onSave: _onSubmit,
    child: AbsorbPointer(absorbing: _saving, child: _form(context)),
  );

  Widget _form(BuildContext context) {
    final creating = widget.initialData == null;
    final theme = Theme.of(context);
    return SingleChildScrollView(
      controller: _scrollController,
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      child: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Semantics(
                    header: true,
                    child: Text(
                      creating ? 'Créer une sortie' : 'Modifier la sortie',
                      style: theme.textTheme.titleMedium,
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'Fermer',
                  icon: const Icon(Icons.close),
                  onPressed: _saving
                      ? null
                      : () => Navigator.of(context).maybePop(),
                ),
              ],
            ),
            if (creating)
              Text(
                'Vous pourrez compléter la sortie avant de la publier auprès du club.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onPrimaryContainer,
                ),
              ),
            const SizedBox(height: RideSpacing.inset),
            EventFormNameField(nameController: _nameController),
            const SizedBox(height: RideSpacing.inset),
            EventFormDescriptionField(
              descriptionController: _descriptionController,
            ),
            if (widget.canEditDates && !widget.enforceNoPastDates)
              ActivityField(
                activity: _activity,
                section: _section,
                onChange: (activity, section) => setState(() {
                  _activity = activity;
                  _section = section;
                }),
              ),
            ..._buildDatesRelatedFields(),
            const SizedBox(height: RideSpacing.inset),
            if (_failed)
              Padding(
                padding: const EdgeInsets.only(bottom: RideSpacing.gap),
                child: Semantics(
                  liveRegion: true,
                  child: Text(
                    'Enregistrement impossible. Votre saisie est conservée. Réessayez.',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.error,
                    ),
                  ),
                ),
              ),
            FilledButton(
              onPressed: _saving ? null : _onSubmit,
              child: Text(
                _saving ? 'Enregistrement…' : widget.submitButtonText,
                textAlign: TextAlign.center,
              ),
            ),
            if (widget.onPoll case final poll?) ...[
              const SizedBox(height: RideSpacing.gap),
              RideSheetOption(
                title: 'Sonder le club',
                subtitle: 'Date incertaine ? Proposez plusieurs créneaux.',
                icon: Icons.how_to_vote_outlined,
                onTap: () {
                  FocusScope.of(context).unfocus();
                  final proposed =
                      _selectEndDate ||
                      _values.$3 != _original.$3 ||
                      _startTime != _original.$4;
                  poll((
                    title: _nameController.text,
                    note: _descriptionController.text,
                    slot: proposed ? PollDate(_start, _end) : null,
                  ));
                },
              ),
            ],
          ],
        ),
      ),
    );
  }

  List<Widget> _buildDatesRelatedFields() {
    if (!widget.canEditDates) return const [];

    return [
      const SizedBox(height: RideSpacing.gap),
      RideActions(
        children: [
          RideSwitch(
            value: _selectEndDate,
            leading: const RideIconTile(Icons.schedule_rounded),
            title: const Text('Définir une durée'),
            onChanged: _onSelectEndDateSwitchChanged,
          ),
        ],
      ),
      const SizedBox(height: RideSpacing.inset),
      if (MediaQuery.disableAnimationsOf(context))
        buildDatesInputs()
      else
        AnimatedSize(
          duration: const Duration(milliseconds: 280),
          curve: Curves.easeOutCubic,
          alignment: Alignment.topCenter,
          onEnd: _showDates,
          child: buildDatesInputs(),
        ),
      if (!_selectEndDate) ...[
        const SizedBox(height: RideSpacing.inset),
        Text(
          'Fin prévue ${formatReadableDate(_start.add(const Duration(hours: 4)))} · 4 h par défaut',
          style: Theme.of(context).textTheme.bodySmall,
        ),
      ],
    ];
  }

  void _initInitialValues() {
    final data = widget.initialData!;

    _nameController.text = data.name;
    _descriptionController.text = data.description ?? "";

    _date = data.startDate.toLocal();

    if (data.endDate != null) {
      _selectEndDate = true;
    }

    final endDate =
        data.endDate ?? data.startDate.add(const Duration(hours: 1));

    final localEndDate = endDate.toLocal();

    _dateRange = DateTimeRange(start: _date, end: localEndDate);

    _startTime = TimeOfDay.fromDateTime(_date);
    _endTime = TimeOfDay.fromDateTime(localEndDate);
  }

  void _initDefaultValues() {
    final now = DateTime.now()
        .add(const Duration(hours: 1))
        .copyWith(second: 0, millisecond: 0, microsecond: 0);
    final oneHourLater = now.add(const Duration(hours: 1));

    _date = now;
    _startTime = TimeOfDay.fromDateTime(now);
    _endTime = TimeOfDay.fromDateTime(oneHourLater);
    _dateRange = DateTimeRange(start: now, end: oneHourLater);
  }

  DateTime get _start => _dateRange.start.copyWith(
    hour: _startTime.hour,
    minute: _startTime.minute,
  );
  DateTime get _end =>
      _dateRange.end.copyWith(hour: _endTime.hour, minute: _endTime.minute);

  // Keep the duration while the end is hidden, including across midnight.
  // An explicit valid return time takes precedence while both dates are shown.
  void _changeStart(VoidCallback change) {
    final duration = _end.difference(_start);
    setState(() {
      change();
      if (!_selectEndDate || !_end.isAfter(_start)) {
        final end = _start.add(
          duration > Duration.zero ? duration : const Duration(hours: 1),
        );
        _dateRange = DateTimeRange(start: _start, end: end);
        _endTime = TimeOfDay.fromDateTime(end);
      }
    });
  }

  void _onDateRangeChanged(DateTimeRange dateRange) => _changeStart(() {
    _dateRange = dateRange;
    _date = dateRange.start;
  });

  void _onDateChanged(DateTime date) => _changeStart(() {
    _date = date;
    _dateRange = DateTimeRange(start: date, end: date);
  });

  void _onStartTimeChanged(TimeOfDay time) =>
      _changeStart(() => _startTime = time);

  void _onEndTimeChanged(TimeOfDay time) {
    if (_selectEndDate && checkSameDate(_dateRange.start, _dateRange.end)) {
      if (time.hour < _startTime.hour ||
          time.hour == _startTime.hour && time.minute <= _startTime.minute) {
        showEventDateWarningDialog(
          context,
          "L'heure de fin doit être postérieure à l'heure de début.",
        );
        return;
      }
    }

    setState(() {
      _endTime = time;
    });
  }

  void _showDates() {
    if (!mounted || !_revealDates || !_scrollController.hasClients) return;
    _revealDates = false;
    final position = _scrollController.position;
    if (position.isScrollingNotifier.value || position.extentAfter <= 0) return;
    if (MediaQuery.disableAnimationsOf(context)) {
      _scrollController.jumpTo(position.maxScrollExtent);
    } else {
      _scrollController.animateTo(
        position.maxScrollExtent,
        duration: const Duration(milliseconds: 180),
        curve: Curves.easeOutCubic,
      );
    }
  }

  void _onSelectEndDateSwitchChanged(bool value) {
    _revealDates = value;
    if (value && MediaQuery.disableAnimationsOf(context)) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _showDates());
    }

    _changeStart(() => _selectEndDate = value);
  }

  Future<void> _onSubmit() async {
    if (_saving || !_formKey.currentState!.validate()) return;
    final description = _descriptionController.text.trim().isNotEmpty
        ? _descriptionController.text
        : null;

    final initialData = widget.initialData;

    final DateTime startDate;
    final DateTime? endDate;
    if (widget.canEditDates) {
      startDate = _start;
      endDate = _selectEndDate ? _end : null;

      if (startDate.hour != _startTime.hour ||
          startDate.minute != _startTime.minute ||
          (endDate != null &&
              (endDate.hour != _endTime.hour ||
                  endDate.minute != _endTime.minute))) {
        showEventDateWarningDialog(
          context,
          "Cette heure locale n'existe pas. Choisissez une autre heure.",
        );
        return;
      }
      if (widget.enforceNoPastDates &&
          (initialData == null ||
              !startDate.isAtSameMomentAs(initialData.startDate) ||
              endDate?.toUtc() != initialData.endDate?.toUtc())) {
        final now = DateTime.now();
        if (startDate.isBefore(now) ||
            (endDate != null && endDate.isBefore(now))) {
          showEventDateWarningDialog(
            context,
            "Pour une sortie terminée, les dates modifiées ne peuvent pas être dans le passé.",
          );
          return;
        }
      }

      if (endDate != null && !endDate.isAfter(startDate)) {
        showEventDateWarningDialog(
          context,
          "La date de fin doit être postérieure à la date de début.",
        );
        return;
      }
    } else if (initialData != null) {
      startDate = initialData.startDate;
      endDate = initialData.endDate;
    } else {
      return;
    }

    FocusScope.of(context).unfocus();
    setState(() {
      _saving = true;
      _failed = false;
    });
    var success = false;
    try {
      success = await widget.onSubmit(
        EventFormData(
          name: _nameController.text.trim(),
          activity: initialData == null || _activity != initialData.activity
              ? _activity
              : null,
          sectionId: _section ?? (initialData?.sectionId == null ? null : 0),
          description: description,
          startDate: startDate,
          endDate: endDate,
        ),
      );
    } catch (_) {
      // The account or event may disappear during submission.
    }
    if (!mounted) return;
    if (success) {
      Navigator.of(context).pop();
      return;
    }
    setState(() {
      _saving = false;
      _failed = true;
    });
  }

  Widget buildDatesInputs() {
    if (_selectEndDate) {
      return Column(
        children: [
          EventDateRangeInput(
            dateRange: _dateRange,
            onDateRangeChanged: _onDateRangeChanged,
          ),
          const SizedBox(height: RideSpacing.inset),
          // Start and end date pickers, use showDatePicker
          EventTimeInput(
            date: _dateRange.start,
            label: "Heure de début",
            time: _startTime,
            onTimeChanged: _onStartTimeChanged,
          ),
          const SizedBox(height: RideSpacing.inset),
          EventTimeInput(
            date: _dateRange.end,
            label: "Heure de fin",
            time: _endTime,
            onTimeChanged: _onEndTimeChanged,
          ),
        ],
      );
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final date = EventDateInput(date: _date, onDateChanged: _onDateChanged);
        final time = EventTimeInput(
          label: "Heure",
          time: _startTime,
          onTimeChanged: _onStartTimeChanged,
        );
        if (constraints.maxWidth < 330 ||
            MediaQuery.textScalerOf(context).scale(16) > 18) {
          return Column(children: [date, const SizedBox(height: 16), time]);
        }
        return Row(
          children: [
            Expanded(flex: 5, child: date),
            const SizedBox(width: 12),
            Expanded(flex: 4, child: time),
          ],
        );
      },
    );
  }
}
