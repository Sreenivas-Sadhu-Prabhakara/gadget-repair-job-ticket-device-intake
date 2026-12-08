/// Money as integer minor units (paise, centavos). Never a double: a shop's
/// estimates, advances and balances must add up to the exact paisa.
library;

enum Currency {
  inr('INR', '₹'),
  php('PHP', '₱');

  const Currency(this.code, this.symbol);

  final String code;
  final String symbol;

  static Currency fromCode(String? code) =>
      Currency.values.firstWhere((c) => c.code == code, orElse: () => inr);
}

/// Ten crore rupees / pesos. Nothing at a repair counter comes near it, so a
/// bigger number is a typing mistake, not a quote.
const int maxAmountMinor = 100000000 * 100;

final RegExp _amountPattern = RegExp(r'^\d+(\.\d{1,2})?$');

/// Reads what a person typed — `1500`, `1,500`, `₹1,500.50`, `P 950` — as
/// minor units. Returns null for anything that is not one clear amount.
int? parseAmount(String input) {
  var s = input.trim().replaceAll(RegExp(r'[₹₱,\s]'), '');
  s = s.replaceFirst(RegExp(r'^(rs\.?|inr|php|p)', caseSensitive: false), '');
  s = s.replaceFirst(RegExp(r'/-$'), '');
  if (!_amountPattern.hasMatch(s)) return null;
  final parts = s.split('.');
  final whole = int.parse(parts[0]);
  var fraction = 0;
  if (parts.length == 2) {
    fraction = int.parse(parts[1].padRight(2, '0'));
  }
  final minor = whole * 100 + fraction;
  if (minor > maxAmountMinor) return null;
  return minor;
}

/// `₹1,50,000` for rupees (Indian lakh grouping), `₱150,000` for pesos.
/// Paise/centavos are shown only when there are any.
String formatMoney(int minor, Currency currency) {
  final negative = minor < 0;
  final abs = minor.abs();
  final whole = abs ~/ 100;
  final fraction = abs % 100;
  final digits = whole.toString();
  final grouped = currency == Currency.inr
      ? _groupIndian(digits)
      : _groupWestern(digits);
  final cents = fraction == 0 ? '' : '.${fraction.toString().padLeft(2, '0')}';
  return '${negative ? '-' : ''}${currency.symbol}$grouped$cents';
}

String _groupWestern(String digits) {
  final out = StringBuffer();
  for (var i = 0; i < digits.length; i++) {
    if (i > 0 && (digits.length - i) % 3 == 0) out.write(',');
    out.write(digits[i]);
  }
  return out.toString();
}

String _groupIndian(String digits) {
  if (digits.length <= 3) return digits;
  final last3 = digits.substring(digits.length - 3);
  final rest = digits.substring(0, digits.length - 3);
  final out = StringBuffer();
  for (var i = 0; i < rest.length; i++) {
    if (i > 0 && (rest.length - i) % 2 == 0) out.write(',');
    out.write(rest[i]);
  }
  return '$out,$last3';
}

/// `1500` or `1500.50` — no symbol, no grouping — for an input box to start
/// from. The exact inverse of [parseAmount].
String plainAmount(int minor) {
  final sign = minor < 0 ? '-' : '';
  final a = minor.abs();
  final cents = a % 100 == 0 ? '' : '.${(a % 100).toString().padLeft(2, '0')}';
  return '$sign${a ~/ 100}$cents';
}
