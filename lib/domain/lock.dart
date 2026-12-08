/// How the customer's device is locked, and the secret they handed over so the
/// shop can test it.
///
/// The secret is the most sensitive thing the shop holds, so the rules here
/// are about holding it as briefly as possible: it is never printed on a
/// receipt or put in a message, and it is erased when the ticket closes.
library;

enum LockKind {
  none('No lock'),
  pin('PIN'),
  password('Password'),
  pattern('Pattern'),
  notShared('Customer did not share it');

  const LockKind(this.label);

  final String label;

  static LockKind fromName(String? name) =>
      LockKind.values.firstWhere((k) => k.name == name, orElse: () => none);
}

class DeviceLock {
  const DeviceLock({required this.kind, this.secret = '', this.erasedAt});

  static const DeviceLock none = DeviceLock(kind: LockKind.none);

  final LockKind kind;

  /// The PIN, password, or pattern as dots `1-2-3-6`. Empty once erased.
  final String secret;

  /// When the secret was wiped from this phone.
  final DateTime? erasedAt;

  bool get holdsSecret => secret.isNotEmpty;

  DeviceLock erased(DateTime at) =>
      holdsSecret ? DeviceLock(kind: kind, erasedAt: at) : this;

  /// What a receipt or a message may say about the lock. Never the secret.
  String get publicLabel => switch (kind) {
    LockKind.none => 'No lock',
    LockKind.notShared => 'Locked — code not shared with the shop',
    _ when erasedAt != null => '${kind.label} given (now erased)',
    _ => '${kind.label} given (not printed)',
  };

  Map<String, Object?> toJson() => {
    'kind': kind.name,
    if (secret.isNotEmpty) 'secret': secret,
    if (erasedAt != null) 'erasedAt': erasedAt!.toIso8601String(),
  };

  static DeviceLock fromJson(Object? json) {
    if (json is! Map) return none;
    return DeviceLock(
      kind: LockKind.fromName(json['kind'] as String?),
      secret: (json['secret'] as String?) ?? '',
      erasedAt: DateTime.tryParse((json['erasedAt'] as String?) ?? ''),
    );
  }
}

/// Checks the secret typed for a lock kind. Null when acceptable.
String? lockProblem(LockKind kind, String secret) {
  switch (kind) {
    case LockKind.none:
    case LockKind.notShared:
      return null;
    case LockKind.pin:
      if (!RegExp(r'^\d{4,16}$').hasMatch(secret.trim())) {
        return 'A PIN is 4 to 16 digits';
      }
      return null;
    case LockKind.password:
      return secret.isEmpty ? 'Type the password' : null;
    case LockKind.pattern:
      return patternProblem(parsePattern(secret));
  }
}

// ---------------------------------------------------------------------------
// Android-style 3 x 3 unlock pattern. Dots are numbered like a phone keypad:
//
//   1 2 3
//   4 5 6
//   7 8 9
// ---------------------------------------------------------------------------

/// Reads `1-2-3-6` (or `1236`) as a list of dots.
List<int> parsePattern(String text) => RegExp(
  r'[1-9]',
).allMatches(text).map((m) => int.parse(m.group(0)!)).toList();

String formatPattern(List<int> dots) => dots.join('-');

/// The dot a straight line from [a] to [b] passes through, if any.
int? _between(int a, int b) {
  final ar = (a - 1) ~/ 3, ac = (a - 1) % 3;
  final br = (b - 1) ~/ 3, bc = (b - 1) % 3;
  if ((ar + br).isOdd || (ac + bc).isOdd) return null;
  final mid = ((ar + br) ~/ 2) * 3 + (ac + bc) ~/ 2 + 1;
  return mid == a || mid == b ? null : mid;
}

/// What the phone itself would record for these taps.
///
/// On Android a line drawn across a dot that has not been used yet picks that
/// dot up, so tapping 1 then 3 really unlocks as 1-2-3. Recording it the way
/// the phone sees it means the technician's attempt works first time.
List<int> normalizePattern(List<int> taps) {
  final out = <int>[];
  for (final dot in taps) {
    if (dot < 1 || dot > 9 || out.contains(dot)) continue;
    if (out.isNotEmpty) {
      final mid = _between(out.last, dot);
      if (mid != null && !out.contains(mid)) out.add(mid);
    }
    out.add(dot);
  }
  return out;
}

/// Null when the pattern is one a phone would accept.
String? patternProblem(List<int> dots) {
  if (dots.isEmpty) return 'Draw the pattern';
  if (dots.toSet().length != dots.length) {
    return 'A pattern uses each dot at most once';
  }
  if (dots.any((d) => d < 1 || d > 9)) return 'Dots are numbered 1 to 9';
  if (dots.length < 4) return 'A phone pattern joins at least 4 dots';
  if (normalizePattern(dots).length != dots.length) {
    return 'The line jumps over an unused dot';
  }
  return null;
}
