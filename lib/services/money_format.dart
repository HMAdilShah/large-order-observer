import 'package:intl/intl.dart';

class MoneyFormat {
  MoneyFormat._();

  static String usd(double value) {
    final n = value.abs();
    if (n >= 1e9) return '\$${(value / 1e9).toStringAsFixed(1)}B';
    if (n >= 1e6) return '\$${(value / 1e6).toStringAsFixed(1)}M';
    if (n >= 1e3) return '\$${(value / 1e3).toStringAsFixed(0)}k';
    return '\$${value.toStringAsFixed(0)}';
  }

  static String price(double value) {
    if (!(value > 0)) return '—';
    if (value >= 100) {
      return NumberFormat('#,##0.0').format(value);
    }
    return NumberFormat('#,##0.00').format(value);
  }

  static String clock(DateTime at) {
    final local = at.toLocal();
    final h = local.hour.toString().padLeft(2, '0');
    final m = local.minute.toString().padLeft(2, '0');
    final s = local.second.toString().padLeft(2, '0');
    return '$h:$m:$s';
  }

  /// Print time for a filled order. Today is the clock; older prints keep the date.
  static String signalTime(DateTime at) {
    final local = at.toLocal();
    final now = DateTime.now();
    final sameDay = local.year == now.year &&
        local.month == now.month &&
        local.day == now.day;
    if (sameDay) return clock(local);
    const months = [
      'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
      'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
    ];
    return '${local.day} ${months[local.month - 1]} ${clock(local)}';
  }

  static String asOf(DateTime at) {
    final months = [
      'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
      'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
    ];
    return '${months[at.month - 1]} ${at.day}, ${clock(at)}';
  }
}
