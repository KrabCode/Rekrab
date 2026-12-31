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
          width: size.width,
          panel: Rect.fromLTRB(0, 552, size.width, size.height),
          spacing: 200,
          pod: const Size(150, 68),
          portrait: 72,
          portraitsAt: 64,
          betsAt: 248,
          potAt: 302,
          boardCard: 70,
          boardAt: 310,
          heroBetAt: 426,
          heroCard: 66,
          heroAt: 444,
        );
      case CanvasShape.short:
        // The panel is on the right.
        final width = size.width - 420;
        return TableLayout._(
          width: width,
          panel: Rect.fromLTRB(width, 56, size.width, size.height),
          stacked: true,
          spacing: min(200, (width - 20) / 5),
          pod: const Size(140, 68),
          portrait: 62,
          portraitsAt: 64,
          betsAt: 232,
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
          width: size.width,
          panel: Rect.fromLTRB(0, size.height - 280, size.width, size.height),
          stacked: true,
          tall: true,
          spacing: 86,
          pod: const Size(84, 68),
          portrait: 60,
          portraitsAt: 92 + extra * .1,
          betsAt: 259 + extra * .2,
          potAt: 305 + extra * .35,
          boardCard: 62,
          boardAt: 310 + extra * .4,
          heroBetAt: 411 + extra * .65,
          heroCard: 60,
          heroAt: 428 + extra * .8,
        );
    }
  }

  TableLayout._({
    required double width,
    required this.panel,
    required double spacing,
    required this.pod,
    required this.portrait,
    required double portraitsAt,
    required double betsAt,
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
        heroCards = Offset(
            width / 2 - (2 * heroCard + 22 + heroPod.width) / 2, heroAt) {
    final podAt = portraitsAt + portrait + 5;
    seats = [
      Offset(heroCards.dx + 2 * heroCard + 22 + heroPod.width / 2,
          heroAt + heroCard * .7),
      for (var i = -2; i <= 2; i++)
        Offset(width / 2 + i * spacing, podAt + pod.height / 2),
    ];
    portraits = [
      seats[0],
      for (final seat in seats.skip(1))
        Offset(seat.dx, portraitsAt + portrait / 2),
    ];
    final podEnd = podAt + pod.height, potText = potAt - 24;
    shownCard = min(min(48, spacing / 2 - 7), (potText - podEnd - 3) / 1.4);
    shownCards = [
      for (final seat in seats) Offset(seat.dx, (podEnd + potText) / 2),
    ];
    bets = [
      Offset(width / 2, heroBetAt),
      for (var i = -2; i <= 2; i++) Offset(width / 2 + i * spacing, betsAt),
    ];
    betsFrom = [
      Offset(seats[0].dx, heroBetAt),
      for (final seat in seats.skip(1))
        Offset(seat.dx, min(betsAt, seat.dy + pod.height / 2 + 14)),
    ];
  }

  static const heroPod = Size(104, 84);
  static const boardGap = 8.0;

  /// The middles of the players, and of what they bet. The hero is first.
  late final List<Offset> seats, bets;

  /// The middles of the portraits. The hero's is the middle of their stack.
  late final List<Offset> portraits;

  /// The middles of the opponents' cards at showdown, where their bets were.
  late final List<Offset> shownCards;
  late final double shownCard;

  /// Where bets start their slide, next to the player but clear of the text.
  late final List<Offset> betsFrom;
  final double betWidth;
  final Rect panel;

  /// The pot, or who won it.
  final Rect pot;

  /// The top left corner of a full board, and of the hero's cards.
  final Offset board, heroCards;
  final Size pod;
  final double boardCard, heroCard, portrait;

  /// The grade above the buttons instead of next to them.
  final bool stacked;
  final bool tall;
}
