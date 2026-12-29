import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../game/game.dart';

/// Someone's name. Click it to type another one.
class NameField extends StatefulWidget {
  const NameField(this.game, this.seat, {this.align = TextAlign.start, super.key});

  final Game game;
  final int seat;

  final TextAlign align;

  @override
  State<NameField> createState() => _NameFieldState();
}

class _NameFieldState extends State<NameField> {
  final _text = TextEditingController();
  bool _editing = false;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  void _edit() {
    final name = widget.game.nameOf(widget.seat);
    _text.value = TextEditingValue(
        text: name,
        selection: TextSelection(baseOffset: 0, extentOffset: name.length));
    setState(() => _editing = true);
  }

  void _save() {
    if (!_editing) return;
    setState(() => _editing = false);
    widget.game.setName(widget.seat, _text.text);
  }

  KeyEventResult _onKey(FocusNode _, KeyEvent event) {
    if (event.logicalKey == LogicalKeyboardKey.escape) {
      setState(() => _editing = false);
      return KeyEventResult.handled;
    }
    final held = HardwareKeyboard.instance;
    final types = (event.character?.codeUnitAt(0) ?? 0) >= 32 &&
        !held.isControlPressed &&
        !held.isAltPressed;
    // Typing a letter must not also zoom or switch to full screen.
    return types ? KeyEventResult.skipRemainingHandlers : KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.titleMedium;
    if (_editing) {
      return Focus(
        canRequestFocus: false,
        skipTraversal: true,
        onKeyEvent: _onKey,
        onFocusChange: (focused) {
          if (!focused) _save();
        },
        child: Padding(
          padding: EdgeInsets.only(
              right: widget.align == TextAlign.start ? 16 : 0),
          child: TextField(
            controller: _text,
            autofocus: true,
            style: style,
            textAlign: widget.align,
            decoration: const InputDecoration.collapsed(hintText: null),
            inputFormatters: [LengthLimitingTextInputFormatter(maxNameLength)],
            onSubmitted: (_) => _save(),
          ),
        ),
      );
    }
    return Align(
      alignment: switch (widget.align) {
        TextAlign.end => Alignment.centerRight,
        TextAlign.center => Alignment.center,
        _ => Alignment.centerLeft,
      },
      child: InkWell(
        borderRadius: BorderRadius.circular(4),
        onTap: _edit,
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(widget.game.nameOf(widget.seat),
              maxLines: 1, style: style),
        ),
      ),
    );
  }
}
