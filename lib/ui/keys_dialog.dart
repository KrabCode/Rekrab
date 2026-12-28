import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../game/game.dart';
import '../game/keybinds.dart';
import '../l10n.dart';
import 'theme.dart';

void openKeys(BuildContext context, Game game) =>
    showDialog<void>(context: context, builder: (_) => KeysDialog(game: game));

class KeysDialog extends StatefulWidget {
  const KeysDialog({super.key, required this.game});

  final Game game;

  @override
  State<KeysDialog> createState() => _KeysDialogState();
}

class _KeysDialogState extends State<KeysDialog> {
  final _focus = FocusNode();

  /// Waiting for its new key.
  KeyAction? _changing;

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  void _change(KeyAction action) {
    _focus.requestFocus();
    setState(() => _changing = _changing == action ? null : action);
  }

  KeyEventResult _onKey(FocusNode _, KeyEvent event) {
    final action = _changing;
    if (action == null) return KeyEventResult.ignored;
    if (event is KeyDownEvent) {
      if (event.logicalKey == LogicalKeyboardKey.escape) {
        setState(() => _changing = null);
      } else if (KeyBind.of(event) case final bind?) {
        widget.game.setKey(action, bind);
        setState(() => _changing = null);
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
            width: 420,
            child: Column(
              children: [
                for (final a in KeyAction.values) ...[
                  _row(t(a.label), widget.game.keys.label(a), a),
                  // Fixed, but good to know about.
                  if (a == KeyAction.zoomOut)
                    _row(t('Zoom'), 'Ctrl+${t('Scroll')}', null),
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

  Widget _row(String label, String keys, KeyAction? action) {
    final changing = action != null && action == _changing;
    return Opacity(
      opacity: action == null ? .4 : 1,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(
          children: [
            Expanded(child: Text(label)),
            OutlinedButton(
              key: action == null ? null : ValueKey<KeyAction>(action),
              style: OutlinedButton.styleFrom(
                  fixedSize: const Size(200, 40),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  side: BorderSide(color: changing ? foam : line)),
              onPressed: action == null ? null : () => _change(action),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(changing ? t('Press a key') : keys,
                    style: TextStyle(color: changing ? mist : foam)),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
