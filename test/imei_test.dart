import 'package:flutter_test/flutter_test.dart';
import 'package:repair_desk/domain/imei.dart';

void main() {
  test('the Luhn check digit of a known IMEI body', () {
    expect(luhnCheckDigit('49015420323751'), 8);
    expect(luhnCheckDigit('35145120840121'), 6);
  });

  final cases = <String, ImeiStatus>{
    '490154203237518': ImeiStatus.valid,
    '49-015420-323751-8': ImeiStatus.valid,
    '4901 5420 3237 518': ImeiStatus.valid,
    '490154203237519': ImeiStatus.badCheckDigit,
    '490154203237581': ImeiStatus.badCheckDigit,
    '4901542032375': ImeiStatus.wrongLength,
    '4901542032375180': ImeiStatus.imeisv,
    '49015420323751A': ImeiStatus.notDigits,
    '': ImeiStatus.empty,
  };
  cases.forEach((input, want) {
    test('"$input" is $want', () => expect(checkImei(input), want));
  });

  test('only a checked IMEI or IMEISV is acceptable', () {
    expect(imeiAcceptable(ImeiStatus.valid), isTrue);
    expect(imeiAcceptable(ImeiStatus.imeisv), isTrue);
    expect(imeiAcceptable(ImeiStatus.badCheckDigit), isFalse);
    expect(imeiProblem(ImeiStatus.empty), isNull);
    expect(imeiProblem(ImeiStatus.badCheckDigit), contains('check digit'));
  });
}
