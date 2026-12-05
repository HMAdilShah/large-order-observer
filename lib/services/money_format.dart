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
    final h = at.hour.toString().padLeft(2, '0');
    final m = at.minute.toString().padLeft(2, '0');
    final s = at.second.toString().padLeft(2, '0');
    return '$h:$m:$s';
  }

  static String asOf(DateTime at) {
    final months = [
      'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
      'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
    ];
    return '${months[at.month - 1]} ${at.day}, ${clock(at)}';
  }
}
