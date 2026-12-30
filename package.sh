#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
OUT_DIR="${ROOT_DIR}/output"
STAGE_DIR="${ROOT_DIR}/pkg-stage-webos26"
SUFFIX="${VERSION_SUFFIX:-fel26}"

test -s "${OUT_DIR}/fel-verify.txt"
grep -q 'FEL-DIAG' "${OUT_DIR}/fel-verify.txt"

rm -rf "${STAGE_DIR}"
mkdir -p "${STAGE_DIR}"

cp -a "${OUT_DIR}/fel-verify.txt" "${STAGE_DIR}/"

# Jeśli używasz ares-package, podmień katalog appinfo/manifest na własny z unikalnym id/version
if command -v ares-package >/dev/null 2>&1 && [ -d "${ROOT_DIR}/appinfo-webos26" ]; then
  ares-package "${STAGE_DIR}" -o "${OUT_DIR}"
  ls -la "${OUT_DIR}"/*.ipk
else
  tar -czf "${OUT_DIR}/kodi-webos26-${SUFFIX}.tar.gz" -C "${STAGE_DIR}" .
  echo "Brak ares-package lub appinfo-webos26 — zapisano paczkę testową ${OUT_DIR}/kodi-webos26-${SUFFIX}.tar.gz"
fi
