/*
  Hollybike Mobile Flutter application
  Made by enzoSoa (Enzo SOARES) and Loïc Vanden Bossche
*/

import 'package:hollybike/theme/spacing.dart';
import 'package:hollybike/ui/widgets/modal/ride_sheet.dart';
import 'package:material_ui/material_ui.dart';
import 'package:hollybike/event/types/event_form_data.dart';
import 'package:hollybike/event/widgets/event_form/event_date_input.dart';
import 'package:hollybike/event/widgets/event_form/event_form_description_field.dart';
import 'package:hollybike/shared/widgets/switch_with_text.dart';

import '../../../shared/utils/dates.dart';
import 'event_date_range_input.dart';
import 'event_date_warning_dialog.dart';
import 'event_form_name_field.dart';
import 'event_time_input.dart';

class EventForm extends StatefulWidget {
  final void Function(EventFormData) onSubmit;

  final void Function() onClose;
  final void Function() onTouched;

  final String submitButtonText;
  final void Function(String title, String note)? onPoll;
  final bool canEditDates;
  final bool enforceNoPastDates;
  final EventFormData? initialData;

  const EventForm({
    super.key,
    required this.onTouched,
    required this.onSubmit,
    required this.onClose,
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

  var touched = false;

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

    _nameController.addListener(_onTouch);
    _descriptionController.addListener(_onTouch);
  }

  @override
  Widget build(BuildContext context) {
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
                  onPressed: widget.onClose,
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
            ..._buildDatesRelatedFields(),
            const SizedBox(height: RideSpacing.inset),
            FilledButton(
              onPressed: _onSubmit,
              child: Text(widget.submitButtonText, textAlign: TextAlign.center),
            ),
            if (widget.onPoll case final poll?) ...[
              const SizedBox(height: RideSpacing.gap),
              RideSheetOption(
                title: 'Sonder le club',
                subtitle: 'Date incertaine ? Proposez plusieurs créneaux.',
                icon: Icons.how_to_vote_outlined,
                onTap: () {
                  FocusScope.of(context).unfocus();
                  poll(_nameController.text, _descriptionController.text);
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
      SwitchWithText(
        value: _selectEndDate,
        text: "Définir une durée",
        onChange: () {
          _onSelectEndDateSwitchChanged(!_selectEndDate);
        },
      ),
      const SizedBox(height: RideSpacing.inset),
      AnimatedSize(
        duration: MediaQuery.disableAnimationsOf(context)
            ? Duration.zero
            : const Duration(milliseconds: 280),
        curve: Curves.easeOutCubic,
        alignment: Alignment.topCenter,
        onEnd: _showDates,
        child: buildDatesInputs(),
      ),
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
    final now = DateTime.now().add(const Duration(hours: 1));
    final oneHourLater = now.add(const Duration(hours: 1));

    _date = now;
    _startTime = TimeOfDay.fromDateTime(now);
    _endTime = TimeOfDay.fromDateTime(oneHourLater);
    _dateRange = DateTimeRange(start: now, end: oneHourLater);
  }

  void _onTouch() {
    if (!touched) {
      touched = true;
      widget.onTouched();
    }
  }

  void _onDateRangeChanged(DateTimeRange dateRange) {
    _onTouch();

    setState(() {
      _dateRange = dateRange;
      _date = _dateRange.start;
    });
  }

  void _onDateChanged(DateTime date) {
    _onTouch();

    setState(() {
      _date = date;
      _dateRange = DateTimeRange(start: date, end: date);
    });
  }

  void _onStartTimeChanged(TimeOfDay time) {
    if (_selectEndDate && checkSameDate(_dateRange.start, _dateRange.end)) {
      if (time.hour > _endTime.hour ||
          time.hour == _endTime.hour && time.minute >= _endTime.minute) {
        if (time.hour == 23) {
          if (time.minute == 59) {
            showEventDateWarningDialog(
              context,
              "L'heure de début doit être avant l'heure de fin.",
            );
            return;
          }

          _onEndTimeChanged(const TimeOfDay(hour: 23, minute: 59));
        } else {
          _onEndTimeChanged(_endTime.replacing(hour: time.hour + 1));
        }
      }
    }

    _onTouch();

    setState(() {
      _startTime = time;
    });
  }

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

    _onTouch();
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
    _onTouch();

    setState(() {
      _selectEndDate = value;
    });
  }

  void _onSubmit() {
    if (_formKey.currentState!.validate()) {
      final description = _descriptionController.text.trim().isNotEmpty
          ? _descriptionController.text
          : null;

      final initialData = widget.initialData;

      if (widget.canEditDates) {
        final startDate = _dateRange.start.copyWith(
          hour: _startTime.hour,
          minute: _startTime.minute,
        );

        final endDate = _selectEndDate
            ? _dateRange.end.copyWith(
                hour: _endTime.hour,
                minute: _endTime.minute,
              )
            : null;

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

        widget.onSubmit(
          EventFormData(
            name: _nameController.text.trim(),
            description: description,
            startDate: startDate,
            endDate: endDate,
          ),
        );
      } else if (initialData != null) {
        widget.onSubmit(
          EventFormData(
            name: _nameController.text.trim(),
            description: description,
            startDate: initialData.startDate,
            endDate: initialData.endDate,
          ),
        );
      }
    }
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
