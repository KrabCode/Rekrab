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
import 'grade_glow.dart';
import 'hand_bricks.dart';
import 'playing_card.dart';
import 'reveal_card.dart';
import 'review_screen.dart';
import 'settings_screen.dart';
import 'table_layout.dart';
import 'tag_chip.dart';
import 'theme.dart';
import 'thinking.dart';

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
                      _canvas(context, TableLayout(shape, size), size)),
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

  void _next() => game.handRunning ? game.skipToEnd() : game.deal();

  Future<void> _leave(BuildContext context) async {
    final h = game.hand;
    if (game.handRunning && !game.heroFolded && h!.seats[hero].totalBet > 0) {
      final sure = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(t('Leave during this hand?')),
          content: Text(t('You give up the {} you have in the pot.',
              [h.seats[hero].totalBet])),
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
      (game.gradeLive || !game.handRunning);

  /// What the light is about: each decision as it is graded, or the worst one
  /// once the hand is over.
  Decision? get _lit {
    if (game.decisions.isEmpty) return null;
    if (game.gradeLive) return game.decisions.last;
    if (game.handRunning || game.grading) return null;
    return game.decisions
        .reduce((a, b) => b.grade.index > a.grade.index ? b : a);
  }

  Widget _canvas(BuildContext context, TableLayout at, Size size) {
    final h = game.hand;
    return Stack(
      children: [
        Positioned.fromRect(
          rect: at.felt,
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: felt,
              borderRadius: BorderRadius.circular(196),
              border: Border.all(color: line, width: 2),
            ),
          ),
        ),
        Positioned.fromRect(
            rect: at.panel, child: const ColoredBox(color: panel)),
        Positioned.fromRect(
          rect: at.panel,
          child: GradeGlow(_lit,
              grading: _showGrading,
              held: game.gradeLive &&
                  (game.handRunning || game.reading) &&
                  (game.grading || game.decisions.isNotEmpty)),
        ),
        Positioned(top: 0, left: 0, right: 0, height: at.tall ? 84 : 56, child: at.tall ? _tallTop(context) : _top(context)),
        SettingsButton(game, updater),
        if (h != null) ...[
          if (!h.finished)
            _inPot(at, ChipPiles(h.pot, label: _potText(h), single: at.tall))
          else if (!at.tall)
            _inPot(at, _result(context, h, at)),
          Positioned(
            key: ValueKey((h, 'board')),
            // Where a full board is centred, so dealt cards never move.
            left: at.board.dx,
            top: at.board.dy,
            child: Row(
              children: [
                for (final (i, card) in h.board.indexed)
                  Padding(
                    padding: EdgeInsets.symmetric(horizontal: at.boardGap / 2),
                    child: RevealCard(card,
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
            bottom: 88,
            height: 52,
            child: Center(child: _onward(size: Size(at.panel.width - 24, 52))),
          )
        else if (h != null)
          Positioned(
            key: const ValueKey('onward'),
            right: 24,
            top: 500,
            width: 220,
            height: 40,
            child: Center(child: _onward()),
          ),
        if (h != null) ..._hero(h, at),
        Positioned(
          key: const ValueKey('refill'),
          left: at.seats[hero].dx + at.pod.width / 2 + 2,
          // Level with the stack.
          top: at.seats[hero].dy + 10 - 18,
          child: _refill(context),
        ),
        if (preflopRaiser(h?.events ?? const []) case final seat?)
          Positioned(
              left: at.seats[seat].dx + at.pfrAt.dx,
              top: at.seats[seat].dy + at.pfrAt.dy,
              child: const PfrChip()),
        if (h != null && game.useTypes && at.tall)
          for (final (seat, type) in game.types.indexed)
            if (type != null)
              Positioned(
                  right: size.width - at.seats[seat].dx + at.pfrAt.dx,
                  top: at.seats[seat].dy + at.pfrAt.dy,
                  child: TypeChip(type)),
        if (h != null)
          for (final MapEntry(key: seat, value: amount) in game.refills.entries)
            Positioned.fill(
              key: ValueKey((identityHashCode(game.refills), 'refill', seat)),
              child: IgnorePointer(
                  child: RefillSlide(
                      amount: amount,
                      to: at.seats[seat],
                      middle: at.felt.center,
                      speed: game.rate)),
            ),
        if (h != null && h.finished)
          for (var i = 0; i < 6; i++)
            if (h.seats[i].won > 0)
              Positioned.fill(
                key: ValueKey((h, i)),
                child: IgnorePointer(child: _PotSlide(
                    amount: h.seats[i].won,
                    to: at.seats[i],
                    from: at.pot.topCenter + const Offset(0, 6),
                    speed: game.rate)),
              ),
        // There is no room next to the chips on their way to the winner.
        if (h != null && h.finished && at.tall)
          _inPot(
            at,
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              decoration: BoxDecoration(
                  color: Colors.black54,
                  borderRadius: BorderRadius.circular(8)),
              child: _result(context, h, at),
            ),
          ),
      ],
    );
  }

  Widget _result(BuildContext context, HoldemHand h, TableLayout at) =>
      ConstrainedBox(
        constraints: BoxConstraints(maxWidth: at.pot.width),
        child: Text(_potText(h),
            textAlign: TextAlign.center,
            style: Theme.of(context)
                .textTheme
                .titleMedium!
                .copyWith(fontSize: at.tall ? 15 : null)),
      );

  Widget _inPot(TableLayout at, Widget child) => Positioned.fromRect(
        rect: at.pot,
        child: Align(
          alignment: at.tall ? Alignment.center : Alignment.bottomCenter,
          child: FittedBox(fit: BoxFit.scaleDown, child: child),
        ),
      );

  String _potText(HoldemHand h) {
    if (!h.finished) {
      final side = h.runningOut ? h.pots().where((p) => p.amount > 0) : const <Pot>[];
      return side.length > 1
          ? 'Pots ${side.map((p) => p.amount).join(', ')}'
          : 'Pot ${h.pot}';
    }
    final winners = [for (var i = 0; i < 6; i++) if (h.seats[i].won > 0) i];
    if (winners.length > 1) {
      return t('{} win a share',
          [winners.map((i) => game.nameOf(i)).join(t(' and '))]);
    }
    final won = h.seats[winners.first].won;
    final result = t('{} wins {}', [game.nameOf(winners.first), won]);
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
            Text('Bankroll ${game.stack}', style: const TextStyle(color: mist)),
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
                      child: Text('Bankroll ${game.stack}',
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
    final button = spot + (seat == hero ? at.heroButtonAt : at.buttonAt);
    final showing = !s.folded && (h.runningOut || h.showdown);
    return [
      if (seat != hero && !s.folded)
        Positioned(
          left: spot.dx - at.card - 4,
          top: spot.dy - at.pod.height / 2 - (at.card * 60 / 44).round(),
          child: Row(
            children: [
              for (final card in s.hole)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 2),
                  child: PlayingCard(showing ? card : null, width: at.card),
                ),
            ],
          ),
        ),
      if (seat != hero)
        Positioned(
          left: spot.dx - at.pod.width / 2,
          top: spot.dy - at.pod.height / 2,
          child: _Pod(game: game, hand: h, seat: seat, size: at.pod),
        ),
      if (s.streetBet > 0 && !h.finished)
        Positioned.fill(
          key: ValueKey((h, h.street, 'bet', seat)),
          child: IgnorePointer(
              child: BetSlide(
                  amount: s.streetBet,
                  from: spot,
                  to: at.bets[seat],
                  tall: at.tall,
                  speed: game.rate)),
        ),
      if (h.button == seat)
        Positioned(
          left: button.dx - at.button / 2,
          top: button.dy - at.button / 2,
          child: Container(
            width: at.button,
            height: at.button,
            alignment: Alignment.center,
            decoration:
                const BoxDecoration(color: foam, shape: BoxShape.circle),
            child: Text('D',
                style: TextStyle(
                    color: ink,
                    fontSize: at.button * 22 / 38,
                    fontWeight: FontWeight.w700,
                    height: 1)),
          ),
        ),
    ];
  }

  List<Widget> _hero(HoldemHand h, TableLayout at) {
    final spot = at.seats[hero];
    return [
      Positioned(
        left: spot.dx - at.heroCard - 6,
        top: spot.dy - at.pod.height / 2 - (at.heroCard * 94 / 66).round(),
        child: Row(
          children: [
            for (final card in h.seats[hero].hole)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 3),
                child: PlayingCard(card,
                    width: at.heroCard, dim: h.seats[hero].folded),
              ),
          ],
        ),
      ),
      Positioned(
        left: spot.dx - at.pod.width / 2,
        top: spot.dy - at.pod.height / 2,
        child: _Pod(game: game, hand: h, seat: hero, size: at.pod),
      ),
    ];
  }

  Widget _bottom(BuildContext context, HoldemHand? h, TableLayout at) =>
      at.stacked ? _bottomColumn(context, h) : _bottomRow(context, h);

  Widget _bottomRow(BuildContext context, HoldemHand? h) => Row(
        children: [
          SizedBox(
            width: 626,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(28, 34, 16, 10),
              child: _verdict(context, h),
            ),
          ),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 34, 24, 14),
              child: _controls(h),
            ),
          ),
        ],
      );

  /// The grade above the controls.
  Widget _bottomColumn(BuildContext context, HoldemHand? h) => Stack(
        children: [
          Positioned.fill(
            // The sizes make room once the hand is over.
            bottom: h?.finished ?? false ? 142 : 180,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
              child: _verdict(context, h),
            ),
          ),
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            height: 180,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(4, 0, 12, 12),
              child: _controls(h, stacked: true),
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
                  icon: Icon(Icons.add,
                      size: 20,
                      semanticLabel:
                          'Re-buy, ${caption(t('Up to {}', [game.fullBuyIn]), game.rebuyQueued)}'),
                )
              : const SizedBox(),
    );
  }

  Widget _verdict(BuildContext context, HoldemHand? h) {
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
    child: _feedback(context, h),
  );
  }

  Widget _feedback(BuildContext context, HoldemHand? h) {
    const nothing = SizedBox(key: ValueKey('nothing'));
    if (h == null) return nothing;
    if (_showGrading) {
      return Text(t('Grading'),
          key: const ValueKey('grading'), style: const TextStyle(color: mist));
    }
    if (game.decisions.isEmpty) return nothing;
    // After a fold the hand can be over before its grade has been read.
    if (h.finished && !(game.gradeLive && game.reading)) {
      return _HandGrades(
        key: ObjectKey(h),
        decisions: game.decisions,
        onOpen: (i) => openReview(context, game,
            hand: game.history.firstOrNull, decision: i),
      );
    }
    if (!game.gradeLive) return nothing;
    final d = game.decisions.last;
    return Column(
      key: ObjectKey(d),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text.rich(
          TextSpan(children: [
            TextSpan(
                text: gradeName(d.grade),
                style: TextStyle(fontSize: 24, color: gradeColor(d.grade))),
            TextSpan(
                text: d.grade == Grade.good
                    ? '   ${actionText(d.chosen)}'
                    : '   ${t('{}. Better: {}', [
                            actionText(d.chosen),
                            actionText(d.best)
                          ])}'),
          ]),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
              fontSize: 16, height: 1.2, fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 4),
        Expanded(
          child: Text(reasonText(d.reason),
              maxLines: 5,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 13.5, height: 1.3)),
        ),
      ],
    );
  }

  /// Always there, so nothing jumps around. It fades when there is no choice.
  Widget _controls(HoldemHand? h, {bool stacked = false}) {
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
          top: stacked ? -20 : -24,
          child: Thinking(seat == null ? null : game.nameOf(seat)),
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
  const _Pod(
      {required this.game,
      required this.hand,
      required this.seat,
      required this.size});

  final Game game;
  final HoldemHand hand;
  final int seat;
  final Size size;

  @override
  Widget build(BuildContext context) {
    final s = hand.seats[seat];
    final acting = hand.toAct == seat;
    final won = hand.finished && s.won > 0;
    final type = game.useTypes ? game.types[seat] : null;
    final stack = seat == hero ? game.heroStack : s.stack;
    // Too narrow for the type, which has a chip there instead.
    final narrow = size.width < 150;
    return Container(
      width: size.width,
      height: size.height,
      padding: EdgeInsets.symmetric(horizontal: narrow ? 8 : 12),
      decoration: BoxDecoration(
        color: won ? foam : raised,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
            color: acting ? foam : (won ? foam : line),
            width: acting ? 2 : 1),
      ),
      child: DefaultTextStyle.merge(
        style: TextStyle(
            color: won
                ? ink
                : s.folded
                    ? mist
                    : foam,
            height: 1.25),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Row(
              children: [
                Expanded(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.baseline,
                    textBaseline: TextBaseline.alphabetic,
                    children: [
                      Flexible(
                        child: Text(game.nameOf(seat),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                                fontWeight: FontWeight.w700)),
                      ),
                      if (type != null && !narrow)
                        Text('  ${typeName(type)} ',
                            style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: won
                                    ? Color.lerp(typeColor(type), ink, .45)
                                    : typeColor(type))),
                    ],
                  ),
                ),
                Text(positionName(hand.positionOf(seat)),
                    style: const TextStyle(fontSize: 12)),
              ],
            ),
            Row(
              children: [
                Expanded(
                  child: Text(s.allIn && !hand.finished ? 'All in' : '$stack',
                      style: const TextStyle(fontSize: 16)),
                ),
                Text(_status(s), style: const TextStyle(fontSize: 13)),
              ],
            ),
          ],
        ),
      ),
    );
  }

  String _status(SeatState s) {
    if (hand.finished && s.net != 0) {
      return s.folded ? '${t('Folded')} ${signed(s.net)}' : signed(s.net);
    }
    if (s.folded) return t('Folded');
    for (final e in hand.events.reversed) {
      if (e.street != hand.street) break;
      if (e.seat != seat) continue;
      return switch (e.kind) {
        EventKind.blind => '',
        EventKind.fold => t('Folded'),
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

/// A player's bet on this street. Whatever they add slides in from their seat.
class BetSlide extends StatefulWidget {
  const BetSlide(
      {super.key,
      required this.amount,
      required this.from,
      required this.to,
      this.tall = false,
      required this.speed});

  final int amount;
  final Offset from;
  final Offset to;

  /// A portrait table has room for one chip and the amount.
  final bool tall;
  final double speed;

  @override
  State<BetSlide> createState() => _BetSlideState();
}

/// The most a bet takes up on a portrait table.
const betWidth = 56.0;

class _BetSlideState extends State<BetSlide> {
  /// Already in front of them before the last action.
  int _before = 0;

  @override
  void didUpdateWidget(BetSlide old) {
    super.didUpdateWidget(old);
    if (widget.amount != old.amount) _before = old.amount;
  }

  @override
  Widget build(BuildContext context) {
    final still = MediaQuery.disableAnimationsOf(context);
    return TweenAnimationBuilder<double>(
      key: ValueKey(widget.amount),
      tween: Tween(begin: still ? 1 : 0, end: 1),
      duration: const Duration(milliseconds: 750) * (1 / widget.speed),
      curve: Curves.easeInOutCubic,
      builder: (_, t, __) => Stack(
        children: [
          if (t == 1)
            _pile(widget.to, widget.amount)
          else ...[
            if (_before > 0) _pile(widget.to, _before),
            _pile(Offset.lerp(widget.from, widget.to, t)!,
                widget.amount - _before),
          ],
        ],
      ),
    );
  }

  Widget _pile(Offset at, int amount) => Positioned.fromRect(
        rect: Rect.fromCenter(
            center: at, width: widget.tall ? betWidth : 220, height: 48),
        child: Center(
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: ChipPiles(amount, single: widget.tall),
          ),
        ),
      );
}

/// A few chips from behind a player into their stack.
class RefillSlide extends StatelessWidget {
  const RefillSlide(
      {super.key,
      required this.amount,
      required this.to,
      required this.middle,
      required this.speed});

  final int amount;
  final Offset to;

  /// Of the table.
  final Offset middle;
  final double speed;

  static const _size = 20.0;
  static const _most = 5;

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.disableAnimationsOf(context)) return const SizedBox();
    final chips = chipsFor(amount).take(_most).toList();
    final from = to + Offset.fromDirection((to - middle).direction, 110);
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: const Duration(milliseconds: 800) * (1 / speed),
      builder: (_, t, __) => Stack(
        children: [
          if (t < 1)
            for (final (i, value) in chips.indexed) _chip(value, i, t, from),
        ],
      ),
    );
  }

  Widget _chip(int value, int i, double t, Offset from) {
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
  Widget build(BuildContext context) => ListView(
        children: [
          for (var i = 0; i < decisions.length; i++)
            InkWell(
              onTap: () => onOpen(i),
              borderRadius: BorderRadius.circular(6),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 2, horizontal: 6),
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
      );
}
