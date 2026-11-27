param(
  [Parameter(Mandatory=$true)][string]$GlbPath,
  [string]$ThreeSrc = ""
)
$ErrorActionPreference = "Stop"
$Dest = "app/src/main/assets/homescreen"

New-Item -ItemType Directory -Force -Path "$Dest/models", "$Dest/vendor/three/build", "$Dest/vendor/three/examples/jsm" | Out-Null
Copy-Item -Force $GlbPath "$Dest/models/car-vf7_1.glb"

$TmpDir = ""
if (-not $ThreeSrc) {
  $TmpDir = Join-Path ([System.IO.Path]::GetTempPath()) ("three-offline-" + [guid]::NewGuid().ToString("N"))
  New-Item -ItemType Directory -Force -Path $TmpDir | Out-Null
  Write-Host "Downloading three@0.170.0 into temporary folder..."
  npm --prefix $TmpDir install --no-save three@0.170.0
  $ThreeSrc = Join-Path $TmpDir "node_modules/three"
}

Copy-Item -Force "$ThreeSrc/build/three.module.js" "$Dest/vendor/three/build/"
if (Test-Path "$ThreeSrc/build/three.core.js") {
  Copy-Item -Force "$ThreeSrc/build/three.core.js" "$Dest/vendor/three/build/"
}
Copy-Item -Recurse -Force "$ThreeSrc/examples/jsm/controls" "$Dest/vendor/three/examples/jsm/"
Copy-Item -Recurse -Force "$ThreeSrc/examples/jsm/environments" "$Dest/vendor/three/examples/jsm/"
Copy-Item -Recurse -Force "$ThreeSrc/examples/jsm/loaders" "$Dest/vendor/three/examples/jsm/"
Copy-Item -Recurse -Force "$ThreeSrc/examples/jsm/utils" "$Dest/vendor/three/examples/jsm/"

if ($TmpDir) { Remove-Item -Recurse -Force $TmpDir }
Write-Host "Done! Offline Three.js and car-vf7_1.glb are ready in $Dest."
