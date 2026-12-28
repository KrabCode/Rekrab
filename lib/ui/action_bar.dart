import 'dart:math';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../engine/holdem.dart';
import '../game/game.dart';
import 'theme.dart';

const _openSizes = <num>[2.5, 3, 4, 5];

class ActionButton extends StatelessWidget {
  const ActionButton(this.label,
      {super.key, required this.onPressed, this.chosen = false});

  final String label;
  final bool chosen;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(left: 8),
        child: SizedBox(
          height: 50,
          child: FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: raised,
              foregroundColor: foam,
              side: BorderSide(color: chosen ? foam : line),
              padding: EdgeInsets.zero,
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8)),
            ),
            onPressed: onPressed,
            child: Text(label, maxLines: 1),
          ),
        ),
      );
}

class ActionBar extends StatefulWidget {
  const ActionBar({
    super.key,
    required this.hand,
    required this.onAction,
    required this.openSize,
    required this.onOpenSize,
    this.waiting = false,
    this.queued,
    this.onCancel,
  });

  final HoldemHand hand;
  final ValueChanged<PlayerAction> onAction;

  /// The raise to start from when first in, in big blinds.
  final double openSize;
  final ValueChanged<double> onOpenSize;

  /// Someone else is still to act. Actions are queued until it is our turn.
  final bool waiting;
  final PlayerAction? queued;
  final VoidCallback? onCancel;

  @override
  State<ActionBar> createState() => _ActionBarState();
}

class _ActionBarState extends State<ActionBar> {
  late final HoldemHand _hand = widget.hand;
  late final int _low = _hand.minRaiseTo(hero);
  late final int _high = _hand.maxRaiseTo(hero);
  late final int _toCall = _hand.toCall(hero);
  late final bool _unraised =
      _hand.street == Street.preflop && _hand.currentBet == _hand.bigBlind;

  /// Null until a size is picked. The start size, limpers and the pot can
  /// change while waiting.
  int? _picked;

  bool get _firstIn =>
      _unraised && !_hand.events.any((e) => e.kind == EventKind.call);
  int get _to => _picked ?? _startSize;
  int get _startSize => _firstIn
      ? (_hand.bigBlind * widget.openSize).round().clamp(_low, _high)
      : _presets.length > 1
          ? _presets[1].$2
          : _low;

  List<(String, int)> get _presets {
    final bb = _hand.bigBlind;
    int pot(double f) =>
        _hand.currentBet + ((_hand.pot + _toCall) * f).round();
    final options = _unraised
        ? [
            for (final size in _openSizes)
              ('$size BB', (bb * size).round()),
          ]
        : [
            ('⅓ pot', pot(1 / 3)),
            ('½ pot', pot(.5)),
            ('¾ pot', pot(.75)),
            ('Pot', pot(1)),
          ];
    return [
      for (final (label, to) in options)
        if (to >= _low && to < _high) (label, to),
      ('All in', _high),
    ];
  }

  /// A queued raise was for the old size, so it is dropped.
  void _set(int to) {
    setState(() => _picked = to.clamp(_low, _high));
    if (widget.queued?.move == Move.raise) widget.onCancel?.call();
  }

  /// One big blind per notch, up for more.
  void _onScroll(PointerSignalEvent event) {
    if (event is! PointerScrollEvent || event.scrollDelta.dy == 0) return;
    GestureBinding.instance.pointerSignalResolver.register(event,
        (_) => _set(_to - event.scrollDelta.dy.sign.toInt() * _hand.bigBlind));
  }

  void _act(PlayerAction action) {
    if (action.move == Move.raise) _picked = action.to;
    if (action.move == Move.raise && _firstIn && action.to < _high) {
      // Chips are rounded, so a button's own size is more exact.
      final bb = _hand.bigBlind;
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
        event.logicalKey != LogicalKeyboardKey.keyR ||
        !(ModalRoute.of(context)?.isCurrent ?? true) ||
        !_hand.canRaise(hero)) {
      return false;
    }
    _act(PlayerAction.raise(_to));
    return true;
  }

  @override
  Widget build(BuildContext context) {
    final canRaise = _hand.canRaise(hero);
    return Listener(
      behavior: HitTestBehavior.opaque,
      onPointerSignal: canRaise ? _onScroll : null,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.end,
        children: [
          if (canRaise) _dim(_sizing(), widget.waiting),
          const SizedBox(height: 8),
          Row(
            children: [
              if (_toCall > 0) _button('Fold', 'F', const PlayerAction.fold()),
              _button(_toCall == 0 ? 'Check' : 'Call $_toCall', 'C',
                  const PlayerAction.call()),
              if (canRaise)
                _button(
                    _to == _high
                        ? 'All in $_to'
                        : _hand.currentBet == 0
                            ? 'Bet $_to'
                            : 'Raise to $_to',
                    'R',
                    PlayerAction.raise(_to)),
            ],
          ),
        ],
      ),
    );
  }

  Widget _dim(Widget child, bool dim) => AnimatedOpacity(
        opacity: dim ? .6 : 1,
        duration: const Duration(milliseconds: 150),
        child: child,
      );

  Widget _button(String label, String key, PlayerAction action) {
    final chosen = widget.queued?.move == action.move;
    return Expanded(
      child: _dim(
          ActionButton('$label (${chosen ? 'undo' : key})',
              chosen: chosen, onPressed: () => _act(action)),
          widget.waiting && !chosen),
    );
  }

  /// The amount rides above the thumb.
  Widget _slider(int range) {
    // Squared, so small raises get most of the slider's travel.
    final value = sqrt((_to - _low) / range).clamp(0.0, 1.0);
    const inset = 24.0, width = 80.0;
    return LayoutBuilder(
      builder: (_, box) => Stack(
        clipBehavior: Clip.none,
        children: [
          Slider(
            value: value,
            onChanged: (v) => _set(_low + (v * v * range).round()),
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

  Widget _sizing() {
    final bb = _hand.bigBlind;
    final range = max(1, _high - _low);
    return Row(
      children: [
        for (final (label, to) in _presets)
          TextButton(
            style: TextButton.styleFrom(
              minimumSize: const Size(48, 36),
              padding: const EdgeInsets.symmetric(horizontal: 9),
              foregroundColor: _to == to ? foam : mist,
            ),
            onPressed: () => _set(to),
            child: Text(label),
          ),
        Expanded(child: _slider(range)),
        IconButton(
            tooltip: 'One big blind less',
            onPressed: () => _set(_to - bb),
            icon: const Icon(Icons.remove)),
        IconButton(
            tooltip: 'One big blind more',
            onPressed: () => _set(_to + bb),
            icon: const Icon(Icons.add)),
      ],
    );
  }
}
