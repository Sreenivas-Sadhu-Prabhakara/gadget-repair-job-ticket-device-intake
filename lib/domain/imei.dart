/// IMEI checks for the intake form.
///
/// An IMEI is 15 digits whose last digit is a Luhn check digit over the first
/// 14. A 16-digit IMEISV (the software-version form some phones show) has no
/// check digit, so it can only be length-checked. A typo caught at the counter
/// is a dispute avoided at pickup ("that is not my phone").
library;

enum ImeiStatus {
  /// 15 digits, check digit correct.
  valid,

  /// 16 digits: an IMEISV. Accepted, but there is nothing to verify.
  imeisv,

  /// Nothing typed.
  empty,

  /// Letters or symbols that are not separators.
  notDigits,

  /// Neither 15 nor 16 digits.
  wrongLength,

  /// 15 digits but the last one does not match the Luhn check.
  badCheckDigit,
}

/// Drops the spaces, dashes and slashes people copy from a box or a `*#06#`
/// screen.
String normalizeImei(String input) => input.replaceAll(RegExp(r'[\s\-/.]'), '');

/// The Luhn check digit for 14 IMEI body digits.
int luhnCheckDigit(String body) {
  var sum = 0;
  for (var i = 0; i < body.length; i++) {
    var d = body.codeUnitAt(i) - 48;
    // Counting from the right of the body, every first, third, ... digit is
    // doubled — for a 14-digit body that is the 2nd, 4th, ... from the left.
    if ((body.length - i) % 2 == 1) {
      d *= 2;
      if (d > 9) d -= 9;
    }
    sum += d;
  }
  return (10 - sum % 10) % 10;
}

ImeiStatus checkImei(String input) {
  final s = normalizeImei(input);
  if (s.isEmpty) return ImeiStatus.empty;
  if (!RegExp(r'^\d+$').hasMatch(s)) return ImeiStatus.notDigits;
  if (s.length == 16) return ImeiStatus.imeisv;
  if (s.length != 15) return ImeiStatus.wrongLength;
  final expected = luhnCheckDigit(s.substring(0, 14));
  return expected == s.codeUnitAt(14) - 48
      ? ImeiStatus.valid
      : ImeiStatus.badCheckDigit;
}

/// Whether a ticket may be saved with this IMEI.
bool imeiAcceptable(ImeiStatus s) =>
    s == ImeiStatus.valid || s == ImeiStatus.imeisv;

/// What to tell the person at the counter, or null when it is fine.
String? imeiProblem(ImeiStatus s) => switch (s) {
  ImeiStatus.valid || ImeiStatus.imeisv || ImeiStatus.empty => null,
  ImeiStatus.notDigits => 'An IMEI is digits only',
  ImeiStatus.wrongLength => 'An IMEI is 15 digits (dial *#06# to see it)',
  ImeiStatus.badCheckDigit =>
    'This IMEI fails its check digit — one digit is mistyped',
};
