import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../game/game.dart';
import '../game/keybinds.dart';
import '../l10n.dart';
import 'theme.dart';

void openKeys(BuildContext context, Game game) =>
    showDialog<void>(context: context, builder: (_) => KeysDialog(game: game));

const _width = 160.0;

class KeysDialog extends StatefulWidget {
  const KeysDialog({super.key, required this.game});

  final Game game;

  @override
  State<KeysDialog> createState() => _KeysDialogState();
}

class _KeysDialogState extends State<KeysDialog> {
  final _focus = FocusNode();

  /// Waiting for its new key.
  (KeyAction, int)? _changing;

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  void _change((KeyAction, int) slot) {
    _focus.requestFocus();
    setState(() => _changing = _changing == slot ? null : slot);
  }

  KeyEventResult _onKey(FocusNode _, KeyEvent event) {
    if (_changing == null) return KeyEventResult.ignored;
    final (action, slot) = _changing!;
    if (event is KeyDownEvent) {
      if (event.logicalKey == LogicalKeyboardKey.escape) {
        setState(() => _changing = null);
      } else if (KeyBind.of(event) case final bind?) {
        // Keeps waiting when the key is the only one of another action.
        if (widget.game.setKey(action, bind, slot)) {
          setState(() => _changing = null);
        }
      }
    }
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) => Focus(
        focusNode: _focus,
        autofocus: true,
        onKeyEvent: _onKey,
        child: AlertDialog(
          title: Text(t('Keys')),
          scrollable: true,
          content: SizedBox(
            width: 540,
            child: Column(
              children: [
                for (final a in KeyAction.values)
                  if (!kIsWeb || a != KeyAction.fullscreen) ...[
                  _row(t(a.label), [
                    _button(widget.game.keys.label(a), (a, 0)),
                    _button(widget.game.keys.secondLabel(a), (a, 1)),
                  ]),
                  // Fixed, but good to know about.
                  if (a == KeyAction.zoomOut)
                    Opacity(
                      opacity: .4,
                      child: _row(t('Zoom'), [
                        _button('Ctrl+${t('Scroll')}', null),
                        const SizedBox(width: _width),
                      ]),
                    ),
                ],
              ],
            ),
          ),
          actions: [
            TextButton(
                onPressed: () {
                  widget.game.resetKeys();
                  setState(() => _changing = null);
                },
                child: Text(t('Reset'))),
            FilledButton(
                onPressed: () => Navigator.pop(context),
                child: Text(t('Done'))),
          ],
        ),
      );

  Widget _row(String label, List<Widget> keys) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(
          children: [
            Expanded(child: Text(label)),
            for (final key in keys) ...[const SizedBox(width: 8), key],
          ],
        ),
      );

  Widget _button(String keys, (KeyAction, int)? slot) {
    final changing = slot != null && slot == _changing;
    return OutlinedButton(
      key: slot == null ? null : ValueKey(slot),
      style: OutlinedButton.styleFrom(
          fixedSize: const Size(_width, 40),
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          padding: const EdgeInsets.symmetric(horizontal: 8),
          side: BorderSide(color: changing ? foam : line)),
      onPressed: slot == null ? null : () => _change(slot),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(changing ? t('Press a key') : keys,
            style: TextStyle(color: changing ? mist : foam)),
      ),
    );
  }
}
