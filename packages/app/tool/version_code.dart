import 'dart:io';

/// Keep 1.4.10 below 1.5.0 and give every stable release a distinct code.
int versionCode(String version) {
  final match = RegExp(r'^v?([0-9]{1,4})\.([0-9]{1,3})\.([0-9]{1,3})$')
      .firstMatch(version);
  if (match == null) throw FormatException('Expected [v]major.minor.patch');
  final code =
      int.parse(match[1]!) * 1000000 +
      int.parse(match[2]!) * 1000 +
      int.parse(match[3]!);
  if (code < 1 || code > 2100000000) {
    throw FormatException('Version outside the Google Play range');
  }
  return code;
}

void main(List<String> args) {
  stdout.writeln(versionCode(args.single));
}
