import 'package:flutter_test/flutter_test.dart';
import 'package:repair_desk/domain/money.dart';

void main() {
  group('parseAmount', () {
    final cases = <String, int?>{
      '1500': 150000,
      '1,500': 150000,
      '₹1,500.50': 150050,
      '₱ 950': 95000,
      'Rs. 200': 20000,
      'P200': 20000,
      '200/-': 20000,
      '0.5': 50,
      '12.345': null,
      '': null,
      'abc': null,
      '-5': null,
      '1.2.3': null,
      '100000001': null,
    };
    cases.forEach((input, want) {
      test('"$input" -> $want', () => expect(parseAmount(input), want));
    });
  });

  test('rupees use lakh grouping, pesos western grouping', () {
    expect(formatMoney(15000000, Currency.inr), '₹1,50,000');
    expect(formatMoney(15000000, Currency.php), '₱150,000');
    expect(formatMoney(150050, Currency.inr), '₹1,500.50');
    expect(formatMoney(0, Currency.inr), '₹0');
    expect(formatMoney(-2500, Currency.php), '-₱25');
  });

  test('plainAmount is the exact inverse of parseAmount', () {
    for (final v in [0, 5, 50, 100, 150050, 99999999]) {
      expect(parseAmount(plainAmount(v)), v);
    }
  });
}
