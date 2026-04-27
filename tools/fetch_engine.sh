#!/usr/bin/env bash
# Fetches the Flutter Engine prebuilt embedder artifact pinned in
# third_party/flutter_engine/ENGINE_COMMIT. The artifact is not committed
# to git (~92MB shared library); rerun this after a fresh clone.

set -euo pipefail

REPO_ROOT="$(cd "$(dirname "$0")/.." && pwd)"
DEST="${REPO_ROOT}/third_party/flutter_engine"
COMMIT_FILE="${DEST}/ENGINE_COMMIT"

if [[ ! -f "${COMMIT_FILE}" ]]; then
  echo "Missing ${COMMIT_FILE}" >&2
  exit 1
fi

ENGINE_COMMIT="$(tr -d '[:space:]' < "${COMMIT_FILE}")"
PLATFORM="linux-x64"
URL="https://storage.googleapis.com/flutter_infra_release/flutter/${ENGINE_COMMIT}/${PLATFORM}/${PLATFORM}-embedder.zip"

if [[ -f "${DEST}/libflutter_engine.so" && -f "${DEST}/flutter_embedder.h" ]]; then
  echo "Engine artifacts already present at ${DEST}"
  exit 0
fi

echo "Fetching Flutter Engine ${ENGINE_COMMIT} (${PLATFORM})"
TMP="$(mktemp -t flitR-embedder.XXXXXX.zip)"
trap 'rm -f "${TMP}"' EXIT
curl -fL --progress-bar -o "${TMP}" "${URL}"
unzip -o -q "${TMP}" -d "${DEST}"
echo "Done."
