import 'dart:math';

import 'package:flutter/material.dart';

import '../bots/coach.dart';
import '../engine/holdem.dart';
import '../game/game.dart';
import '../game/hand_record.dart';
import '../l10n.dart';
import 'back_link.dart';
import 'canvas.dart';
import 'hand_log.dart';
import 'mini_table.dart';
import 'playing_card.dart';
import 'theme.dart';

String streetName(Street street) => switch (street) {
      Street.preflop => 'Preflop',
      Street.flop => 'Flop',
      Street.turn => 'Turn',
      Street.river => 'River',
    };

/// Shows [hands], or the whole history. Opens on [hand], or on the latest one, scrolled to [decision] when given.
void openReview(BuildContext context, Game game,
    {List<HandRecord>? hands, HandRecord? hand, int decision = 0}) {
  // Hands dealt meanwhile must not shift the list being read.
  final shown = hands ?? List.of(game.history);
  Navigator.push(
      context,
      MaterialPageRoute<void>(
          builder: (_) =>
              ReviewScreen(
                  game: game, hands: shown, hand: hand, decision: decision)));
}

class ReviewScreen extends StatefulWidget {
  const ReviewScreen(
      {super.key,
      required this.game,
      required this.hands,
      this.hand,
      this.decision = 0});

  final Game game;
  final List<HandRecord> hands;
  final HandRecord? hand;
  final int decision;

  @override
  State<ReviewScreen> createState() => _ReviewScreenState();
}

class _ReviewScreenState extends State<ReviewScreen> {
  bool _mistakesOnly = false;
  bool _bigOnly = false;
  late HandRecord? _selected = widget.hand ?? widget.hands.firstOrNull;
  final _target = GlobalKey();

  /// On a portrait screen, the list and the hand take turns.
  late bool _open = widget.hand != null;

  List<HandRecord> get _shown => [
        for (final h in widget.hands)
          if (switch ((_mistakesOnly, _bigOnly)) {
            (true, true) => h.hasCostlyMistake,
            (true, false) => h.hasMistake,
            (false, true) => h.isBig,
            _ => true,
          })
            h
      ];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final target = _target.currentContext;
      if (widget.decision > 0 && target != null) {
        Scrollable.ensureVisible(target);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final hands = _shown;
    return Scaffold(
      body: ScaledCanvas(
        builder: (context, shape, _) => shape == CanvasShape.tall
            ? _tall(hands)
            : Column(
          children: [
            Container(
              color: panel,
              height: 92,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Row(
                children: [
                  BackLink(),
                  const SizedBox(width: 24),
                  Expanded(child: _Summary(widget.hands)),
                ],
              ),
            ),
            Expanded(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SizedBox(width: 290, child: _list(hands)),
                  Expanded(
                    child: _selected == null
                        ? Center(child: Text(t('No hand selected')))
                        : _HandReview(widget.game, _selected!,
                            target: _selected == widget.hands.firstOrNull
                                ? widget.decision
                                : -1,
                            targetKey: _target),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _tall(List<HandRecord> hands) {
    final selected = _open ? _selected : null;
    // Opened on one hand, there is no list to go back to.
    final toList = selected != null && widget.hand == null;
    void back() => setState(() => _open = false);
    return PopScope(
      canPop: !toList,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) back();
      },
      child: Column(
        children: [
          Container(
            color: panel,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            child: Row(
              children: [
                BackLink(onPressed: toList ? back : null),
                const SizedBox(width: 16),
                Expanded(
                  child: selected == null
                      ? _Summary(widget.hands)
                      : Text(t('Hand {}', [selected.number]),
                          style: Theme.of(context).textTheme.titleMedium),
                ),
              ],
            ),
          ),
          Expanded(
            child: selected == null
                ? _list(hands)
                : _HandReview(widget.game, selected,
                    tall: true,
                    target: selected == widget.hands.firstOrNull ||
                            widget.hand != null
                        ? widget.decision
                        : -1,
                    targetKey: _target),
          ),
        ],
      ),
    );
  }

  Widget _list(List<HandRecord> hands) => Column(
        children: [
          const SizedBox(height: 12),
          _filter(t('Mistakes only'), _mistakesOnly, (v) => _mistakesOnly = v),
          _filter(t('Big hands only'), _bigOnly, (v) => _bigOnly = v),
          const SizedBox(height: 4),
          Expanded(
            child: hands.isEmpty
                ? Center(child: Text(t(_mistakesOnly ? 'No mistakes' : 'No hands')))
                : ListView.builder(
                    itemCount: hands.length,
                    itemExtent: 58,
                    itemBuilder: (_, i) => _row(hands[i]),
                  ),
          ),
        ],
      );

  Widget _filter(String label, bool value, ValueChanged<bool> set) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: SizedBox(
          height: 36,
          child: Row(
            children: [
              Expanded(child: Text(label)),
              Transform.scale(
                scale: .75,
                child: Switch(
                  value: value,
                  onChanged: (v) => setState(() {
                    set(v);
                    if (!_shown.contains(_selected)) {
                      _selected = _shown.firstOrNull;
                    }
                  }),
                ),
              ),
            ],
          ),
        ),
      );

  Widget _row(HandRecord hand) {
    final worst = hand.worst;
    return Material(
      color: hand == _selected ? raised : Colors.transparent,
      child: InkWell(
        onTap: () => setState(() {
          _selected = hand;
          _open = true;
        }),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Row(
            children: [
              CardRow(hand.hole, width: 30),
              const SizedBox(width: 8),
              SizedBox(width: 42, child: Text(hand.position)),
              Expanded(
                child: Text(worst == null ? t('No decision') : gradeName(worst),
                    style: TextStyle(
                        color: worst == null ? mist : gradeColor(worst))),
              ),
              Text(signed(hand.net),
                  style: TextStyle(color: netColor(hand.net))),
            ],
          ),
        ),
      ),
    );
  }
}

class _Summary extends StatelessWidget {
  const _Summary(this.hands);
  final List<HandRecord> hands;

  @override
  Widget build(BuildContext context) {
    final all = [for (final h in hands) ...h.decisions];
    if (all.isEmpty) return Text(t('No decisions yet'));
    int count(Grade g) => all.where((d) => d.grade == g).length;
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 22,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(
                decisionCount(all.length, hands.length),
                style: Theme.of(context).textTheme.titleMedium),
            for (final g in Grade.values)
              Text('${gradeName(g)} ${count(g)}',
                  style: TextStyle(color: gradeColor(g))),
          ],
        ),
        if (_leak(all) case final leak when leak.isNotEmpty) ...[
          const SizedBox(height: 6),
          Text(leak, style: const TextStyle(color: mist)),
        ],
      ],
    );
  }

  /// Names the street with the highest mistake rate, once there is enough data.
  String _leak(List<Decision> all) {
    Street? worst;
    var worstRate = 0.0;
    var bad = 0, seen = 0;
    for (final street in Street.values) {
      final here = all.where((d) => d.street == street);
      final wrong = here.where((d) => d.grade.index >= Grade.mistake.index);
      if (here.length < 10 || wrong.isEmpty) continue;
      final rate = wrong.length / here.length;
      if (rate > worstRate) {
        worst = street;
        worstRate = rate;
        bad = wrong.length;
        seen = here.length;
      }
    }
    return worst == null
        ? ''
        : t('Most mistakes: {}, {} of {}',
            [streetName(worst).toLowerCase(), bad, seen]);
  }
}

class _HandReview extends StatelessWidget {
  const _HandReview(this.game, this.hand,
      {required this.target, required this.targetKey, this.tall = false});

  final Game game;
  final HandRecord hand;
  final int target;
  final Key targetKey;
  final bool tall;

  @override
  Widget build(BuildContext context) {
    final date = hand.date.toIso8601String();
    final played = '${hand.stakes}, ${date.substring(0, 10)} '
        '${date.substring(11, 16)}';
    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: SingleChildScrollView(
            key: ValueKey(hand),
            padding: EdgeInsets.all(tall ? 16 : 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    CardRow(hand.hole, width: tall ? 36 : 48),
                    const SizedBox(width: 16),
                    CardRow(hand.board, width: tall ? 30 : 40),
                    const Spacer(),
                    Text(signed(hand.net),
                        style: TextStyle(
                            fontSize: 28,
                            fontWeight: FontWeight.w700,
                            color: netColor(hand.net))),
                  ],
                ),
                const SizedBox(height: 20),
                if (hand.decisions.isEmpty)
                  Text(t('No decisions')),
                for (var i = 0; i < hand.decisions.length; i++)
                  _DecisionView(game, hand, hand.decisions[i],
                      tall: tall, key: i == target ? targetKey : null),
                if (tall) ...[
                  Text(played),
                  const SizedBox(height: 8),
                  HandLog(game, hand),
                ],
              ],
            ),
          ),
        ),
        if (!tall)
          Container(
          width: 270,
          color: panel,
          child: ListView(
            padding: const EdgeInsets.all(20),
            children: [
              Text(t('Hand {}', [hand.number]),
                  style: Theme.of(context).textTheme.titleMedium),
              Text(played),
              const SizedBox(height: 12),
              HandLog(game, hand),
            ],
          ),
        ),
      ],
    );
  }
}

class _DecisionView extends StatelessWidget {
  const _DecisionView(this.game, this.hand, this.decision,
      {super.key, this.tall = false});

  /// The table under the verdict instead of next to it.
  final bool tall;
  final Game game;
  final HandRecord hand;
  final Decision decision;

  @override
  Widget build(BuildContext context) {
    final d = decision;
    final color = gradeColor(d.grade);
    return Container(
      margin: const EdgeInsets.only(bottom: 24),
      padding: const EdgeInsets.only(left: 16),
      decoration:
          BoxDecoration(border: Border(left: BorderSide(color: color, width: 5))),
      child: Flex(
        direction: tall ? Axis.vertical : Axis.horizontal,
        mainAxisSize: tall ? MainAxisSize.min : MainAxisSize.max,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (tall)
            _verdict(context, color)
          else
            Expanded(child: _verdict(context, color)),
          if (d.table case final table?) ...[
            const SizedBox(width: 16, height: 16),
            MiniTable(game, hand, d, table),
          ],
        ],
      ),
    );
  }

  Widget _verdict(BuildContext context, Color color) {
    final d = decision;
    return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(streetName(d.street),
                  style: Theme.of(context).textTheme.titleMedium),
              const Spacer(),
              if (d.toCall > 0)
                Text(t('{} to call', [d.toCall]),
                    style: const TextStyle(color: mist)),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            d.grade == Grade.good
                ? '${gradeName(d.grade)}: ${actionText(d.chosen)}'
                : '${gradeName(d.grade)}: ${t('{}. Better: {}', [
                        actionText(d.chosen),
                        actionText(d.best)
                      ])}',
            style: TextStyle(
                fontSize: 17, fontWeight: FontWeight.w700, color: color),
          ),
          Text(reasonText(d.reason)),
          if (d.options.isNotEmpty) ...[
            const SizedBox(height: 10),
            Text(t('EV in chips'),
                style: Theme.of(context).textTheme.bodySmall),
            const SizedBox(height: 4),
            for (final o in d.options) _option(o),
          ],
        ],
      );
  }

  static String _chips(double value) => value.abs() < 10
      ? '${value > 0 ? '+' : ''}${value.toStringAsFixed(1)}'
      : signed(value);

  Widget _option(OptionValue o) {
    final biggest =
        decision.options.map((x) => x.value.abs()).reduce(max).clamp(1, 1e9);
    final chosen = o.label == decision.chosen;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        children: [
          SizedBox(
            width: 128,
            child: Text(actionText(o.label),
                style: TextStyle(
                    fontWeight: chosen ? FontWeight.w700 : FontWeight.w400)),
          ),
          SizedBox(
              width: 46,
              child: Text(_chips(o.value), textAlign: TextAlign.right)),
          const SizedBox(width: 12),
          Expanded(
            child: Align(
              alignment: Alignment.centerLeft,
              child: FractionallySizedBox(
                widthFactor: (o.value.abs() / biggest).clamp(.004, 1),
                child: Container(
                  height: 10,
                  decoration: BoxDecoration(
                    color: chosen ? foam : (o.value < 0 ? line : mist),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
