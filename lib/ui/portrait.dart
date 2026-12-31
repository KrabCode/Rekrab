import 'package:flutter/material.dart';

/// One per seat, like the names. The hero has none.
const _portraits = ['', 'dolphin', 'coral', 'fish', 'shell', 'turtle'];

String portraitAsset(int seat) => 'assets/portraits/${_portraits[seat]}.png';
const crabAsset = 'assets/portraits/crab.png';
const trophyAsset = 'assets/portraits/trophy.png';

const _grey = ColorFilter.matrix([
  .21, .72, .07, 0, 0, //
  .21, .72, .07, 0, 0, //
  .21, .72, .07, 0, 0, //
  0, 0, 0, .35, 0,
]);

/// Grey until it has been reached.
class Trophy extends StatelessWidget {
  const Trophy({super.key, required this.size, this.reached = true});

  final double size;
  final bool reached;

  @override
  Widget build(BuildContext context) {
    final image = Image.asset(trophyAsset,
        width: size,
        height: size,
        filterQuality: FilterQuality.medium,
        excludeFromSemantics: true);
    return reached ? image : ColorFiltered(colorFilter: _grey, child: image);
  }
}

/// An opponent, grey once they folded.
class Portrait extends StatelessWidget {
  const Portrait(this.seat,
      {super.key, required this.size, this.folded = false});

  final int seat;
  final double size;
  final bool folded;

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
