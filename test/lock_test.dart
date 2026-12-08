import 'package:flutter_test/flutter_test.dart';
import 'package:repair_desk/domain/lock.dart';

void main() {
  group('normalizePattern adds the dots a straight line crosses', () {
    final cases = <List<int>, List<int>>{
      [1, 3]: [1, 2, 3],
      [1, 9]: [1, 5, 9],
      [2, 8]: [2, 5, 8],
      [7, 3]: [7, 5, 3],
      [1, 6]: [1, 6], // a knight's move crosses no dot
      [5, 1, 9]: [5, 1, 9], // 5 already used, so 1 -> 9 passes over it
      [1, 2, 1, 3]: [1, 2, 3], // repeats are dropped
    };
    cases.forEach((taps, want) {
      test('$taps -> $want', () => expect(normalizePattern(taps), want));
    });
  });

  test('pattern rules', () {
    expect(patternProblem([1, 2, 3, 6]), isNull);
    expect(patternProblem([1, 2, 3]), contains('at least 4'));
    expect(patternProblem([1, 2, 2, 3]), contains('once'));
    expect(patternProblem([1, 3, 6, 9]), contains('jumps'));
    expect(patternProblem([]), isNotNull);
  });

  test('parse and format round-trip', () {
    expect(parsePattern('1-2-3-6'), [1, 2, 3, 6]);
    expect(parsePattern('1236'), [1, 2, 3, 6]);
    expect(formatPattern([1, 5, 9, 6]), '1-5-9-6');
  });

  test('lockProblem per kind', () {
    expect(lockProblem(LockKind.none, ''), isNull);
    expect(lockProblem(LockKind.notShared, ''), isNull);
    expect(lockProblem(LockKind.pin, '1234'), isNull);
    expect(lockProblem(LockKind.pin, '12a4'), isNotNull);
    expect(lockProblem(LockKind.pin, '123'), isNotNull);
    expect(lockProblem(LockKind.password, ''), isNotNull);
    expect(lockProblem(LockKind.pattern, '1-2-3-6'), isNull);
    expect(lockProblem(LockKind.pattern, '1-2'), isNotNull);
  });

  test('the public label never shows the secret, and erasing wipes it', () {
    const lock = DeviceLock(kind: LockKind.pin, secret: '482915');
    expect(lock.publicLabel, isNot(contains('482915')));
    final erased = lock.erased(DateTime(2026, 1, 1));
    expect(erased.secret, isEmpty);
    expect(erased.holdsSecret, isFalse);
    expect(erased.publicLabel, contains('erased'));
    expect(erased.toJson().containsKey('secret'), isFalse);
    expect(DeviceLock.fromJson(lock.toJson()).secret, '482915');
  });
}
