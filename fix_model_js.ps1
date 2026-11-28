$ErrorActionPreference = "Stop"

$modelJsPath = "app/src/main/assets/homescreen/model.js"
if (-not (Test-Path $modelJsPath)) {
    Write-Error "Please run this script from the root of your Flywheel repository."
    exit 1
}

$fullPath = Join-Path (Get-Location) $modelJsPath
$js = [System.IO.File]::ReadAllText($fullPath)

# 1. Remove the injected 30fps _lastRenderTs line (caused top-level return / undefined 'this' error)
$js = [regex]::Replace(
    $js,
    '[ \t]*const _nowTs = performance\.now\(\); if \(this\._lastRenderTs && \(_nowTs - this\._lastRenderTs\) < 33\) return; this\._lastRenderTs = _nowTs;\r?\n?',
    ''
)

# 2. Fix extra closing parenthesis left behind by setPixelRatio(Math.min(...)) replacement
#    e.g. renderer.setPixelRatio(1)); -> renderer.setPixelRatio(1);
$js = $js.Replace('setPixelRatio(1))', 'setPixelRatio(1)')

# 3. Cleanly unwrap the previous /* slow-wheel */ regex edits (in case an inline // comment got trapped)
$js = [regex]::Replace(
    $js,
    '/\* slow-wheel \*/ \(\(([^\r\n]+)\) \* 0\.4\)',
    '$1'
)
$js = [regex]::Replace(
    $js,
    '/\* slow-wheel \*/ \(([0-9.]+) \* 0\.4\)',
    '$1'
)

# 4. Re-apply wheel speed reduction SAFELY (ignoring any trailing // comment)
$js = [regex]::Replace(
    $js,
    '(wheelSpeed\s*=\s*)([0-9.]+)',
    '${1}($2 * 0.4)'
)
$js = [regex]::Replace(
    $js,
    '(\.rotation\.[xz]\s*[+-]=\s*)([^;\r\n/]+?)(?=\s*(?:;|//|\r|\n))',
    '${1}(($2) * 0.4)'
)

$utf8NoBom = New-Object System.Text.UTF8Encoding($false)
[System.IO.File]::WriteAllText($fullPath, $js, $utf8NoBom)
Write-Host "Fixed: $modelJsPath"

# Optional syntax check using Node.js if installed
$nodeCmd = Get-Command node -ErrorAction SilentlyContinue
if ($nodeCmd) {
    Write-Host "Running JS syntax check..."
    & node --check $fullPath
    if ($LASTEXITCODE -eq 0) {
        Write-Host "Syntax check PASSED! model.js is valid JavaScript."
    } else {
        Write-Warning "Syntax check reported an issue above. Please paste the output."
    }
} else {
    Write-Host "Node not found for syntax check; showing modified lines:"
    Select-String -Path $fullPath -Pattern "setPixelRatio|wheelSpeed|rotation\.[xz]"
}
