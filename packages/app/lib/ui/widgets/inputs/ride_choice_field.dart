import 'package:hollybike/shared/utils/strings.dart';
import 'package:hollybike/ui/widgets/modal/ride_sheet.dart';
import 'package:material_ui/material_ui.dart';

import 'glass_input_decoration.dart';

/// The field always shows the full selection. The sheet uses the same sized
/// targets for short activity labels and long event or equipment names.
class RideChoiceField<T> extends StatelessWidget {
  const RideChoiceField({
    super.key,
    required this.label,
    required this.value,
    required this.options,
    required this.onChanged,
    this.icon,
  });

  final String label;
  final T value;
  final Map<T, String> options;
  final ValueChanged<T>? onChanged;
  final IconData? icon;

  Future<void> _choose(BuildContext context) async {
    if (ModalRoute.isCurrentOf(context) == false) return;
    FocusScope.of(context).unfocus();
    // Returning the entry distinguishes an explicit “none” from dismissal.
    final selected = await showRideSheet<MapEntry<T, String>>(
      context: context,
      builder: (sheet) =>
          _ChoiceList(label: label, icon: icon, options: options, value: value),
    );
    if (!context.mounted || selected == null) return;
    final field = context.widget as RideChoiceField<T>;
    if (field.value == value &&
        selected.key != value &&
        field.options.containsKey(selected.key)) {
      field.onChanged?.call(selected.key);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final c = theme.colorScheme;
    final enabled = onChanged != null && options.isNotEmpty;
    return Semantics(
      button: true,
      enabled: enabled,
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          onTap: enabled ? () => _choose(context) : null,
          borderRadius: BorderRadius.circular(14),
          child: InputDecorator(
            decoration:
                buildGlassInputDecoration(
                  context,
                  labelText: label,
                  suffixIcon: Icon(
                    Icons.keyboard_arrow_down_rounded,
                    color: enabled ? c.secondary : theme.disabledColor,
                  ),
                ).copyWith(
                  enabled: enabled,
                  prefixIcon: icon == null
                      ? null
                      : Icon(
                          icon,
                          size: 21,
                          color: enabled ? c.secondary : theme.disabledColor,
                        ),
                ),
            child: Text(
              options[value] ?? 'Choisir',
              style: theme.textTheme.bodyLarge?.copyWith(
                color: enabled ? c.onPrimary : theme.disabledColor,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ChoiceList<T> extends StatefulWidget {
  const _ChoiceList({
    required this.label,
    required this.icon,
    required this.options,
    required this.value,
  });
  final String label;
  final IconData? icon;
  final Map<T, String> options;
  final T value;
  @override
  State<_ChoiceList<T>> createState() => _ChoiceListState<T>();
}

class _ChoiceListState<T> extends State<_ChoiceList<T>> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final search = widget.options.length > 10;
    final options = widget.options.entries
        .where((e) => _query.isEmpty || foldSearch(e.value).contains(_query))
        .toList();
    return LayoutBuilder(
      builder: (context, box) {
        final compact =
            box.maxHeight < MediaQuery.textScalerOf(context).scale(240);
        final header = RideSheetHeader(title: widget.label, icon: widget.icon);
        final filter = RideSheetSearch(
          hint: 'Rechercher',
          onChanged: (text) => setState(() => _query = foldSearch(text)),
          trailing: compact
              ? IconButton(
                  tooltip: 'Fermer',
                  icon: const Icon(Icons.close_rounded),
                  onPressed: () => Navigator.maybePop(context),
                )
              : null,
        );
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (!compact || !search) header else const SizedBox.shrink(),
            if (search)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: filter,
              ),
            Flexible(
              child: options.isEmpty
                  ? const SingleChildScrollView(
                      child: Padding(
                        padding: EdgeInsets.all(14),
                        child: Text('Aucun résultat'),
                      ),
                    )
                  : ListView.builder(
                      shrinkWrap: true,
                      itemCount: options.length,
                      itemBuilder: (_, i) {
                        final option = options[i];
                        return RideSheetOption(
                          title: option.value,
                          selected: option.key == widget.value,
                          onTap: () => Navigator.pop(context, option),
                        );
                      },
                    ),
            ),
          ],
        );
      },
    );
  }
}
