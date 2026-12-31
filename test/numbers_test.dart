import 'package:flutter_test/flutter_test.dart';
import 'package:rekrab/ui/theme.dart';

void main() {
  test('long numbers are short', () {
    for (final (n, text) in const [
      (0, '0'),
      (9999, '9999'),
      (10000, '10k'),
      (10449, '10.4k'),
      (-10449, '-10.4k'),
      (104900, '104k'),
      (999999, '999k'),
      (1000000, '1m'),
      (20250000, '20.2m'),
    ]) {
      expect(short(n), text);
    }
    expect(signed(12500), '+12.5k');
    expect(signed(-12500), '-12.5k');
  });
}
