/// Enter euros, store integer cents. Never round invalid input into a different amount.
int? euroCents(String? input) {
  final text = (input ?? '').trim().replaceAll(',', '.');
  if (!RegExp(r'^\d{1,8}(\.\d{1,2})?$').hasMatch(text)) return null;
  final parts = text.split('.');
  final cents =
      int.parse(parts.first) * 100 +
      (parts.length == 1 ? 0 : int.parse(parts.last.padRight(2, '0')));
  return cents <= 2147483647 ? cents : null;
}

String editableEuros(int? cents) => cents == null
    ? ''
    : '${cents ~/ 100},${(cents % 100).toString().padLeft(2, '0')}';
