import 'package:flutter_test/flutter_test.dart';
import 'package:rekrab/ui/winnings_chart.dart';

void main() {
  test('the total starts again from 0 at each Rekrab', () {
    final runs = winningRuns([50, -300, 20, 10], [2, 4]);
    expect(runs.map((r) => r.$1), [0, 2, 4]);
    expect(runs.map((r) => r.$2), [
      [0, 50, -250],
      [0, 20, 30],
      [0],
    ]);
  });

  test('without a Rekrab it is one run', () {
    expect(winningRuns([5, -2], []).single.$2, [0, 5, 3]);
  });
}
