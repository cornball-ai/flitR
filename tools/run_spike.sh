#!/usr/bin/env bash
# Runs the Phase 0 embedder spike: builds the Dart shim and the C++
# embedder, then renders one frame to spike_output/frame.png.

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

embedder/build/flitR_spike spike_output/assets "${ICU}" spike_output/frame.png
