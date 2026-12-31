import 'dart:math';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../engine/holdem.dart';
import '../game/game.dart';
import '../game/keybinds.dart';
import '../l10n.dart';
import 'canvas.dart';
import 'theme.dart';

const _openSizes = <num>[2.5, 3, 4, 5];
const _potSizes = [('⅓ pot', 1 / 3), ('½ pot', .5), ('¾ pot', .75), ('Pot', 1.0)];

/// How far apart round sizes are around [to]. Single chips only matter in the
/// smallest pots.
int _stepAt(int to, int bigBlind) {
  final least = bigBlind >= 20 ? 10 : (bigBlind >= 5 ? 5 : 1);
  return max(
      least,
      switch (to) {
        < 20 => 1,
        < 100 => 5,
        < 200 => 10,
        < 500 => 25,
        _ => 50,
      });
}

class ActionButton extends StatelessWidget {
  const ActionButton(this.label,
      {super.key, this.onPressed, this.chosen = false});

  final String label;
  final bool chosen;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(left: 8),
        child: SizedBox(
          height: 50,
          child: FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: raised,
              foregroundColor: foam,
              disabledBackgroundColor: raised,
              disabledForegroundColor: foam,
              side: BorderSide(color: chosen ? foam : line),
              padding: EdgeInsets.zero,
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8)),
            ),
            onPressed: onPressed,
            child: FittedBox(
                fit: BoxFit.scaleDown, child: Text(label, maxLines: 1)),
          ),
        ),
      );
}

class ActionBar extends StatefulWidget {
  const ActionBar({
    super.key,
    required this.hand,
    required this.keys,
    required this.onAction,
    required this.openSize,
    required this.onOpenSize,
    this.betSize = .5,
    this.onBetSize,
    this.enabled = true,
    this.waiting = false,
    this.queued,
    this.onCancel,
    this.stacked = false,
    this.sized = true,
  });

  final HoldemHand hand;
  final Keybinds keys;
  final ValueChanged<PlayerAction> onAction;

  /// The raise to start from when first in, in big blinds.
  final double openSize;
  final ValueChanged<double> onOpenSize;

  /// Any other bet or raise to start from, as a part of the pot.
  final double betSize;
  final ValueChanged<double>? onBetSize;

  /// Otherwise the last options stay up, faded, until there is a new choice.
  final bool enabled;

  /// Someone else is still to act. Actions are queued until it is our turn.
  final bool waiting;
  final PlayerAction? queued;
  final VoidCallback? onCancel;

  /// The slider under the sizes instead of next to them.
  final bool stacked;

  /// Whether to show the sizes, or leave their place empty.
  final bool sized;

  @override
  State<ActionBar> createState() => _ActionBarState();
}

/// What the hero can do right now.
class _Options {
  _Options(HoldemHand hand, double openSize, double betSize)
      : spot = (hand, hand.street, hand.currentBet),
        low = hand.minRaiseTo(hero),
        high = hand.maxRaiseTo(hero),
        toCall = hand.toCall(hero),
        canRaise = hand.canRaise(hero),
        bigBlind = hand.bigBlind,
        currentBet = hand.currentBet,
        pot = hand.pot + hand.toCall(hero),
        opening = hand.currentBet == 0 {
    unraised = hand.street == Street.preflop &&
        hand.currentBet == hand.bigBlind;
    firstIn = unraised && !hand.events.any((e) => e.kind == EventKind.call);
    presets = unraised
        ? [
            for (final size in _openSizes)
              ('$size BB', (bigBlind * size).round()),
          ]
        : [for (final (label, part) in _potSizes) (label, ofPot(part))];
    final size = firstIn
        ? (bigBlind * openSize).round()
        : unraised
            ? bigBlind * 3
            : ofPot(betSize);
    start = size.clamp(low, max(low, high));
  }

  int ofPot(double part) => currentBet + (pot * part).round();

  bool fits(int to) => to >= low && to < high;

  /// A picked size lasts until this changes. Calls and folds leave it alone.
  final (HoldemHand, Street, int) spot;
  final int low;
  final int high;
  final int toCall;
  final bool canRaise;
  final int bigBlind;
  final int currentBet;

  /// Once the hero has called.
  final int pot;
  final bool opening;
  late final bool unraised;
  late final bool firstIn;
  late final List<(String, int)> presets;

  /// The size to begin with.
  late final int start;
}

class _ActionBarState extends State<ActionBar> {
  late _Options _now =
      _Options(widget.hand, widget.openSize, widget.betSize);
  int? _picked;
  int get _to => _picked ?? _now.start;

  @override
  void didUpdateWidget(ActionBar old) {
    super.didUpdateWidget(old);
    if (!widget.enabled) return;
    final spot = _now.spot;
    _now = _Options(widget.hand, widget.openSize, widget.betSize);
    if (_now.spot != spot) _picked = null;
  }

  /// A queued raise was for the old size, so it is dropped.
  void _set(int to) {
    setState(() => _picked = to.clamp(_now.low, _now.high));
    if (widget.queued?.move == Move.raise) widget.onCancel?.call();
  }

  /// To the next round size, up for more.
  void _onScroll(PointerSignalEvent event) {
    if (event is! PointerScrollEvent || event.scrollDelta.dy == 0) return;
    GestureBinding.instance.pointerSignalResolver.register(event,
        (_) => _set(_next(event.scrollDelta.dy < 0)));
  }

  int _next(bool more) {
    final from = more ? _to : _to - 1;
    final step = _stepAt(from, _now.bigBlind);
    return (from ~/ step + (more ? 1 : 0)) * step;
  }

  /// The slider only stops at round sizes and at both ends.
  void _slide(double value) {
    final to = _now.low + (value * value * (_now.high - _now.low)).round();
    if (to <= _now.low || to >= _now.high) return _set(to);
    final step = _stepAt(to, _now.bigBlind);
    _set((to / step).round() * step);
  }

  void _act(PlayerAction action) {
    if (action.move == Move.raise) {
      if (_picked != null && !_now.unraised && action.to < _now.high) {
        // Chips are rounded here too.
        widget.onBetSize?.call(_potSizes
                .where((size) => _now.ofPot(size.$2) == action.to)
                .firstOrNull
                ?.$2 ??
            (action.to - _now.currentBet) / _now.pot);
      }
      _picked = action.to;
    }
    if (action.move == Move.raise && _now.firstIn && action.to < _now.high) {
      // Chips are rounded, so a button's own size is more exact.
      final bb = _now.bigBlind;
      widget.onOpenSize(_openSizes
              .where((size) => (bb * size).round() == action.to)
              .firstOrNull
              ?.toDouble() ??
          action.to / bb);
    }
    widget.onAction(action);
  }

  @override
  void initState() {
    super.initState();
    HardwareKeyboard.instance.addHandler(_onKey);
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_onKey);
    super.dispose();
  }

  /// The table has the focus, and only the bar knows the size.
  bool _onKey(KeyEvent event) {
    if (event is! KeyDownEvent ||
        widget.keys.of(event) != KeyAction.raise ||
        !(ModalRoute.of(context)?.isCurrent ?? true) ||
        !widget.enabled ||
        !_now.canRaise) {
      return false;
    }
    _act(PlayerAction.raise(_to));
    return true;
  }

  @override
  Widget build(BuildContext context) {
    final toCall = _now.toCall;
    return IgnorePointer(
      ignoring: !widget.enabled,
      child: Listener(
        behavior: HitTestBehavior.opaque,
        onPointerSignal: _now.canRaise ? _onScroll : null,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            Visibility.maintain(
              visible: widget.sized,
              child: _dim(
                  IgnorePointer(ignoring: !_now.canRaise, child: _sizing()),
                  usable: _now.canRaise),
            ),
            // The amount above the slider needs the room more.
            if (widget.stacked) const SizedBox(height: 8),
            Row(
              children: [
                _button(
                    widget.enabled && widget.waiting && toCall == 0
                        ? 'Check/Fold'
                        : 'Fold',
                    KeyAction.fold,
                    const PlayerAction.fold(),
                    usable: toCall > 0 || widget.waiting),
                _button(toCall == 0 ? 'Check' : 'Call $toCall', KeyAction.call,
                    const PlayerAction.call()),
                _button(
                    _to == _now.high
                        ? 'All in $_to'
                        : _now.opening
                            ? 'Bet $_to'
                            : t('Raise to {}', [_to]),
                    KeyAction.raise,
                    PlayerAction.raise(_to),
                    usable: _now.canRaise),
              ],
            ),
          ],
        ),
      ),
    );
  }

  /// Everything keeps its place, and only fades when it cannot be used.
  Widget _dim(Widget child, {bool usable = true, bool chosen = false}) =>
      AnimatedOpacity(
        opacity: !widget.enabled || !usable
            ? .3
            : widget.waiting && !chosen
                ? .6
                : 1,
        duration: const Duration(milliseconds: 250),
        child: child,
      );

  Widget _button(String label, KeyAction key, PlayerAction action,
      {bool usable = true}) {
    final chosen = widget.enabled && widget.queued?.move == action.move;
    return Expanded(
      child: _dim(
          ActionButton(
              chosen
                  ? '$label (${t('undo')})'
                  : onPhone
                      ? label
                      : '$label (${widget.keys.label(key)})',
              chosen: chosen, onPressed: usable ? () => _act(action) : null),
          usable: usable,
          chosen: chosen),
    );
  }

  /// The amount rides above the thumb.
  Widget _slider(int range) {
    // Squared, so small raises get most of the slider's travel.
    final value = sqrt((_to - _now.low) / range).clamp(0.0, 1.0);
    const inset = 24.0, width = 80.0;
    return LayoutBuilder(
      builder: (_, box) => Stack(
        clipBehavior: Clip.none,
        children: [
          Slider(
            value: value,
            onChanged: _slide,
          ),
          Positioned(
            top: -8,
            left: inset + value * (box.maxWidth - inset * 2) - width / 2,
            width: width,
            child: IgnorePointer(
              child: ExcludeSemantics(
                child: Text('$_to',
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                        height: 1.2, fontWeight: FontWeight.w700)),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _preset(String label, int to, bool fits) => TextButton(
        style: TextButton.styleFrom(
          minimumSize: const Size(48, 40),
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          padding: const EdgeInsets.symmetric(horizontal: 9),
          foregroundColor: _to == to ? foam : mist,
        ),
        onPressed: fits ? () => _set(to) : null,
        child: Text(label),
      );

  Widget _sizing() {
    final bb = _now.bigBlind;
    final range = max(1, _now.high - _now.low);
    final presets = [
      for (final (label, to) in _now.presets) _preset(label, to, _now.fits(to)),
      _preset('All in', _now.high, true),
    ];
    final slider = Row(
      children: [
        if (!widget.stacked)
          SizedBox(
            // Fits both sets of labels, so the slider stays where it is.
            width: 256,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Row(children: presets),
            ),
          ),
        Expanded(child: _slider(range)),
        IconButton(
            onPressed: () => _set(_to - bb),
            icon: Icon(Icons.remove,
                semanticLabel: t('One big blind less'))),
        IconButton(
            onPressed: () => _set(_to + bb),
            icon: Icon(Icons.add, semanticLabel: t('One big blind more'))),
      ],
    );
    if (!widget.stacked) return slider;
    return Column(
      children: [
        Row(children: [for (final p in presets) Expanded(child: p)]),
        const SizedBox(height: 4),
        slider,
      ],
    );
  }
}
