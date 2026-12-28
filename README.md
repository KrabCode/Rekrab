# Rekrab

Offline 6-max no-limit hold'em cash game trainer for Windows. Play chips only.

## Download

You need 64-bit Windows 10 or 11.

1. Open the [latest release](https://github.com/KrabCode/Rekrab/releases/latest).
2. Under **Assets**, download `Rekrab-<version>-windows-x64.zip`. The "Source code" files are not the app.
3. Right-click the zip, choose **Extract All**, and put the `Rekrab` folder somewhere permanent, such as Documents.
4. Open the folder and run `rekrab.exe`. Keep all the files together.

Windows may say it protected your PC, because the app is not signed. Choose **More info**, then **Run anyway**.

## Update

Go to **Settings > Check for updates**, or turn on **Update automatically** there. Rekrab goes online only for this.
Versions before 1.0.10 have to be replaced by hand with a new download.

Your bankroll and history are kept in `%APPDATA%\Rekrab`, so updating or moving the app does not lose them.

## Development

- `lib/engine`: hand evaluator and betting rules, pure Dart
- `lib/bots`: Station, Nit, TAG and LAG, plus the coach that grades your decisions
- `lib/game`: table flow, history, saving to `%APPDATA%\Rekrab\save.json` and updates
- `lib/ui`: lobby, table and review screens

`flutter test` runs everything, including bot simulations (about half a minute).
`dart run tool/duel.dart <seed> <big blind> tag lag` pits two player types against each other.

Sounds are from Casino Audio by Kenney (www.kenney.nl), CC0.

Code is under the MIT licence, see `LICENSE`.
