import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

enum CheckStatus { none, checking, current, failed }

/// Finds newer releases on GitHub and installs them over this copy.
class Updater extends ChangeNotifier {
  Updater({
    required this.version,
    required this.folder,
    this.readyToClose,
    bool failed = false,
    Uri? feed,
    int? appPid,
  })  : _feed = feed ??
            Uri.parse(
                'https://api.github.com/repos/KrabCode/Rekrab/releases/latest'),
        _pid = appPid ?? pid,
        _failed = failed;

  final String version;

  /// Where the running copy is installed.
  final String folder;

  /// Waited for before the app is closed.
  final Future<void> Function()? readyToClose;
  final Uri _feed;
  final int _pid;

  String? _newVersion;
  late Uri _zip;
  late String _sha256;
  CheckStatus _status = CheckStatus.none;
  double? _progress;
  bool _failed;
  bool _waiting = false;
  bool _closing = false;

  /// The version waiting to be installed, if there is one.
  String? get newVersion => _newVersion;

  /// How much is downloaded while an update runs, from 0 to 1.
  double? get progress => _progress;
  bool get failed => _failed;

  /// Ready to install once the player leaves the table.
  bool get waiting => _waiting;

  /// The app is about to close, so nothing new should start.
  bool get closing => _closing;
  CheckStatus get status => _status;

  Future<void> check() async {
    if (_status == CheckStatus.checking) return;
    _status = CheckStatus.checking;
    notifyListeners();
    final client = _client();
    try {
      final response = await _get(client, _feed);
      final json = jsonDecode(await response
          .transform(utf8.decoder)
          .join()
          .timeout(const Duration(seconds: 20))) as Map<String, dynamic>;
      final latest = (json['tag_name'] as String).replaceFirst('v', '');
      if (!isNewer(latest, version)) {
        _status = CheckStatus.current;
        return;
      }
      for (final asset in json['assets'] as List) {
        final digest = asset['digest'] as String? ?? '';
        if ((asset['name'] as String).endsWith('-windows-x64.zip') &&
            digest.startsWith('sha256:')) {
          _zip = Uri.parse(asset['browser_download_url'] as String);
          _sha256 = digest.substring(7);
          _newVersion = latest;
          _status = CheckStatus.none;
          return;
        }
      }
      _status = CheckStatus.failed;
    } catch (e) {
      debugPrint('Update check failed: $e');
      _status = CheckStatus.failed;
    } finally {
      client.close(force: true);
      notifyListeners();
    }
  }

  /// Forgets what the last check found.
  void forget() {
    if (_progress != null || _status == CheckStatus.checking) return;
    _newVersion = null;
    _failed = false;
    _status = CheckStatus.none;
    notifyListeners();
  }

  /// Downloads and installs the new version. When it works, this app is closed
  /// and the new one opened. When it does not, the old one stays in place.
  Future<void> install() async {
    if (_newVersion == null || _progress != null) return;
    _failed = false;
    _setProgress(0);
    Directory? work;
    try {
      // Next to the app, since folders cannot be moved between drives.
      work = await Directory(folder).createTemp('update-');
      await _download(File('${work.path}\\update.zip'));
      await File('${work.path}\\install.ps1').writeAsString(_script);
      await _run('unpack', work);
      _waiting = true;
      notifyListeners();
      await readyToClose?.call();
      _waiting = false;
      _closing = true;
      notifyListeners();
      await _run('swap', work);
    } catch (e) {
      debugPrint('Update failed: $e');
      _failed = true;
    }
    try {
      await work?.delete(recursive: true);
    } on FileSystemException {
      // The script already removed it.
    }
    _waiting = false;
    _closing = false;
    _setProgress(null);
  }

  Future<void> _run(String step, Directory work) async {
    final result = await Process.run('powershell.exe', [
      '-NoProfile', '-NonInteractive', '-WindowStyle', 'Hidden', //
      '-ExecutionPolicy', 'Bypass', '-File', '${work.path}\\install.ps1',
      '-Step', step, '-Work', work.path, '-Folder', folder,
      '-Sha256', _sha256, '-Version', _newVersion!, '-AppPid', '$_pid',
    ]);
    if (result.exitCode != 0) throw Exception(result.stderr);
  }

  Future<void> _download(File to) async {
    final client = _client();
    final sink = to.openWrite();
    try {
      final response = await _get(client, _zip);
      var done = 0;
      await for (final chunk
          in response.timeout(const Duration(seconds: 30))) {
        sink.add(chunk);
        done += chunk.length;
        if (response.contentLength > 0) {
          _setProgress(done / response.contentLength);
        }
      }
    } finally {
      await sink.close();
      client.close(force: true);
    }
  }

  void _setProgress(double? value) {
    _progress = value;
    notifyListeners();
  }

  static HttpClient _client() => HttpClient()
    ..userAgent = 'Rekrab'
    ..connectionTimeout = const Duration(seconds: 10);

  static Future<HttpClientResponse> _get(HttpClient client, Uri url) async {
    final response = await (await client.getUrl(url))
        .close()
        .timeout(const Duration(seconds: 20));
    if (response.statusCode != HttpStatus.ok) {
      throw HttpException('Status ${response.statusCode}', uri: url);
    }
    return response;
  }
}

/// Compares versions like 1.0.10 number by number.
bool isNewer(String a, String b) {
  final x = a.split('.').map(int.parse).toList();
  final y = b.split('.').map(int.parse).toList();
  for (var i = 0; i < 3; i++) {
    if (x[i] != y[i]) return x[i] > y[i];
  }
  return false;
}

/// Unpacking is a separate step, so the app is only closed once the new version
/// is known to be good. The swap moves the old files aside, and moves them back
/// if the new ones do not fit.
const _script = r'''
param([string]$Step, [string]$Work, [string]$Folder, [string]$Sha256, [string]$Version, [int]$AppPid)
$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'
$new = Join-Path $Work 'new\Rekrab'

if ($Step -eq 'unpack') {
    $zip = Join-Path $Work 'update.zip'
    if ((Get-FileHash -LiteralPath $zip -Algorithm SHA256).Hash -ne $Sha256) { throw 'Wrong checksum' }
    Expand-Archive -LiteralPath $zip -DestinationPath (Join-Path $Work 'new')
    $exe = Join-Path $new 'rekrab.exe'
    if (-not (Test-Path -LiteralPath $exe)) { throw 'No app in the zip' }
    # A release with the wrong version inside would be installed again and again.
    $inside = [Diagnostics.FileVersionInfo]::GetVersionInfo($exe).ProductVersion.Split('+')[0]
    if ($inside -ne $Version) { throw "The zip has $inside inside" }
    exit 0
}

$old = Join-Path $Work 'old'
[void][IO.Directory]::CreateDirectory($old)
$app = Get-Process -Id $AppPid -ErrorAction SilentlyContinue
if ($app) {
    [void]$app.CloseMainWindow()
    if (-not $app.WaitForExit(15000)) { throw 'The app did not close' }
}

function Move-Entry($from, $to) {
    for ($try = 1; ; $try++) {
        try { Move-Item -LiteralPath $from -Destination $to; return }
        catch { if ($try -ge 10) { throw }; Start-Sleep -Milliseconds 300 }
    }
}
$names = @(Get-ChildItem -LiteralPath $new -Force | ForEach-Object Name)
$start = New-Object Diagnostics.ProcessStartInfo (Join-Path $Folder 'rekrab.exe')
$start.WorkingDirectory = $Folder
$start.UseShellExecute = $true
$code = 0
try {
    foreach ($name in $names) {
        $current = Join-Path $Folder $name
        if (Test-Path -LiteralPath $current) { Move-Entry $current (Join-Path $old $name) }
    }
    foreach ($name in $names) { Move-Entry (Join-Path $new $name) (Join-Path $Folder $name) }
} catch {
    $code = 1
    $start.Arguments = '--update-failed'
    foreach ($name in $names) {
        $saved = Join-Path $old $name
        if (Test-Path -LiteralPath $saved) {
            $current = Join-Path $Folder $name
            if (Test-Path -LiteralPath $current) { Remove-Item -LiteralPath $current -Recurse -Force }
            Move-Entry $saved $current
        }
    }
}
[void][Diagnostics.Process]::Start($start)
Remove-Item -LiteralPath $Work -Recurse -Force -ErrorAction SilentlyContinue
exit $code
''';
