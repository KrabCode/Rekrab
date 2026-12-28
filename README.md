# Rekrab

Offline 6-max no-limit hold'em cash game trainer for Windows. Play chips only.

- `lib/engine`: hand evaluator and betting rules, pure Dart
- `lib/bots`: Station, Nit, TAG and LAG, plus the coach that grades your decisions
- `lib/game`: table flow, history, saving to `%APPDATA%\Rekrab\save.json` and updates
- `lib/ui`: lobby, table and review screens

Rekrab checks GitHub for a newer release when it starts. Everything else is offline.

`flutter test` runs everything, including bot simulations (about half a minute).
`dart run tool/duel.dart <seed> <big blind> tag lag` pits two player types against each other.

Sounds are from Casino Audio by Kenney (www.kenney.nl), CC0.

Code is under the MIT licence, see `LICENSE`.
