import 'package:intl/intl.dart';

/// Formats integer cents as MXN currency: 123456 -> $1,234.56
String formatCents(int cents) {
  final negative = cents < 0;
  final abs = cents.abs();
  final pesos = abs ~/ 100;
  final remainder = abs % 100;
  final digits = pesos.toString();
  final buffer = StringBuffer();
  for (var i = 0; i < digits.length; i++) {
    if (i > 0 && (digits.length - i) % 3 == 0) buffer.write(',');
    buffer.write(digits[i]);
  }
  final sign = negative ? '-' : '';
  return '$sign\$$buffer.${remainder.toString().padLeft(2, '0')}';
}

/// Formats integer cents for editable inputs: 2500 -> "25.00"
String formatCentsPlain(int cents) {
  final abs = cents.abs();
  return '${abs ~/ 100}.${(abs % 100).toString().padLeft(2, '0')}';
}

/// Parses a user-entered peso amount into integer cents. Returns null if invalid.
int? parsePesosToCents(String input) {
  var text = input.trim().replaceAll('\$', '').replaceAll(',', '');
  if (text.isEmpty) return null;
  if (text.startsWith('-')) return null;
  if (!RegExp(r'^\d+([.,]\d{1,2})?$').hasMatch(text)) return null;
  text = text.replaceAll(',', '.');
  final parts = text.split('.');
  final pesos = int.tryParse(parts[0]);
  if (pesos == null) return null;
  var cents = 0;
  if (parts.length > 1) {
    final frac = parts[1].padRight(2, '0').substring(0, 2);
    cents = int.tryParse(frac) ?? 0;
  }
  final result = pesos * 100 + cents;
  if (result > 100000000) return null;
  return result;
}

String formatEpochDateTime(int epochSeconds) {
  final date = DateTime.fromMillisecondsSinceEpoch(epochSeconds * 1000, isUtc: true)
      .toLocal();
  return DateFormat('dd/MM/yyyy HH:mm').format(date);
}

String formatEpochTime(int epochSeconds) {
  final date = DateTime.fromMillisecondsSinceEpoch(epochSeconds * 1000, isUtc: true)
      .toLocal();
  return DateFormat('HH:mm').format(date);
}

String formatEpochDate(int epochSeconds) {
  final date = DateTime.fromMillisecondsSinceEpoch(epochSeconds * 1000, isUtc: true)
      .toLocal();
  return DateFormat('dd/MM/yyyy').format(date);
}

String formatYmd(DateTime date) {
  return DateFormat('yyyy-MM-dd').format(date);
}

String formatDayLabel(String ymd) {
  final parts = ymd.split('-');
  if (parts.length != 3) return ymd;
  final date = DateTime.tryParse(ymd);
  if (date == null) return ymd;
  return DateFormat('dd/MM').format(date);
}
