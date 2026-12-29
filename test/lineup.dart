import 'package:rekrab/bots/reads.dart';
import 'package:rekrab/game/game.dart';

extension Lineup on Game {
  void setAllTypes(PlayerType type) {
    for (var seat = 1; seat < 6; seat++) {
      setType(seat, type);
    }
  }
}
