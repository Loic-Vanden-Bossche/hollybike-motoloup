import 'package:intl/intl.dart';

String photoTime(DateTime instant) =>
    DateFormat('d MMM yyyy à HH:mm', 'fr_FR').format(instant.toLocal());
