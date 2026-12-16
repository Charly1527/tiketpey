import 'package:flutter_test/flutter_test.dart';
import 'package:tikepay/core/utils/money.dart';

void main() {
  test('formats cents as MXN currency', () {
    expect(formatCents(2500), '\$25.00');
    expect(formatCents(11500), '\$115.00');
    expect(formatCents(123456), '\$1,234.56');
    expect(formatCents(0), '\$0.00');
    expect(formatCents(1), '\$0.01');
    expect(formatCents(-50), '-\$0.50');
  });

  test('parses peso input to cents', () {
    expect(parsePesosToCents('25'), 2500);
    expect(parsePesosToCents('25.5'), 2550);
    expect(parsePesosToCents('25.50'), 2550);
    expect(parsePesosToCents('\$1,234.56'), 123456);
    expect(parsePesosToCents('0'), 0);
    expect(parsePesosToCents(''), isNull);
    expect(parsePesosToCents('-10'), isNull);
    expect(parsePesosToCents('abc'), isNull);
    expect(parsePesosToCents('10.999'), isNull);
  });

  test('formats plain cents for inputs', () {
    expect(formatCentsPlain(2500), '25.00');
    expect(formatCentsPlain(5), '0.05');
  });
}
