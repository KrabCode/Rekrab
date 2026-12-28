# Zips the release build and checks that an unzipped copy starts.
# Run `flutter build windows --release` first.
$ErrorActionPreference = 'Stop'
$repo = Split-Path $PSScriptRoot
$version = (Select-String "$repo\pubspec.yaml" -Pattern '^version: ([\d.]+)').Matches[0].Groups[1].Value
$out = "$repo\build\release-$version"
$zip = "$out\Rekrab-$version-windows-x64.zip"

New-Item -ItemType Directory -Force "$out\Rekrab" | Out-Null
Copy-Item "$repo\build\windows\x64\runner\Release\*" "$out\Rekrab" -Recurse -Force
Copy-Item "$repo\LICENSE" "$out\Rekrab" -Force

# PCs without the Visual C++ runtime need these next to the exe.
$crt = Get-Item "${env:ProgramFiles(x86)}\Microsoft Visual Studio\*\*\VC\Redist\MSVC\*\x64\Microsoft.VC*.CRT",
    "$env:ProgramFiles\Microsoft Visual Studio\*\*\VC\Redist\MSVC\*\x64\Microsoft.VC*.CRT" -ErrorAction Ignore |
    Sort-Object { [version]$_.Parent.Parent.Name } | Select-Object -Last 1
if (-not $crt) { throw 'Visual C++ runtime not found' }
foreach ($dll in 'msvcp140.dll', 'vcruntime140.dll', 'vcruntime140_1.dll') {
    Copy-Item "$crt\$dll" "$out\Rekrab" -Force
}

Compress-Archive "$out\Rekrab" $zip -Force
Expand-Archive $zip "$out\unpacked" -Force

# A separate APPDATA keeps the test copy away from the real save.
$old = $env:APPDATA
$env:APPDATA = "$out\appdata"
$app = Start-Process "$out\unpacked\Rekrab\rekrab.exe" -PassThru
$env:APPDATA = $old
Start-Sleep 4
$app.Refresh()
$ok = -not $app.HasExited -and $app.Responding
if (-not $app.HasExited) { [void]$app.CloseMainWindow(); [void]$app.WaitForExit(5000) }

"$zip"
"built as $((Get-Item "$out\unpacked\Rekrab\rekrab.exe").VersionInfo.ProductVersion), starts: $ok"
if (-not $ok) { exit 1 }
