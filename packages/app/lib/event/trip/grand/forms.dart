part of 'grand_trip.dart';

const _activities = {'moto': 'Moto', ...cycleLabels};
const _kinds = {
  'ride': 'Trajet',
  'meal': 'Repas',
  'stay': 'Nuitée',
  'activity': 'Activité',
  'train': 'Train',
  'ferry': 'Bac',
  'walk': 'Marche',
  'luggage': 'Transfert des bagages',
};
const _icons = {
  'ride': Icons.route_outlined,
  'meal': Icons.restaurant_rounded,
  'stay': Icons.bed_outlined,
  'activity': Icons.hiking_outlined,
  'train': Icons.train_outlined,
  'ferry': Icons.directions_boat_outlined,
  'walk': Icons.directions_walk_outlined,
  'luggage': Icons.luggage_outlined,
};
const _status = {
  'waiting': 'En attente',
  'confirmed': 'Confirmé',
  'offered': 'Place proposée',
};

String _km(num meters) => '${_fr(meters / 1000)} km';
String _fr(num n) => n
    .toStringAsFixed(3)
    .replaceFirst(RegExp(r'\.?0+$'), '')
    .replaceFirst('.', ',');
String _duration(int minutes) => minutes < 60
    ? '$minutes min'
    : '${minutes ~/ 60} h ${(minutes % 60).toString().padLeft(2, '0')}';
String _zone(int offset) =>
    'UTC${offset < 0 ? '−' : '+'}${minuteText(offset.abs())}';
DateTime _wall(int ms, int offset) => DateTime.fromMillisecondsSinceEpoch(
  ms,
  isUtc: true,
).add(Duration(minutes: offset));
String _time(int ms, int offset, {bool full = false}) {
  final date = DateFormat(
    full ? 'EEE d MMM · HH:mm' : 'HH:mm',
    'fr_FR',
  ).format(_wall(ms, offset));
  return full ? '$date · ${_zone(offset)}' : date;
}

String _span(JsonMap service) {
  final a = service['start'] as int, b = service['end'] as int;
  final x = service['offset'] as int, y = service['endOffset'] as int;
  final full = x != y || !DateUtils.isSameDay(_wall(a, x), _wall(b, y));
  return "${_time(a, x, full: full)} → ${_time(b, y, full: full)}";
}

Widget _figure(BuildContext context, String label) => Text(
  label,
  style: Theme.of(context).textTheme.titleLarge
      ?.copyWith(fontWeight: FontWeight.w800),
);

void _notice(BuildContext context, String message) =>
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));

Future<bool> _sheet(
  BuildContext context,
  String title,
  String action,
  List<Widget> Function(StateSetter refresh) fields, {
  String? Function()? validate,
  Future<bool> Function()? review,
  String? hint,
}) async {
  final form = GlobalKey<FormState>();
  String? error;
  var reviewing = false;
  return await showRideSheet<bool>(
        context: context,
        builder: (ctx) => StatefulBuilder(
          builder: (ctx, refresh) => SingleChildScrollView(
            child: Form(
              key: form,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: 12,
                children: [
                  RideSheetHeader(title: title, subtitle: hint),
                  ...fields(refresh),
                  if (error != null)
                    Semantics(
                      liveRegion: true,
                      child: Text(
                        error!,
                        style: TextStyle(
                          color: Theme.of(ctx).colorScheme.error,
                        ),
                      ),
                    ),
                  FilledButton(
                    onPressed: () async {
                      if (reviewing) return;
                      final valid = form.currentState!.validate();
                      final reason = valid
                          ? validate?.call()
                          : 'Vérifiez les champs signalés.';
                      if (reason != null) {
                        refresh(() => error = reason);
                        return;
                      }
                      if (review != null) {
                        reviewing = true;
                        FocusScope.of(ctx).unfocus();
                        final confirmed = await review();
                        reviewing = false;
                        if (!ctx.mounted || !confirmed) return;
                      }
                      Navigator.pop(ctx, true);
                    },
                    child: Text(action),
                  ),
                  TextButton(
                    onPressed: () => Navigator.pop(ctx),
                    child: const Text('Annuler'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ) ==
      true;
}

Widget _field(
  JsonMap form,
  String key,
  String name, {
  int length = 100,
  bool optional = false,
}) => TextFormField(
  key: ValueKey(key),
  initialValue: form[key] as String?,
  textCapitalization: TextCapitalization.sentences,
  maxLength: length,
  decoration: InputDecoration(labelText: name, counterText: ''),
  validator: (v) =>
      !optional && v!.trim().isEmpty ? 'Indiquez une valeur.' : null,
  onChanged: (v) => form[key] = v.trim(),
);

Widget _number(
  JsonMap form,
  String key,
  String label, {
  num min = 0,
  num max = 5000000,
  bool optional = false,
  bool decimal = false,
  ValueChanged<num?>? change,
}) {
  num? read(String s) => decimal
      ? double.tryParse(s.trim().replaceAll(',', '.'))
      : int.tryParse(s.trim());
  return TextFormField(
    key: ValueKey(key),
    initialValue: form[key]?.toString().replaceFirst('.', ','),
    decoration: InputDecoration(labelText: label),
    keyboardType: TextInputType.numberWithOptions(
      decimal: decimal,
      signed: min < 0,
    ),
    validator: (s) {
      if (optional && s!.trim().isEmpty) return null;
      final n = read(s!);
      return n == null || !n.isFinite || n < min || n > max
          ? 'De $min à $max'
          : null;
    },
    onChanged: (v) {
      final n = read(v);
      form[key] = n;
      change?.call(n);
    },
  );
}

Widget _select<T>(
  String label,
  T selected,
  Map<T, String> values,
  ValueChanged<T> onChanged,
) => DropdownButtonFormField<T>(
  key: ValueKey((label, selected)),
  initialValue: selected,
  isExpanded: true,
  itemHeight: null,
  isDense: false,
  selectedItemBuilder: (ctx) => [
    for (final value in values.values)
      Align(
        alignment: Alignment.centerLeft,
        child: Text(value, maxLines: 2, overflow: TextOverflow.ellipsis),
      ),
  ],
  decoration: InputDecoration(labelText: label),
  items: [
    for (final e in values.entries)
      DropdownMenuItem(
        value: e.key,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Text(e.value, maxLines: 3, overflow: TextOverflow.ellipsis),
        ),
      ),
  ],
  onChanged: (v) {
    if (v != null) onChanged(v);
  },
);

// Interpret the user's civil time in the selected destination, independent of
// the system timezone (a ferry can change both date and timezone).
Widget _when(
  JsonMap form,
  String key,
  String label,
  StateSetter refresh, {
  int? offset,
  bool dateOnly = false,
}) => Builder(
  builder: (ctx) {
    final ms = form[key] as int;
    final initial = offset == null
        ? DateTime.fromMillisecondsSinceEpoch(ms)
        : _wall(ms, offset);
    final text = dateOnly
        ? DateFormat('dd/MM/yyyy').format(initial)
        : offset == null
        ? clubDate(ms)
        : _time(ms, offset, full: true);
    return OutlinedButton.icon(
      icon: const Icon(Icons.calendar_today_outlined),
      label: Text('$label · $text'),
      onPressed: () async {
        final date = await showDatePicker(
          context: ctx,
          initialDate: initial,
          firstDate: DateTime(2000),
          lastDate: DateTime(2100, 12, 31),
        );
        if (date == null || !ctx.mounted) return;
        final minute = dateOnly
            ? 0
            : await pickMinute(ctx, initial.hour * 60 + initial.minute);
        if (minute == null || !ctx.mounted) return;
        final time = offset == null
            ? DateTime(date.year, date.month, date.day, 0, minute)
            : DateTime.utc(date.year, date.month, date.day, 0, minute - offset);
        refresh(() => form[key] = time.millisecondsSinceEpoch);
      },
    );
  },
);

Widget _zoneChoice(
  JsonMap form,
  String key,
  String stamp,
  String label,
  StateSetter refresh,
) {
  final old = form[key] as int;
  return _select<int>(
    label,
    old,
    {for (int i = -720; i <= 840; i += 15) i: _zone(i), old: _zone(old)},
    (value) => refresh(() {
      form[key] = value;
      form[stamp] = (form[stamp] as int) + (old - value) * 60000;
    }),
  );
}

Widget _meter(BuildContext context, num part, num total) => ClipRRect(
  borderRadius: BorderRadius.circular(8),
  child: LinearProgressIndicator(
    value: total <= 0 ? 0 : (part / total).clamp(0, 1).toDouble(),
    minHeight: 7,
    color: Theme.of(context).colorScheme.secondary,
    backgroundColor: Theme.of(context).colorScheme.secondary
        .withValues(alpha: .13),
  ),
);
