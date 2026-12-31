import 'dart:math';
import 'dart:ui';

import 'canvas.dart';

/// Where everything at the table goes: the opponents in a row, clockwise from
/// the hero, then their bets, the pot, the board and the hero.
class TableLayout {
  factory TableLayout(CanvasShape shape, Size size) {
    switch (shape) {
      case CanvasShape.wide:
        return TableLayout._(
          canvas: size,
          width: size.width,
          panel: Rect.fromLTRB(0, 592, size.width, size.height),
          spacing: 200,
          pod: const Size(150, 68),
          portrait: 72,
          portraitsAt: 64,
          potAt: 302,
          boardCard: 80,
          boardAt: 312,
          heroBetAt: 441,
          heroCard: 76,
          heroAt: 460,
        );
      case CanvasShape.short:
        // The panel is on the right.
        final width = size.width - 420;
        return TableLayout._(
          canvas: size,
          width: width,
          panel: Rect.fromLTRB(width, 56, size.width, size.height),
          stacked: true,
          spacing: min(200, (width - 20) / 5),
          pod: const Size(140, 68),
          portrait: 62,
          portraitsAt: 64,
          potAt: 284,
          boardCard: 64,
          boardAt: 292,
          heroBetAt: 399,
          heroCard: 66,
          heroAt: 420,
        );
      case CanvasShape.tall:
        // Whatever is left spreads the rows out.
        final extra = min(160.0, size.height - tallHeight);
        return TableLayout._(
          canvas: size,
          width: size.width,
          panel: Rect.fromLTRB(0, size.height - 268, size.width, size.height),
          stacked: true,
          tall: true,
          spacing: 86,
          pod: const Size(84, 68),
          portrait: 60,
          portraitsAt: 92 + extra * .1,
          potAt: 306 + extra * .35,
          boardCard: 66,
          boardAt: 312 + extra * .4,
          heroBetAt: 421 + extra * .65,
          heroCard: 64,
          heroAt: 437 + extra * .8,
        );
    }
  }

  TableLayout._({
    required this.canvas,
    required double width,
    required this.panel,
    required double spacing,
    required this.pod,
    required this.portrait,
    required double portraitsAt,
    required double potAt,
    required this.boardCard,
    required double boardAt,
    required double heroBetAt,
    required this.heroCard,
    required double heroAt,
    this.stacked = false,
    this.tall = false,
  })  : betWidth = spacing - 6,
        pot = Rect.fromLTRB(
            width / 2 - min(250, width / 2 - 20), potAt - 46,
            width / 2 + min(250, width / 2 - 20), potAt),
        board = Offset(width / 2 - 2.5 * (boardCard + boardGap), boardAt),
        heroCards = Offset(width / 2 - heroCard - 6, heroAt) {
    final podAt = portraitsAt + portrait + 5;
    seats = [
      Offset(heroCards.dx + 2 * heroCard + 20 + heroPod.width / 2,
          heroAt + heroCard * .7),
      for (var i = -2; i <= 2; i++)
        Offset(width / 2 + i * spacing, podAt + pod.height / 2),
    ];
    portraits = [
      seats[0],
      for (final seat in seats.skip(1))
        Offset(seat.dx, portraitsAt + portrait / 2),
    ];
    shownCard = min(spacing / 2 - 7, (portrait + 8) / 1.4);
    bets = [
      Offset(width / 2, heroBetAt),
      // Right under the player, to belong to them and not to the pot.
      for (final seat in seats.skip(1))
        Offset(seat.dx, podAt + pod.height + 14),
    ];
  }

  static const heroPod = Size(92, 64);
  static const boardGap = 8.0;

  /// The middles of the players, and of what they bet. The hero is first.
  late final List<Offset> seats, bets;

  /// The middles of the portraits. The hero's is the middle of their stack.
  late final List<Offset> portraits;

  /// How wide the opponents' cards are at showdown, in place of the portrait.
  late final double shownCard;

  final double betWidth;
  final Size canvas;
  final Rect panel;

  /// The pot, or who won it.
  final Rect pot;

  /// The top left corner of a full board, and of the hero's cards.
  final Offset board, heroCards;

  /// Around an opponent whose turn it is, without the line for their action,
  /// which is still empty.
  Rect turn(int seat) => Rect.fromLTRB(
      seats[seat].dx - pod.width / 2,
      portraits[seat].dy - portrait / 2 - 7,
      seats[seat].dx + pod.width / 2,
      seats[seat].dy + 16);

  /// The hero's position, left of their cards.
  Rect get position => Rect.fromLTWH(
      heroCards.dx - 112, heroCards.dy, 100, heroCard * 1.4);
  final Size pod;
  final double boardCard, heroCard, portrait;

  /// The grade above the buttons instead of next to them.
  final bool stacked;
  final bool tall;
}
