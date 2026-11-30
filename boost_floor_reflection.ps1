$ErrorActionPreference = "Stop"

$modelJsPath = "app/src/main/assets/homescreen/model.js"
if (-not (Test-Path $modelJsPath)) {
    Write-Error "Please run this script from the root of your Flywheel repository."
    exit 1
}

$fullPath = Join-Path (Get-Location) $modelJsPath
$js = [System.IO.File]::ReadAllText($fullPath)

# Replace the floor alpha block (between distFromCar and gl_FragColor) for a richer glossy showroom reflection
# Lower alpha = stronger reflection of the mirrored VF7 beneath the floor
$pattern = '(?s)float distFromCar = length\(off\);.*?alpha = mix\(alpha, 1\.0, smoothstep\([^\)]+\)\);'
$replacement = @"
float distFromCar = length(off);
    // Rich glossy showroom reflection: crisp near the car (58% reflection), smooth fade outward
    float alpha = mix(0.42, 0.86, smoothstep(0.0, 2.8, distFromCar));
    alpha = mix(alpha, 1.0, smoothstep(0.95, 1.65, r));
"@

if ($js -notmatch $pattern) {
    Write-Error "Could not find the expected floor alpha block in model.js."
    exit 1
}

$js = [regex]::Replace($js, $pattern, $replacement)

$utf8NoBom = New-Object System.Text.UTF8Encoding($false)
[System.IO.File]::WriteAllText($fullPath, $js, $utf8NoBom)
Write-Host "Updated: $modelJsPath"

$nodeCmd = Get-Command node -ErrorAction SilentlyContinue
if ($nodeCmd) {
    & node --check $fullPath
    if ($LASTEXITCODE -eq 0) {
        Write-Host "Syntax check PASSED!"
    }
}
Write-Host "Done! Boosted glossy showroom reflection under the car."
