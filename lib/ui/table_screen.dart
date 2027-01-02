import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../bots/coach.dart';
import '../engine/evaluator.dart';
import '../engine/holdem.dart';
import '../game/game.dart';
import '../game/keybinds.dart';
import '../game/updater.dart';
import '../l10n.dart';
import 'action_bar.dart';
import 'canvas.dart';
import 'chips.dart';
import 'crab_button.dart';
import 'ev_bars.dart';
import 'grade_glow.dart';
import 'hand_bricks.dart';
import 'playing_card.dart';
import 'portrait.dart';
import 'reveal_card.dart';
import 'review_screen.dart';
import 'settings_screen.dart';
import 'table_layout.dart';
import 'tag_chip.dart';
import 'theme.dart';
import 'thinking.dart';

/// Who shares the pot and with what, unless side pots went to different hands.
String splitText(
    HoldemHand h, List<int> winners, String Function(int seat) nameOf) {
  final names = winners.map(nameOf).join(t(' and '));
  final scores = winners.map(h.scoreOf).toSet();
  if (scores.length > 1) return t('{} win a share', [names]);
  final made = madeHandText(describe(scores.first));
  return evaluate(h.board) == scores.first
      ? t('{} split, the board has {}', [names, made])
      : t('{} split with {}', [names, made]);
}

class TableScreen extends StatelessWidget {
  const TableScreen({super.key, required this.game, this.updater});

  final Game game;
  final Updater? updater;

  @override
  Widget build(BuildContext context) => PopScope(
        canPop: false,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) _leave(context);
        },
        child: Scaffold(
          body: Focus(
            autofocus: true,
            onKeyEvent: _onKey,
            child: ListenableBuilder(
              listenable: game,
              builder: (context, _) => ScaledCanvas(
                  hasShort: true,
                  builder: (context, shape, size) =>
                      _canvas(
                      context, TableLayout(shape, size))),
            ),
          ),
        ),
      );

  KeyEventResult _onKey(FocusNode _, KeyEvent event) {
    final fresh = event is KeyDownEvent;
    switch (game.keys.of(event)) {
      case KeyAction.next:
        _next();
      case KeyAction.fold:
        if (fresh) game.choose(const PlayerAction.fold());
      case KeyAction.call:
        if (fresh) game.choose(const PlayerAction.call());
      case KeyAction.raise:
        // The action bar knows the size. This keeps it off a focused button.
        break;
      default:
        return KeyEventResult.ignored;
    }
    return KeyEventResult.handled;
  }

  void _next() {
    game.release();
    game.handRunning ? game.skipToEnd() : game.deal();
  }

  Future<void> _leave(BuildContext context) async {
    final h = game.hand;
    if (game.handRunning && !game.heroFolded && h!.seats[hero].totalBet > 0) {
      final sure = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(t('Leave during this hand?')),
          content: Text(t('You give up the {} you have in the pot.',
              [short(h.seats[hero].totalBet)])),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: Text(t('Keep playing'))),
            FilledButton(
                onPressed: () => Navigator.pop(context, true),
                child: Text(t('Leave table'))),
          ],
        ),
      );
      if (sure != true || !context.mounted) return;
    }
    Navigator.pop(context);
    game.leave();
  }

  bool get _showGrading =>
      game.hand != null &&
      game.grading &&
      (game.gradesLive || !game.handRunning);

  /// What the light is about: each decision as it is graded, or the worst one
  /// once the hand is over.
  Decision? get _lit {
    if (game.decisions.isEmpty) return null;
    if (game.gradesLive) return game.gradeFailed ? null : game.decisions.last;
    if (game.handRunning || game.grading) return null;
    return game.decisions
        .reduce((a, b) => b.grade.index > a.grade.index ? b : a);
  }

  Widget _canvas(BuildContext context, TableLayout at) {
    final h = game.hand;
    return Stack(
      children: [
        Positioned.fromRect(
            rect: at.panel, child: const ColoredBox(color: panel)),
        Positioned.fromRect(
          rect: at.panel,
          child: GradeGlow(_lit,
              grading: _showGrading,
              held: game.held != null ||
                  game.gradesLive &&
                      (game.handRunning || game.reading) &&
                      (game.grading || game.decisions.isNotEmpty)),
        ),
        Positioned(top: 0, left: 0, right: 0, height: at.tall ? 84 : 56, child: at.tall ? _tallTop(context) : _top(context)),
        // Level with the text next to it.
        SettingsButton(game, updater, top: at.tall ? 0 : 4),
        if (h != null) ...[
          if (!h.finished)
            _inPot(at, ChipPiles(h.pot, label: _potText(h), single: at.tall))
          else
            _inPot(at, _result(context, h, at)),
          for (var i = 0; i < 5; i++)
            Positioned(
              left: at.board.dx +
                  TableLayout.boardGap / 2 +
                  i * (at.boardCard + TableLayout.boardGap),
              top: at.board.dy,
              child: Container(
                width: at.boardCard,
                height: at.boardCard * 1.4,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(at.boardCard * .11),
                  border: Border.all(color: line),
                ),
              ),
            ),
          Positioned(
            key: ValueKey((h, 'board')),
            // Where a full board is centred, so dealt cards never move.
            left: at.board.dx,
            top: at.board.dy,
            child: Row(
              children: [
                for (final (i, card) in h.board.indexed)
                  Padding(
                    padding: const EdgeInsets.symmetric(
                        horizontal: TableLayout.boardGap / 2),
                    child: RevealCard(card,
                        dim: _faded(h, card),
                        width: at.boardCard, order: i < 3 ? i : 0, speed: game.rate),
                  ),
              ],
            ),
          ),
          for (var i = 0; i < 6; i++) ..._seat(h, i, at),
        ],
        Positioned.fromRect(
          // Cards and chips come and go before it, and it has animations to keep.
          key: const ValueKey('bottom'),
          rect: at.panel,
          child: _bottom(context, h, at),
        ),
        if (h != null && at.stacked)
          Positioned(
            key: const ValueKey('onward'),
            left: at.panel.left + 12,
            right: 12,
            bottom: 70,
            height: 52,
            child: Center(child: _onward(size: Size(at.panel.width - 24, 52))),
          )
        else if (h != null)
          Positioned(
            key: const ValueKey('onward'),
            right: 24,
            top: at.panel.top - 52,
            width: 220,
            height: 40,
            child: Center(child: _onward()),
          ),
        if (!at.stacked)
          Positioned(
            key: const ValueKey('evs'),
            left: 28,
            width: 370,
            bottom: at.canvas.height - at.panel.top + 14,
            child: _holdable(_evs(context),
                empty: _graded?.options.isEmpty ?? true),
          ),
        if (h != null) ..._hero(h, at),
        Positioned(
          key: const ValueKey('refill'),
          left: at.seats[hero].dx + TableLayout.heroPod.width / 2 + 2,
          // Level with the stack.
          top: at.seats[hero].dy + 14 - 18,
          child: _refill(context),
        ),
        if (h != null)
          for (final MapEntry(key: seat, value: amount) in game.refills.entries)
            Positioned.fill(
              key: ValueKey((identityHashCode(game.refills), 'refill', seat)),
              child: IgnorePointer(
                  child: RefillSlide(
                      amount: amount,
                      to: at.portraits[seat],
                      from: at.portraits[seat] + Offset(0, seat == hero ? 110 : -110),
                      speed: game.rate)),
            ),
        if (h != null && h.finished)
          for (var i = 0; i < 6; i++)
            if (h.seats[i].won > 0)
              Positioned.fill(
                key: ValueKey((h, i)),
                child: IgnorePointer(child: _PotSlide(
                    amount: h.seats[i].won,
                    to: at.portraits[i],
                    from: at.pot.topCenter + const Offset(0, 6),
                    speed: game.rate)),
              ),
      ],
    );
  }

  /// At showdown only the cards of the winning hands stay bright.
  bool _faded(HoldemHand h, int card) =>
      h.finished &&
      h.showdown &&
      !h.seats.any(
          (s) => s.won > 0 && bestFive(s.hole, h.board).contains(card));

  Widget _result(BuildContext context, HoldemHand h, TableLayout at) =>
      Text(_potText(h),
          style: Theme.of(context)
              .textTheme
              .titleMedium!
              .copyWith(fontSize: at.tall ? 15 : null));

  Widget _inPot(TableLayout at, Widget child) => Positioned.fromRect(
        rect: at.pot,
        child: Align(
          alignment: Alignment.bottomCenter,
          child: FittedBox(fit: BoxFit.scaleDown, child: child),
        ),
      );

  String _potText(HoldemHand h) {
    if (!h.finished) {
      final side = h.runningOut ? h.pots().where((p) => p.amount > 0) : const <Pot>[];
      return side.length > 1
          ? 'Pots ${side.map((p) => short(p.amount)).join(', ')}'
          : 'Pot ${short(h.pot)}';
    }
    final winners = [for (var i = 0; i < 6; i++) if (h.seats[i].won > 0) i];
    if (winners.length > 1) {
      return splitText(h, winners, game.nameOf);
    }
    final won = h.seats[winners.first].won;
    final result = t('{} wins {}', [game.nameOf(winners.first), short(won)]);
    final folder = h.lastFolder;
    if (h.showdown) {
      final made = madeHandText(describe(h.scoreOf(winners.first)));
      return t('{} with {}', [result, made]);
    }
    return folder == null
        ? result
        : result + t(', {} folds', [game.nameOf(folder)]);
  }

  Widget _top(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Row(
          children: [
            TextButton(
                onPressed: () => _leave(context),
                child: Text(t('Leave table'))),
            const SizedBox(width: 16),
            Text('${game.stakes.name} no-limit'),
            const SizedBox(width: 24),
            Text(netIn(signed(game.sessionNet), game.sessionHands),
                style: TextStyle(color: netColor(game.sessionNet))),
            const SizedBox(width: 24),
            Text('Bankroll ${short(game.stack)}', style: const TextStyle(color: mist)),
            const Spacer(),
            HandBricks(game.history,
                playing: game.handRunning,
                onOpen: (hand) => openReview(context, game, hand: hand)),
            const SizedBox(width: 16),
            TextButton(
              onPressed: game.history.isEmpty
                  ? null
                  : () => openReview(context, game),
              child: Text(t('Review hands')),
            ),
            // The settings are in the corner.
            SizedBox(width: SettingsButton.width - 8),
          ],
        ),
      );

  /// Two lines, for a portrait screen.
  Widget _tallTop(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8),
        child: Column(
          children: [
            SizedBox(
              height: 48,
              child: Row(
                children: [
                  TextButton(
                      onPressed: () => _leave(context),
                      child: Text(t('Leave table'))),
                  Expanded(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text('Bankroll ${short(game.stack)}',
                          style: const TextStyle(color: mist)),
                    ),
                  ),
                  TextButton(
                    onPressed: game.history.isEmpty
                        ? null
                        : () => openReview(context, game),
                    child: Text(t('Review')),
                  ),
                  SizedBox(width: SettingsButton.width - 6),
                ],
              ),
            ),
            SizedBox(
              height: 32,
              child: Row(
                children: [
                  const SizedBox(width: 12),
                  Text(game.stakes.name),
                  const SizedBox(width: 12),
                  Text(signed(game.sessionNet),
                      style: TextStyle(color: netColor(game.sessionNet))),
                  const SizedBox(width: 12),
                  Expanded(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerRight,
                      child: HandBricks(game.history,
                          playing: game.handRunning,
                          onOpen: (hand) =>
                              openReview(context, game, hand: hand)),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      );

  List<Widget> _seat(HoldemHand h, int seat, TableLayout at) {
    final s = h.seats[seat];
    final spot = at.seats[seat];
    final type = game.useTypes ? game.types[seat] : null;
    final showing = !s.folded && (h.runningOut || h.showdown);
    return [
      if (seat != hero) ...[
        if (h.toAct == seat)
          Positioned.fromRect(
            rect: at.turn(seat),
            child: DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: foam, width: 2),
              ),
            ),
          ),
        Positioned.fromRect(
          rect: Rect.fromCenter(
              center: at.portraits[seat],
              width: at.portrait + (showing ? 60 : 24),
              height: at.portrait + 8),
          child: showing ? _shown(h, seat, at) : _portrait(h, seat, at),
        ),
        // The cards need all of the portrait, and the bets are gone.
        if (showing)
          Positioned.fromRect(
            rect: Rect.fromCenter(
                center: at.bets[seat], width: at.betWidth, height: 28),
            child: Center(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Row(
                  spacing: 4,
                  children: [
                    if (preflopRaiser(h.events) == seat) const PfrChip(),
                    if (type != null) TypeChip(type),
                    if (h.button == seat) const DealerButton(size: 20),
                  ],
                ),
              ),
            ),
          ),
      ],
      if (seat != hero)
        Positioned.fromRect(
          rect: Rect.fromCenter(
              center: spot, width: at.pod.width, height: at.pod.height),
          child: _Pod(game: game, hand: h, seat: seat),
        ),
      // They are in the pot once cards turn up.
      if (s.streetBet > 0 && !h.finished && !h.runningOut)
        Positioned.fill(
          key: ValueKey((h, h.street, 'bet', seat)),
          child: IgnorePointer(
              child: PlacedBet(
                  amount: s.streetBet,
                  at: at.bets[seat],
                  width: at.betWidth,
                  single: at.tall,
                  speed: game.rate)),
        ),
    ];
  }

  Widget _portrait(HoldemHand h, int seat, TableLayout at) {
    final folded = h.seats[seat].folded;
    final type = game.useTypes ? game.types[seat] : null;
    return Stack(
      children: [
        Center(child: Portrait(seat, size: at.portrait, folded: folded)),
        if (type != null)
          Align(
              alignment: Alignment.topRight,
              child: Opacity(
                  opacity: folded ? .5 : 1,
                  child: TypeChip(type))),
        if (preflopRaiser(h.events) == seat)
          const Align(alignment: Alignment.bottomLeft, child: PfrChip()),
        if (h.button == seat)
          const Align(
              alignment: Alignment.bottomRight, child: DealerButton(size: 20)),
      ],
    );
  }

  Widget _shown(HoldemHand h, int seat, TableLayout at) => Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          for (final card in h.seats[seat].hole)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 2),
              child: PlayingCard(card,
                  width: at.shownCard, dim: _faded(h, card)),
            ),
        ],
      );

  List<Widget> _hero(HoldemHand h, TableLayout at) => [
        Positioned.fromRect(
          rect: at.position,
          child: FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerRight,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(positionName(h.positionOf(hero)),
                    style: const TextStyle(
                        color: mist,
                        fontSize: 34,
                        height: 1.1,
                        fontWeight: FontWeight.w700)),
                if (h.button == hero || preflopRaiser(h.events) == hero)
                  Row(
                    spacing: 4,
                    children: [
                      if (preflopRaiser(h.events) == hero) const PfrChip(),
                      if (h.button == hero) const DealerButton(size: 20),
                    ],
                  ),
              ],
            ),
          ),
        ),
        Positioned(
          left: at.heroCards.dx,
          top: at.heroCards.dy,
          child: Row(
            children: [
              for (final card in h.seats[hero].hole)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 3),
                  child: PlayingCard(card,
                      width: at.heroCard, dim: h.seats[hero].folded || _faded(h, card)),
                ),
            ],
          ),
        ),
        Positioned.fromRect(
          rect: Rect.fromCenter(
              center: at.seats[hero],
              width: TableLayout.heroPod.width,
              height: TableLayout.heroPod.height),
          child: _Pod(game: game, hand: h, seat: hero),
        ),
      ];

  Widget _bottom(BuildContext context, HoldemHand? h, TableLayout at) =>
      at.stacked ? _bottomColumn(context, h, at) : _bottomRow(context, h, at);

  Widget _bottomRow(BuildContext context, HoldemHand? h, TableLayout at) => Row(
        children: [
          SizedBox(
            width: 626,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(28, 12, 16, 8),
              child: _holdable(_verdict(context, h, at)),
            ),
          ),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 24, 12),
              child: _controls(h),
            ),
          ),
        ],
      );

  /// The grade above the controls.
  Widget _bottomColumn(BuildContext context, HoldemHand? h, TableLayout at) => Stack(
        children: [
          Positioned.fill(
            // The sizes make room once the hand is over.
            bottom: h?.finished ?? false ? 126 : 164,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
              child: _holdable(_verdict(context, h, at)),
            ),
          ),
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            height: 164,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(4, 0, 12, 12),
              child: _controls(h, stacked: true, tall: at.tall),
            ),
          ),
        ],
      );

  /// Rekrab below 1000, or a re-buy while there are chips left to bring.
  Widget _refill(BuildContext context) {
    String caption(String text, bool queued) => queued
        ? t('After this hand (undo)')
        : game.handRunning
            ? t('{} after this hand', [text])
            : text;
    return AnimatedSwitcher(
      duration: Duration(
          milliseconds: MediaQuery.disableAnimationsOf(context) ? 0 : 400),
      child: game.canRekrab
          ? CrabButton(
              caption: caption(t('Back to {}', [bankroll]), game.rekrabQueued),
              queued: game.rekrabQueued,
              onPressed: game.rekrab,
            )
          : game.canRebuy
              ? RefillButton(
                  queued: game.rebuyQueued,
                  onPressed: game.rebuy,
                  icon: Icon(Icons.vertical_align_top,
                      size: 24,
                      semanticLabel:
                          'Re-buy, ${caption(t('Up to {}', [game.fullBuyIn]), game.rebuyQueued)}'),
                )
              : const SizedBox(),
    );
  }

  /// The decision whose grade can be read now, and not yet the whole hand's.
  Decision? get _graded {
    if (game.held case final held?) return held;
    final h = game.hand;
    if (h == null || _showGrading || game.decisions.isEmpty) return null;
    if (game.gradeFailed) return null;
    if (!game.gradesLive || h.finished && !game.reading) return null;
    return game.decisions.last;
  }

  /// A click keeps the grade up and the table still, and one anywhere else lets
  /// go again.
  Widget _holdable(Widget child, {bool empty = false}) {
    final d = _graded, held = game.held != null;
    return TapRegion(
      groupId: 'coach',
      onTapOutside: held ? (_) => game.release() : null,
      child: MouseRegion(
        cursor: d == null ? MouseCursor.defer : SystemMouseCursors.click,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: d == null ? null : () => held ? game.release() : game.hold(d),
          child: Stack(
            clipBehavior: Clip.none,
            fit: StackFit.passthrough,
            children: [
              child,
              if (held && !empty)
                Positioned(
                  left: -10,
                  right: -10,
                  top: -6,
                  bottom: -6,
                  child: IgnorePointer(
                    child: DecoratedBox(
                      key: const ValueKey('held'),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: foam, width: 1.5),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  /// The values left of the board, where nothing else is.
  Widget _evs(BuildContext context) {
    final d = _graded;
    return AnimatedSwitcher(
      duration: Duration(
          milliseconds: MediaQuery.disableAnimationsOf(context) ? 0 : 300),
      layoutBuilder: (current, previous) => Stack(
          alignment: Alignment.bottomLeft,
          children: [...previous, if (current != null) current]),
      child: d == null || d.options.isEmpty
          ? const SizedBox()
          : EvBars(d, key: ObjectKey(d)),
    );
  }

  Widget _verdict(BuildContext context, HoldemHand? h, TableLayout at) {
    final still = MediaQuery.disableAnimationsOf(context);
    return AnimatedSwitcher(
    duration: Duration(milliseconds: still ? 0 : 450),
    reverseDuration: Duration(milliseconds: still ? 0 : 150),
    // The old text is gone before the new one shows.
    switchInCurve: const Interval(.3, 1, curve: Curves.easeOut),
    layoutBuilder: (current, previous) => Stack(
        fit: StackFit.expand, children: [...previous, if (current != null) current]),
    transitionBuilder: (child, shown) => FadeTransition(
      opacity: shown,
      child: AnimatedBuilder(
        animation: shown,
        builder: (_, child) => Transform.translate(
            offset: Offset(0, 5 * (1 - shown.value)),
            child: child),
        child: child,
      ),
    ),
    child: _feedback(context, h, at),
  );
  }

  Widget _feedback(BuildContext context, HoldemHand? h, TableLayout at) {
    const nothing = SizedBox(key: ValueKey('nothing'));
    if (h == null) return nothing;
    if (_showGrading) {
      return Text(t('Grading'),
          key: const ValueKey('grading'), style: const TextStyle(color: mist));
    }
    if (game.decisions.isEmpty) return nothing;
    // After a fold the hand can be over before its grade has been read.
    if (h.finished &&
        game.held == null &&
        !(game.gradesLive && game.reading)) {
      return _HandGrades(
        key: ObjectKey(h),
        decisions: game.decisions,
        onOpen: (i) => openReview(context, game,
            hand: game.history.firstOrNull, decision: i),
      );
    }
    final d = _graded;
    if (d == null) return nothing;
    final bars = at.stacked && d.options.isNotEmpty;
    final beside = bars && at.tall;
    final reason = Text(reasonText(d.reason),
        maxLines: beside ? null : 4,
        overflow: beside ? null : TextOverflow.ellipsis,
        style: TextStyle(
            fontSize: beside ? 12.5 : 13.5, height: beside ? 1.2 : 1.3));
    final text = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text.rich(
          TextSpan(children: [
            TextSpan(
                text: gradeName(d.grade),
                style: TextStyle(fontSize: 20, color: gradeColor(d.grade))),
            TextSpan(
                text: d.grade == Grade.good
                    ? '   ${actionText(d.chosen)}'
                    : '   ${t('{}. Better: {}', [
                            actionText(d.chosen),
                            actionText(d.best)
                          ])}'),
          ]),
          maxLines: beside ? 2 : 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
              fontSize: 16, height: 1.2, fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 4),
        beside ? reason : Flexible(child: reason),
      ],
    );
    if (!bars) return KeyedSubtree(key: ObjectKey(d), child: text);
    if (!beside) {
      return Column(
        key: ObjectKey(d),
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Flexible(child: text),
          const SizedBox(height: 12),
          EvBars(d),
        ],
      );
    }
    return Row(
      key: ObjectKey(d),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: LayoutBuilder(
            // A long text gets smaller instead of losing its end.
            builder: (_, box) => FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.topLeft,
              child: SizedBox(width: box.maxWidth, child: text),
            ),
          ),
        ),
        const SizedBox(width: 12),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.topRight,
          child: SizedBox(width: 190, child: EvBars(d, small: true)),
        ),
      ],
    );
  }

  /// Always there, so nothing jumps around. It fades when there is no choice.
  Widget _controls(HoldemHand? h, {bool stacked = false, bool tall = false}) {
    if (h == null) return const SizedBox();
    final seat = game.heroFolded || h.toAct == hero ? null : h.toAct;
    return Stack(
      clipBehavior: Clip.none,
      children: [
        ActionBar(
          hand: h,
          keys: game.keys,
          onAction: game.choose,
          openSize: game.openSize,
          onOpenSize: game.setOpenSize,
          betSize: game.betSize,
          onBetSize: game.setBetSize,
          enabled: game.heroToAct || game.canQueue,
          waiting: !game.heroToAct || game.queued != null,
          queued: game.queued,
          onCancel: game.unqueue,
          stacked: stacked,
          // Dealing and skipping take their place.
          sized: !stacked || game.handRunning && !game.heroFolded,
        ),
        Positioned(
          right: 4,
          // Above the bar when it is wide.
          top: stacked ? -20 : -36,
          // The values are there on an upright phone.
          child: Thinking(seat == null ||
                  tall && (_graded?.options.isNotEmpty ?? false)
              ? null
              : game.nameOf(seat)),
        ),
      ],
    );
  }

  /// Skipping the rest of a hand, then dealing the next.
  Widget _onward({Size size = const Size(220, 40)}) {
    final key = game.keys.label(KeyAction.next);
    String label(String text) => onPhone
        ? t(text).replaceFirst(' ({})', '')
        : t(text, [key]);
    final (text, onPressed) = !game.handRunning
        ? game.tableStack == 0
            ? (t('Out of chips'), null)
            : (label('Deal next hand ({})'), game.deal)
        : game.heroFolded
            ? (label('Skip to the end ({})'), game.skipToEnd)
            : (null, null);
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 200),
      child: text == null
          ? const SizedBox()
          : onPressed == null
              ? Text(text)
              // No keys: one that comes back mid-fade would clash with itself.
              : game.handRunning
                  ? OutlinedButton(
                      style: OutlinedButton.styleFrom(fixedSize: size),
                      onPressed: onPressed,
                      child: FittedBox(fit: BoxFit.scaleDown, child: Text(text)))
                  : FilledButton(
                      style: FilledButton.styleFrom(
                        fixedSize: size,
                        backgroundColor: raised,
                        foregroundColor: foam,
                        side: const BorderSide(color: line),
                      ),
                      onPressed: onPressed,
                      child: FittedBox(fit: BoxFit.scaleDown, child: Text(text))),
    );
  }
}

class _Pod extends StatelessWidget {
  const _Pod({required this.game, required this.hand, required this.seat});

  final Game game;
  final HoldemHand hand;
  final int seat;

  @override
  Widget build(BuildContext context) {
    final s = hand.seats[seat];
    // The others get theirs around the portrait too.
    final acting = seat == hero && hand.toAct == hero;
    final won = hand.finished && s.won > 0;
    final stack = seat == hero ? game.heroStack : s.stack;
    Widget row(double height, Widget child) => SizedBox(
        height: height,
        child: Center(child: FittedBox(fit: BoxFit.scaleDown, child: child)));
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      decoration: BoxDecoration(
        color: won ? foam : null,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
            color: acting || won ? foam : Colors.transparent, width: 2),
      ),
      child: DefaultTextStyle.merge(
        style: TextStyle(
            color: won
                ? ink
                : s.folded
                    ? mist
                    : foam,
            height: 1.2),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            SizedBox(
              height: seat == hero ? 28 : 22,
              child: Center(
                child: Text(game.nameOf(seat),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                        fontSize: seat == hero ? 20 : null,
                        fontWeight: FontWeight.w700)),
              ),
            ),
            row(
              seat == hero ? 28 : 20,
              Text(s.allIn && !hand.finished ? 'All in' : short(stack),
                  style: TextStyle(fontSize: seat == hero ? 23 : 16)),
            ),
            // The hero knows what they did.
            if (seat != hero)
              row(17, Text(_status(s), style: const TextStyle(fontSize: 13))),
          ],
        ),
      ),
    );
  }

  String _status(SeatState s) {
    if (hand.finished && s.net != 0) return signed(s.net);
    if (s.folded) return '';
    for (final e in hand.events.reversed) {
      if (e.street != hand.street) break;
      if (e.seat != seat) continue;
      return switch (e.kind) {
        EventKind.blind || EventKind.fold => '',
        EventKind.check => 'Check',
        EventKind.call => 'Call',
        EventKind.bet => 'Bet',
        EventKind.raise => 'Raise',
      };
    }
    return '';
  }
}

/// Holds the pot in place for a moment, then slides it to a winner. The timing
/// matches the win sound.
class _PotSlide extends StatelessWidget {
  const _PotSlide(
      {required this.amount,
      required this.from,
      required this.to,
      required this.speed});

  final int amount;
  final Offset from;
  final Offset to;
  final double speed;

  static const _size = 22.0;
  static const _most = 10;

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.disableAnimationsOf(context)) return const SizedBox();
    final chips = chipsFor(amount).take(_most).toList();
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: (winHold + winSlide) * (1 / speed),
      curve: Interval(
          winHold.inMilliseconds / (winHold + winSlide).inMilliseconds, 1),
      builder: (_, t, __) => Stack(
        children: [
          if (t < 1)
            for (var i = 0; i < chips.length; i++) _chip(chips[i], i, t),
        ],
      ),
    );
  }

  Widget _chip(int value, int i, double t) {
    final start = .15 + i * .025;
    // A sunflower spiral spreads any number of chips evenly.
    final scatter = Offset.fromDirection(i * 2.4, 5 * sqrt(i));
    final moved =
        Interval(start, start + .5, curve: Curves.easeInOutCubic).transform(t);
    final at = Offset.lerp(from + scatter, to + scatter * .5, moved)!;
    return Positioned(
      left: at.dx - _size / 2,
      top: at.dy - _size / 2,
      child: Opacity(
        opacity: 1 - const Interval(.88, 1).transform(t),
        child: PokerChip(value, size: _size),
      ),
    );
  }
}

/// A bet in front of its player. It fades in, and grows at once on a raise.
class PlacedBet extends StatelessWidget {
  const PlacedBet(
      {super.key,
      required this.amount,
      required this.at,
      this.width = 220,
      this.single = false,
      required this.speed});

  final int amount;
  final Offset at;

  /// The most it takes up.
  final double width;

  /// One chip and the amount instead of piles.
  final bool single;
  final double speed;

  @override
  Widget build(BuildContext context) {
    final still = MediaQuery.disableAnimationsOf(context);
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: still ? 1 : 0, end: 1),
      duration: const Duration(milliseconds: 300) * (1 / speed),
      curve: Curves.easeOut,
      builder: (_, shown, child) => Opacity(opacity: shown, child: child),
      child: Stack(
        children: [
          Positioned.fromRect(
            rect: Rect.fromCenter(center: at, width: width, height: 28),
            child: Center(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: ChipPiles(amount, single: single),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// A few chips from behind a player into their stack.
class RefillSlide extends StatelessWidget {
  const RefillSlide(
      {super.key,
      required this.amount,
      required this.to,
      required this.from,
      required this.speed});

  final int amount;
  final Offset to;
  final Offset from;
  final double speed;

  static const _size = 20.0;
  static const _most = 5;

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.disableAnimationsOf(context)) return const SizedBox();
    final chips = chipsFor(amount).take(_most).toList();
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: const Duration(milliseconds: 800) * (1 / speed),
      builder: (_, t, __) => Stack(
        children: [
          if (t < 1)
            for (final (i, value) in chips.indexed) _chip(value, i, t),
        ],
      ),
    );
  }

  Widget _chip(int value, int i, double t) {
    final start = i * .08;
    final moved = Interval(start, start + .6, curve: Curves.easeInOutCubic)
        .transform(t);
    final at = Offset.lerp(from, to, moved)!;
    return Positioned(
      left: at.dx - _size / 2,
      top: at.dy - _size / 2,
      child: Opacity(
        opacity: Interval(start, start + .15).transform(t) *
            (1 - Interval(start + .5, start + .65).transform(t)),
        child: PokerChip(value, size: _size),
      ),
    );
  }
}

/// Every decision of the finished hand, each opening its full review.
class _HandGrades extends StatelessWidget {
  const _HandGrades({super.key, required this.decisions, required this.onOpen});

  final List<Decision> decisions;
  final ValueChanged<int> onOpen;

  @override
  Widget build(BuildContext context) => DefaultTextStyle.merge(
      style: const TextStyle(fontSize: 15, height: 1.2),
      child: ListView(
        padding: EdgeInsets.zero,
        children: [
          for (var i = 0; i < decisions.length; i++)
            InkWell(
              onTap: () => onOpen(i),
              borderRadius: BorderRadius.circular(6),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 1.5, horizontal: 6),
                child: Row(
                  children: [
                    SizedBox(
                        width: 62, child: Text(streetName(decisions[i].street))),
                    Expanded(
                      child: Text(
                        decisions[i].grade == Grade.good
                            ? actionText(decisions[i].chosen)
                            : t('{} (better: {})', [
                                actionText(decisions[i].chosen),
                                actionText(decisions[i].best)
                              ]),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    Text(gradeName(decisions[i].grade),
                        style: TextStyle(
                            fontWeight: FontWeight.w700,
                            color: gradeColor(decisions[i].grade))),
                  ],
                ),
              ),
            ),
        ],
      ));
}
