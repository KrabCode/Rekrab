import 'package:flutter/material.dart';

import '../l10n.dart';
import 'theme.dart';

/// Says who is thinking. Only the name moves when the turn passes on.
class Thinking extends StatefulWidget {
  const Thinking(this.name, {super.key});

  /// Null when nobody is to act.
  final String? name;

  @override
  State<Thinking> createState() => _ThinkingState();
}

class _ThinkingState extends State<Thinking> {
  /// Kept when nobody is to act, so it can fade out.
  late String _name = widget.name ?? '';

  @override
  void didUpdateWidget(Thinking old) {
    super.didUpdateWidget(old);
    _name = widget.name ?? _name;
  }

  @override
  Widget build(BuildContext context) {
    const style = TextStyle(color: mist);
    final key = ValueKey(_name);
    return AnimatedOpacity(
      opacity: widget.name == null ? 0 : 1,
      duration: const Duration(milliseconds: 250),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          ClipRect(
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 250),
              switchInCurve: Curves.easeOut,
              switchOutCurve: Curves.easeIn,
              layoutBuilder: (current, previous) => Stack(
                alignment: Alignment.centerRight,
                children: [...previous, if (current != null) current],
              ),
              // The new name comes up from below, the old one leaves at the top.
              transitionBuilder: (child, animation) => SlideTransition(
                position: Tween(
                        begin: Offset(0, child.key == key ? 1 : -1),
                        end: Offset.zero)
                    .animate(animation),
                child: FadeTransition(opacity: animation, child: child),
              ),
              child: Text(_name, key: key, style: style),
            ),
          ),
          const SizedBox(width: 4),
          Text(t('is thinking'), style: style),
        ],
      ),
    );
  }
}
