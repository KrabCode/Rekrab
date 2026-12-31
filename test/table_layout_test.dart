import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rekrab/ui/canvas.dart';
import 'package:rekrab/ui/table_layout.dart';
import 'package:rekrab/ui/table_screen.dart';

void main() {
  for (final extra in const [0.0, 40.0, 100.0, 160.0]) {
    test('bets have their own place on a portrait table, $extra taller', () {
      final at =
          TableLayout(CanvasShape.tall, Size(440, tallHeight + extra));
      Rect card(Offset corner, double width, int count, double gap) =>
          Rect.fromLTWH(corner.dx, corner.dy, count * (width + gap),
              (width * 94 / 66).roundToDouble());
      final taken = {
        for (final (i, bet) in at.bets.indexed)
          'bet $i': Rect.fromCenter(center: bet, width: betWidth, height: 20),
        for (final (i, seat) in at.seats.indexed)
          'seat $i': Rect.fromCenter(
              center: seat, width: at.pod.width, height: at.pod.height),
        'pot': Rect.fromCenter(center: at.pot.center, width: 110, height: 20),
        'board': card(at.board, at.boardCard, 5, at.boardGap),
        'hero cards': card(
            at.seats[0] -
                Offset(at.heroCard + 6,
                    at.pod.height / 2 + (at.heroCard * 94 / 66).round()),
            at.heroCard, 2, 6),
        for (var i = 1; i < 6; i++)
          'button $i': Rect.fromCenter(
              center: at.seats[i] + at.buttonAt,
              width: at.button,
              height: at.button),
      };
      for (var i = 0; i < 6; i++) {
        final bet = taken['bet $i']!;
        expect(at.felt.contains(bet.topLeft), isTrue);
        expect(at.felt.contains(bet.bottomRight), isTrue);
        for (final MapEntry(:key, :value) in taken.entries) {
          if (key != 'bet $i') {
            expect(bet.overlaps(value), isFalse, reason: 'bet $i and $key');
          }
        }
      }
    });
  }
}
