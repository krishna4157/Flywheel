#!/usr/bin/env bash
set -euo pipefail

# Usage: ./setup_offline_assets.sh /path/to/car-vf7_1.glb [optional: /path/to/existing/node_modules/three]
GLB_PATH="${1:-}"
THREE_SRC="${2:-}"
DEST="app/src/main/assets/homescreen"

if [ -z "$GLB_PATH" ] || [ ! -f "$GLB_PATH" ]; then
  echo "Usage: ./setup_offline_assets.sh /path/to/car-vf7_1.glb [/path/to/node_modules/three]"
  exit 1
fi

mkdir -p "$DEST/models" "$DEST/vendor/three/build" "$DEST/vendor/three/examples/jsm" "$DEST/vendor/three/examples/jsm/libs/draco"
cp "$GLB_PATH" "$DEST/models/car-vf7_1.glb"

TMP_DIR=""
if [ -z "$THREE_SRC" ]; then
  TMP_DIR="$(mktemp -d)"
  echo "Downloading three@0.170.0 into temporary folder..."
  npm --prefix "$TMP_DIR" install --no-save three@0.170.0
  THREE_SRC="$TMP_DIR/node_modules/three"
fi

cp "$THREE_SRC/build/three.module.js" "$DEST/vendor/three/build/"
if [ -f "$THREE_SRC/build/three.core.js" ]; then
  cp "$THREE_SRC/build/three.core.js" "$DEST/vendor/three/build/"
fi
cp -R "$THREE_SRC/examples/jsm/controls" "$DEST/vendor/three/examples/jsm/"
cp -R "$THREE_SRC/examples/jsm/environments" "$DEST/vendor/three/examples/jsm/"
cp -R "$THREE_SRC/examples/jsm/loaders" "$DEST/vendor/three/examples/jsm/"
cp -R "$THREE_SRC/examples/jsm/utils" "$DEST/vendor/three/examples/jsm/"
cp "$THREE_SRC/examples/jsm/libs/meshopt_decoder.module.js" "$DEST/vendor/three/examples/jsm/libs/"
cp -R "$THREE_SRC/examples/jsm/libs/draco/gltf" "$DEST/vendor/three/examples/jsm/libs/draco/"

if [ -n "$TMP_DIR" ]; then
  rm -rf "$TMP_DIR"
fi

echo "Done! Offline Three.js and car-vf7_1.glb are ready in $DEST."
