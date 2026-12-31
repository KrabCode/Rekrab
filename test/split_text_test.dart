import 'package:flutter_test/flutter_test.dart';
import 'package:rekrab/engine/cards.dart';
import 'package:rekrab/engine/holdem.dart';
import 'package:rekrab/ui/table_screen.dart';

void main() {
  String split(String mine, String theirs, String board) {
    final h = HoldemHand(
        stacks: [100, 100, 100], button: 0, smallBlind: 1, bigBlind: 2);
    for (final (i, hole) in [mine, theirs].indexed) {
      h.seats[i].hole.setAll(0, parseCards(hole));
    }
    h.board.addAll(parseCards(board));
    return splitText(h, [0, 1], (seat) => ['Hero', 'Finn'][seat]);
  }

  test('a split names the hand, and says when it is the board', () {
    expect(split('Ac 2d', '3h 3s', '6c 7d 8h 9s Tc'),
        'Hero and Finn split, the board has a straight, ten high');
    expect(split('Jc 2d', 'Jh 3s', '7d 8h 9s Tc 2h'),
        'Hero and Finn split with a straight, jack high');
  });

  test('side pots with different hands name none', () {
    expect(split('Ac Ad', 'Kh Ks', '2c 7d 8h 9s 3c'),
        'Hero and Finn win a share');
  });
}
