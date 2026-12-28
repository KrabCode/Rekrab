import 'package:flutter_test/flutter_test.dart';
import 'package:rekrab/ui/chips.dart';

void main() {
  test('amounts break into the fewest chips', () {
    expect(chipsFor(131), [100, 25, 5, 1]);
    expect(chipsFor(1240), [500, 500, 100, 100, 25, 5, 5, 5]);
    for (var amount = 0; amount <= 6000; amount++) {
      expect(chipsFor(amount).fold(0, (a, b) => a + b), amount);
    }
  });
}
