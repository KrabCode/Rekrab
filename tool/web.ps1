# Builds the browser version into docs, where GitHub Pages can serve it.
$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot
Push-Location $root
try {
    # Drawing code comes from Google's servers instead of 25 MB in the repository.
    $version = [regex]::Match((Get-Content "$root\pubspec.yaml" -Raw), '(?m)^version: ([\d.]+)').Groups[1].Value
    $version += Get-Date -Format ', yyyy-MM-dd HH:mm'
    flutter build web --release --pwa-strategy=none "--dart-define=VERSION=$version"
    if ($LASTEXITCODE -ne 0) { throw 'The build failed' }

    $web = "$root\build\web"
    # Works in any folder of any site.
    $page = Get-Content "$web\index.html" -Raw
    Set-Content "$web\index.html" $page.Replace('<base href="/">', '<base href="./">') -NoNewline

    # The screenshots stay.
    Get-ChildItem $web -Exclude canvaskit, .last_build_id | Copy-Item -Destination "$root\docs" -Recurse -Force
    New-Item "$root\docs\.nojekyll" -ItemType File -Force | Out-Null
} finally {
    Pop-Location
}
