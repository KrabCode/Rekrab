import 'dart:math';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../engine/holdem.dart';
import '../game/game.dart';
import 'theme.dart';

const _openSizes = <num>[2.5, 3, 4, 5];

class ActionButton extends StatelessWidget {
  const ActionButton(this.label, {super.key, required this.onPressed});

  final String label;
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
              side: const BorderSide(color: line),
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
  });

  final HoldemHand hand;
  final ValueChanged<PlayerAction> onAction;

  /// The raise to start from when first in, in big blinds.
  final double openSize;
  final ValueChanged<double> onOpenSize;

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
  late final bool _firstIn =
      _unraised && !_hand.events.any((e) => e.kind == EventKind.call);
  late int _to = _firstIn
      ? (_hand.bigBlind * widget.openSize).round().clamp(_low, _high)
      : _presets.length > 1
          ? _presets[1].$2
          : _low;

  late final List<(String, int)> _presets = _buildPresets();

  List<(String, int)> _buildPresets() {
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

  void _set(int to) => setState(() => _to = to.clamp(_low, _high));

  /// One big blind per notch, up for more.
  void _onScroll(PointerSignalEvent event) {
    if (event is! PointerScrollEvent || event.scrollDelta.dy == 0) return;
    GestureBinding.instance.pointerSignalResolver.register(event,
        (_) => _set(_to - event.scrollDelta.dy.sign.toInt() * _hand.bigBlind));
  }

  void _act(PlayerAction action) {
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
  Widget build(BuildContext context) {
    final canRaise = _hand.canRaise(hero);
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.keyR): () {
          if (canRaise) _act(PlayerAction.raise(_to));
        },
      },
      child: Focus(
        autofocus: true,
        child: Listener(
          behavior: HitTestBehavior.opaque,
          onPointerSignal: canRaise ? _onScroll : null,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              if (canRaise) _sizing(),
              const SizedBox(height: 8),
              Row(
                children: [
                  if (_toCall > 0)
                    _button('Fold (F)', const PlayerAction.fold()),
                  _button(_toCall == 0 ? 'Check (C)' : 'Call $_toCall (C)',
                      const PlayerAction.call()),
                  if (canRaise)
                    _button(
                        _to == _high
                            ? 'All in $_to (R)'
                            : _hand.currentBet == 0
                                ? 'Bet $_to (R)'
                                : 'Raise to $_to (R)',
                        PlayerAction.raise(_to)),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _button(String label, PlayerAction action) =>
      Expanded(child: ActionButton(label, onPressed: () => _act(action)));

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
