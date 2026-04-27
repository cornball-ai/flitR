#!/usr/bin/env bash
# Builds the Dart shim and the C++ embedder, then renders a small test
# scene to spike_output/frame.png as an end-to-end smoke check.

set -euo pipefail

REPO_ROOT="$(cd "$(dirname "$0")/.." && pwd)"
FLUTTER="${FLITR_FLUTTER_SDK:-${HOME}/.local/share/flitR-tools/flutter}"
ICU="${FLUTTER}/bin/cache/artifacts/engine/linux-x64/icudtl.dat"

cd "${REPO_ROOT}"

"${REPO_ROOT}/tools/fetch_engine.sh"
"${REPO_ROOT}/tools/build_shim.sh"

cmake -B embedder/build -S embedder >/dev/null
cmake --build embedder/build -j >/dev/null

mkdir -p spike_output/assets
cp shim/build/kernel_blob.bin spike_output/assets/kernel_blob.bin

cat > spike_output/scene.json <<'JSON'
{
  "width": 600,
  "height": 400,
  "ops": [
    {"op": "clear", "color": "#FFFFFFFF"},
    {"op": "rect",  "x": 30, "y": 30,  "w": 200, "h": 100, "color": "#FF8800FF"},
    {"op": "rect",  "x": 280,"y": 80,  "w": 150, "h": 200, "color": "#3366CCFF"},
    {"op": "text",  "x": 30, "y": 200, "text": "flitR spike",
                    "size": 28, "color": "#222222FF"}
  ]
}
JSON

embedder/build/flitR_spike spike_output/scene.json spike_output/assets \
  "${ICU}" spike_output/frame.png
