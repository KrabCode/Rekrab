import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

/// Finds newer releases on GitHub and installs them over this copy.
class Updater extends ChangeNotifier {
  Updater({
    required this.version,
    required this.folder,
    Uri? feed,
    int? appPid,
  })  : _feed = feed ??
            Uri.parse(
                'https://api.github.com/repos/KrabCode/Rekrab/releases/latest'),
        _pid = appPid ?? pid;

  final String version;

  /// Where the running copy is installed.
  final String folder;
  final Uri _feed;
  final int _pid;

  String? _newVersion;
  late Uri _zip;
  late String _sha256;
  double? _progress;
  bool _failed = false;

  /// The version waiting to be installed, if there is one.
  String? get newVersion => _newVersion;

  /// How much is downloaded while an update runs, from 0 to 1.
  double? get progress => _progress;
  bool get failed => _failed;

  /// Stays quiet when offline.
  Future<void> check() async {
    final client = _client();
    try {
      final response = await _get(client, _feed);
      final json = jsonDecode(await response
          .transform(utf8.decoder)
          .join()
          .timeout(const Duration(seconds: 20))) as Map<String, dynamic>;
      final latest = (json['tag_name'] as String).replaceFirst('v', '');
      if (!isNewer(latest, version)) return;
      for (final asset in json['assets'] as List) {
        final digest = asset['digest'] as String? ?? '';
        if ((asset['name'] as String).endsWith('-windows-x64.zip') &&
            digest.startsWith('sha256:')) {
          _zip = Uri.parse(asset['browser_download_url'] as String);
          _sha256 = digest.substring(7);
          _newVersion = latest;
          notifyListeners();
          return;
        }
      }
    } catch (e) {
      debugPrint('Update check failed: $e');
    } finally {
      client.close(force: true);
    }
  }

  /// Downloads and installs the new version. When it works, this app is closed
  /// and the new one opened. When it does not, the old one stays in place.
  Future<void> install() async {
    if (_newVersion == null || _progress != null) return;
    _failed = false;
    _setProgress(0);
    Directory? work;
    try {
      work = await Directory.systemTemp.createTemp('rekrab-update-');
      final zip = File('${work.path}\\update.zip');
      await _download(zip);
      final script = File('${work.path}\\install.ps1');
      await script.writeAsString(_installScript);
      final result = await Process.run('powershell.exe', [
        '-NoProfile', '-NonInteractive', '-WindowStyle', 'Hidden', //
        '-ExecutionPolicy', 'Bypass', '-File', script.path,
        '-Work', work.path, '-Sha256', _sha256,
        '-Folder', folder, '-AppPid', '$_pid',
      ]);
      if (result.exitCode != 0) throw Exception(result.stderr);
    } catch (e) {
      debugPrint('Update failed: $e');
      _failed = true;
    }
    try {
      await work?.delete(recursive: true);
    } on FileSystemException {
      // Only temporary files are left behind.
    }
    _setProgress(null);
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

/// Everything that can go wrong early is done before the app is closed. The old
/// files are moved aside, and moved back if the new ones do not fit.
const _installScript = r'''
param([string]$Work, [string]$Sha256, [string]$Folder, [int]$AppPid)
$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'
$zip = Join-Path $Work 'update.zip'
if ((Get-FileHash -LiteralPath $zip -Algorithm SHA256).Hash -ne $Sha256) { throw 'Wrong checksum' }
Expand-Archive -LiteralPath $zip -DestinationPath (Join-Path $Work 'new')
$new = Join-Path $Work 'new\Rekrab'
if (-not (Test-Path -LiteralPath (Join-Path $new 'rekrab.exe'))) { throw 'No app in the zip' }
$old = Join-Path $Folder ('old-' + [guid]::NewGuid().ToString('N'))
[void][IO.Directory]::CreateDirectory($old)

$app = Get-Process -Id $AppPid -ErrorAction SilentlyContinue
if ($app) {
    [void]$app.CloseMainWindow()
    if (-not $app.WaitForExit(15000)) {
        [IO.Directory]::Delete($old)
        throw 'The app did not close'
    }
}

function Move-Entry($from, $to) {
    for ($try = 1; ; $try++) {
        try { Move-Item -LiteralPath $from -Destination $to; return }
        catch { if ($try -ge 10) { throw }; Start-Sleep -Milliseconds 300 }
    }
}
$names = @(Get-ChildItem -LiteralPath $new -Force | ForEach-Object Name)
$code = 0
try {
    foreach ($name in $names) {
        $current = Join-Path $Folder $name
        if (Test-Path -LiteralPath $current) { Move-Entry $current (Join-Path $old $name) }
    }
    foreach ($name in $names) { Move-Entry (Join-Path $new $name) (Join-Path $Folder $name) }
} catch {
    $code = 1
    foreach ($name in $names) {
        $saved = Join-Path $old $name
        if (Test-Path -LiteralPath $saved) {
            $current = Join-Path $Folder $name
            if (Test-Path -LiteralPath $current) { Remove-Item -LiteralPath $current -Recurse -Force }
            Move-Entry $saved $current
        }
    }
}
if ($code -eq 0) { Remove-Item -LiteralPath $old -Recurse -Force -ErrorAction SilentlyContinue }
elseif (-not (Get-ChildItem -LiteralPath $old -Force)) { [IO.Directory]::Delete($old) }
$start = New-Object Diagnostics.ProcessStartInfo (Join-Path $Folder 'rekrab.exe')
$start.WorkingDirectory = $Folder
$start.UseShellExecute = $true
[void][Diagnostics.Process]::Start($start)
Remove-Item -LiteralPath $Work -Recurse -Force -ErrorAction SilentlyContinue
exit $code
''';
