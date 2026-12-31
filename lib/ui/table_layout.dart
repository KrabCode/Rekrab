import 'dart:math';
import 'dart:ui';

import 'canvas.dart';

/// Where everything at the table goes. Seats are clockwise from the hero.
class TableLayout {
  const TableLayout._({
    required this.seats,
    required this.bets,
    required this.felt,
    required this.panel,
    required this.pot,
    required this.board,
    this.pod = const Size(172, 56),
    this.boardCard = 62,
    this.boardGap = 8,
    this.heroCard = 66,
    this.card = 44,
    this.button = 38,
    this.buttonAt = const Offset(89, -39),
    this.heroButtonAt = const Offset(-115, 0),
    this.pfrAt = const Offset(-78, 20),
    this.stacked = true,
    this.tall = false,
  });

  factory TableLayout(CanvasShape shape, Size size) => switch (shape) {
        CanvasShape.wide => _wide,
        CanvasShape.short => _short(size),
        CanvasShape.tall => _tall(size),
      };

  final List<Offset> seats;
  final List<Offset> bets;
  final Rect felt;
  final Rect panel;

  /// The pot, or who won it.
  final Rect pot;

  /// The top left corner of a full board.
  final Offset board;
  final Size pod;
  final double boardCard, boardGap, heroCard, card;

  /// The dealer button's size, and its middle from the middle of a pod.
  final double button;
  final Offset buttonAt, heroButtonAt;
  final Offset pfrAt;

  /// The grade above the buttons instead of next to them.
  final bool stacked;
  final bool tall;

  static const _wide = TableLayout._(
    seats: [
      Offset(640, 500),
      Offset(196, 392),
      Offset(226, 176),
      Offset(640, 146),
      Offset(1054, 176),
      Offset(1084, 392),
    ],
    bets: [
      Offset(796, 420),
      Offset(376, 350),
      Offset(396, 222),
      Offset(806, 190),
      Offset(884, 222),
      Offset(904, 350),
    ],
    felt: Rect.fromLTWH(180, 104, 920, 392),
    panel: Rect.fromLTWH(0, 552, 1280, 168),
    pot: Rect.fromLTWH(390, 186, 500, 50),
    board: Offset(465, 244),
    stacked: false,
  );

  /// Like the wide one, with the panel on the right.
  static TableLayout _short(Size size) {
    const side = 420.0;
    final width = size.width - side;
    final middle = width / 2;
    final room = min(500.0, width - 620);
    return TableLayout._(
      seats: [
        Offset(middle, 500),
        const Offset(110, 392),
        const Offset(140, 176),
        Offset(middle, 146),
        Offset(width - 140, 176),
        Offset(width - 110, 392),
      ],
      bets: [
        Offset(middle + 140, 420),
        const Offset(236, 350),
        const Offset(272, 200),
        Offset(middle + 138, 150),
        Offset(width - 272, 200),
        Offset(width - 236, 350),
      ],
      felt: Rect.fromLTRB(100, 104, width - 100, 496),
      panel: Rect.fromLTRB(width, 56, size.width, size.height),
      pot: Rect.fromLTWH(middle - room / 2, 186, room, 50),
      board: Offset(middle - 175, 244),
    );
  }

  static TableLayout _tall(Size size) {
    const panel = 280.0;
    // Whatever is left spreads the seats out.
    final extra = min(160.0, size.height - tallHeight);
    final half = extra / 2;
    final bottom = 520 + extra;
    return TableLayout._(
      seats: [
        Offset(220, bottom - 36),
        Offset(68, 406 + half),
        Offset(68, 226 + half / 2),
        const Offset(220, 160),
        Offset(372, 226 + half / 2),
        Offset(372, 406 + half),
      ],
      bets: [
        // On the felt: one row under the board, the others around the pot.
        Offset(220, 359 + half * 1.375),
        Offset(162, 359 + half * 1.375),
        Offset(163, 264 + half * .65),
        Offset(220, 207 + half * .15),
        Offset(277, 264 + half * .65),
        Offset(278, 359 + half * 1.375),
      ],
      felt: Rect.fromLTRB(50, 134, 390, bottom - 36),
      panel: Rect.fromLTRB(0, size.height - panel, size.width, size.height),
      pot: Rect.fromLTWH(134, 206 + half * .45, 172, 54),
      board: Offset(100, 278 + half * .75),
      pod: const Size(124, 52),
      boardCard: 44,
      boardGap: 4,
      heroCard: 56,
      card: 34,
      button: 28,
      buttonAt: const Offset(50, -40),
      heroButtonAt: const Offset(-84, 0),
      pfrAt: const Offset(-56, 18),
      tall: true,
    );
  }
}
