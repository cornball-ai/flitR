#!/usr/bin/env bash
# Compiles shim/main.dart to shim/build/kernel_blob.bin using Flutter's
# frontend_server. Requires the Flutter SDK at the version pinned in
# third_party/flutter_engine/ENGINE_COMMIT (Flutter 3.41.7 / engine 59aa584).
#
# Set FLITR_FLUTTER_SDK to override the SDK location; defaults to
# ~/.local/share/flitR-tools/flutter.

set -euo pipefail

REPO_ROOT="$(cd "$(dirname "$0")/.." && pwd)"
FLUTTER="${FLITR_FLUTTER_SDK:-${HOME}/.local/share/flitR-tools/flutter}"

if [[ ! -x "${FLUTTER}/bin/dart" ]]; then
  echo "Flutter SDK not found at ${FLUTTER}" >&2
  echo "Set FLITR_FLUTTER_SDK or install to ~/.local/share/flitR-tools/flutter" >&2
  exit 1
fi

ENG_LINUX="${FLUTTER}/bin/cache/artifacts/engine/linux-x64"
PATCHED_SDK="${FLUTTER}/bin/cache/artifacts/engine/common/flutter_patched_sdk"
DART_AOT="${FLUTTER}/bin/cache/dart-sdk/bin/dartaotruntime"
FRONTEND="${ENG_LINUX}/frontend_server_aot.dart.snapshot"

mkdir -p "${REPO_ROOT}/shim/build"

"${DART_AOT}" \
  "${FRONTEND}" \
  --sdk-root "${PATCHED_SDK}/" \
  --target=flutter \
  --no-print-incremental-dependencies \
  --output-dill "${REPO_ROOT}/shim/build/kernel_blob.bin" \
  "${REPO_ROOT}/shim/main.dart"

echo "Wrote ${REPO_ROOT}/shim/build/kernel_blob.bin"
