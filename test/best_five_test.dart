import 'package:flutter_test/flutter_test.dart';
import 'package:rekrab/engine/cards.dart';
import 'package:rekrab/engine/evaluator.dart';

void main() {
  void best(String hole, String board, String five) => expect(
      bestFive(parseCards(hole), parseCards(board)),
      unorderedEquals(parseCards(five)));

  test('the winning five cards', () {
    best('5h 3s', '3d 3c Ts 7s As', '3s 3d 3c Ts As');
    best('Ac Kc', '9c Td Jh Qs Kh', 'Ac Td Jh Qs Kh');
  });

  test('the board alone when the hole cards do not help', () {
    best('Jc 2d', '9c Td Jh Qs Kh', '9c Td Jh Qs Kh');
    best('Ac Ad', '2h 3h 4h 5h 6h', '2h 3h 4h 5h 6h');
  });
}
