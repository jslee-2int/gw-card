import 'package:flutter_test/flutter_test.dart';
import 'package:gw_card/util/format.dart';

void main() {
  test('splitVat matches the server calculation (exact integer math)', () {
    expect(splitVat(110000), (100000, 10000));
    expect(splitVat(11000), (10000, 1000));
    expect(splitVat(-11000), (-10000, -1000));
    expect(splitVat(48000), (43636, 4364));
    expect(splitVat(29000), (26363, 2637));
    expect(splitVat(0), (0, 0));
  });

  test('parseAmount keeps digits only', () {
    expect(parseAmount('12,300원'), 12300);
    expect(parseAmount(''), isNull);
    expect(parseAmount('abc'), isNull);
  });
}
