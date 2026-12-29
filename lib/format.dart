import 'package:intl/intl.dart';

final _number = NumberFormat.decimalPattern('pt_BR');

String formatNumber(int value) => _number.format(value);

String formatUnits(int units) => '${formatNumber(units)} un.';

// shortcut: the time zone is that of the phone. Use the one of the warehouse, from the stock
// settings, when people work in it from another zone.
String formatDateTime(DateTime time) => DateFormat('dd/MM/yyyy, HH:mm').format(time.toLocal());
