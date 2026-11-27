param(
  [string]$GlbPath = "",
  [string]$ThreeSrc = ""
)
$ErrorActionPreference = "Stop"
$Dest = "app/src/main/assets/homescreen"

New-Item -ItemType Directory -Force -Path "$Dest/models", "$Dest/vendor/three/build", "$Dest/vendor/three/examples/jsm", "$Dest/vendor/three/examples/jsm/libs", "$Dest/vendor/three/examples/jsm/libs/draco" | Out-Null
if ($GlbPath) { $GlbDest = "$Dest/models/car-vf7_1.glb"; if ($ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($GlbPath) -ne $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($GlbDest)) { Copy-Item -Force $GlbPath $GlbDest } }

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
Copy-Item -Force "$ThreeSrc/examples/jsm/libs/meshopt_decoder.module.js" "$Dest/vendor/three/examples/jsm/libs/"
Copy-Item -Recurse -Force "$ThreeSrc/examples/jsm/libs/draco/gltf" "$Dest/vendor/three/examples/jsm/libs/draco/"

if ($TmpDir) { Remove-Item -Recurse -Force $TmpDir }
Write-Host "Done! Offline Three.js and car-vf7_1.glb are ready in $Dest."
