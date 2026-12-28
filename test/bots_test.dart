import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:rekrab/bots/ranges.dart';
import 'package:rekrab/bots/reads.dart';
import 'package:rekrab/engine/cards.dart';

void main() {
  test('starting hands are ordered sensibly', () {
    double p(String c) => percentileOf(parseCards(c));
    expect(p('As Ad'), lessThan(.005));
    expect(p('Ks Kd'), lessThan(p('As Kd')));
    expect(p('As Ks'), lessThan(p('As Kd')));
    expect(p('Js Ts'), lessThan(p('Jd 4s')));
    expect(p('7s 2d'), greaterThan(.95));
  });

  test('equity matches known matchups', () {
    final eq = equity(parseCards('As Ad'), const [], const [Read(0, 1, 0)],
        Random(1), 20000);
    expect(eq, closeTo(.852, .015));
  });
}
