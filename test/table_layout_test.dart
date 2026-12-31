import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rekrab/ui/canvas.dart';
import 'package:rekrab/ui/table_layout.dart';

void main() {
  for (final (shape, size) in const [
    (CanvasShape.wide, Size(1280, 720)),
    (CanvasShape.short, Size(1242, 540)),
    (CanvasShape.short, Size(1572, 540)),
    (CanvasShape.tall, Size(tallWidth, tallHeight)),
    (CanvasShape.tall, Size(tallWidth, tallHeight + 160)),
  ]) {
    test('nothing overlaps in ${shape.name} $size', () {
      final at = TableLayout(shape, size);
      final parts = {
        for (final (i, bet) in at.bets.indexed)
          'bet $i':
              Rect.fromCenter(center: bet, width: at.betWidth, height: 28),
        for (var i = 1; i < 6; i++) ...{
          'seat $i': Rect.fromCenter(
              center: at.seats[i], width: at.pod.width, height: at.pod.height),
          'portrait $i': Rect.fromCenter(
              center: at.portraits[i],
              width: at.portrait + 24,
              height: at.portrait + 8),
        },
        'hero': Rect.fromCenter(
            center: at.seats[0],
            width: TableLayout.heroPod.width,
            height: TableLayout.heroPod.height),
        'hero cards':
            at.heroCards & Size(at.heroCard * 2 + 12, at.heroCard * 1.4),
        'pot': Rect.fromLTRB(
            at.pot.left, at.pot.bottom - 24, at.pot.right, at.pot.bottom),
        'board': at.board &
            Size(5 * (at.boardCard + TableLayout.boardGap), at.boardCard * 1.4),
        'panel': at.panel,
        'top': Rect.fromLTWH(
            0, 0, size.width, shape == CanvasShape.tall ? 84 : 56),
      }.entries.toList();
      for (var i = 0; i < 6; i++) {
        final slide =
            Rect.fromCenter(center: at.betsFrom[i], width: 60, height: 28);
        for (final MapEntry(:key, :value) in parts) {
          if (key.startsWith('seat') || key.startsWith('hero')) {
            expect(slide.deflate(.5).overlaps(value), isFalse,
                reason: 'start of bet $i and $key');
          }
        }
      }
      for (var i = 1; i < 6; i++) {
        final cards = Rect.fromCenter(
            center: at.shownCards[i],
            width: at.shownCard * 2 + 8,
            height: at.shownCard * 1.4);
        expect(at.shownCard, greaterThan(30));
        for (final MapEntry(:key, :value) in parts) {
          // Bets are gone by then.
          if (!key.startsWith('bet')) {
            expect(cards.deflate(.5).overlaps(value), isFalse,
                reason: 'shown cards $i and $key');
          }
        }
      }
      for (var a = 0; a < parts.length; a++) {
        expect(parts[a].value.left, greaterThanOrEqualTo(0));
        for (var b = a + 1; b < parts.length; b++) {
          // Rounding aside.
          expect(parts[a].value.deflate(.5).overlaps(parts[b].value), isFalse,
              reason: '${parts[a].key} and ${parts[b].key}');
        }
      }
    });
  }
}
