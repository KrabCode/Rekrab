import 'package:flutter/material.dart';

/// One per seat, like the names. The hero has none.
const _portraits = ['', 'dolphin', 'coral', 'octopus', 'shell', 'oyster'];

String portraitAsset(int seat) => 'assets/portraits/${_portraits[seat]}.png';
const crabAsset = 'assets/portraits/crab.png';

/// An opponent, grey once they folded.
class Portrait extends StatelessWidget {
  const Portrait(this.seat,
      {super.key, required this.size, required this.folded});

  final int seat;
  final double size;
  final bool folded;

  static const _grey = ColorFilter.matrix([
    .21, .72, .07, 0, 0, //
    .21, .72, .07, 0, 0, //
    .21, .72, .07, 0, 0, //
    0, 0, 0, .35, 0,
  ]);

  @override
  Widget build(BuildContext context) {
    final image = Image.asset(portraitAsset(seat),
        width: size,
        height: size,
        filterQuality: FilterQuality.medium,
        excludeFromSemantics: true);
    return folded ? ColorFiltered(colorFilter: _grey, child: image) : image;
  }
}
