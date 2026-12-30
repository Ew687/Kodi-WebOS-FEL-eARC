#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
KODI_DIR="${ROOT_DIR}/kodi"
OUT_DIR="${ROOT_DIR}/output"
BUILD_DIR="${ROOT_DIR}/build-webos26"
KODI_REPO="https://github.com/Redgrave961/xbmc.git"
KODI_SHA="${KODI_SHA:-fcb9eae8e1cbda6327230b70a2942eafcaed74f5}"

mkdir -p "${OUT_DIR}"

find_toolchain() {
  if [ -n "${TOOLCHAIN_FILE:-}" ] && [ -f "${TOOLCHAIN_FILE}" ]; then
    echo "${TOOLCHAIN_FILE}"
    return 0
  fi

  if [ -d "${ROOT_DIR}/build" ]; then
    local candidate
    candidate="$(find "${ROOT_DIR}/build" -maxdepth 3 -type f -name '*toolchain*.cmake' -print -quit || true)"
    if [ -n "${candidate}" ]; then
      echo "${candidate}"
      return 0
    fi
  fi

  echo ""
}

cmd_setup() {
  rm -rf "${KODI_DIR}"
  git clone --filter=blob:none --no-checkout "${KODI_REPO}" "${KODI_DIR}"
  git -C "${KODI_DIR}" fetch --depth=1 origin "${KODI_SHA}"
  git -C "${KODI_DIR}" checkout --detach FETCH_HEAD

  # Potwierdzenie bazy z TrueHD/eARC
  git -C "${KODI_DIR}" grep -q 'STREAM_TYPE_TRUEHD' -- '*AudioBypassWebOS.cpp'

  # Kopiowanie plików FEL do VideoPlayer
  cp "${ROOT_DIR}/FelProbe.inc" "${ROOT_DIR}/felshvc.c" "${ROOT_DIR}/felshvc.h" \
     "${KODI_DIR}/xbmc/cores/VideoPlayer/"

  # Integracja przez istniejący probe.py (nie nakładać razem z ręcznym kodi-fel.patch)
  python3 "${ROOT_DIR}/probe.py" --kodi-dir "${KODI_DIR}" --webos-version 26

  # Twarda kontrola integracji źródeł FEL przed kompilacją
  grep -Fq 'felshvc.c' "${KODI_DIR}/xbmc/cores/VideoPlayer/CMakeLists.txt"
  grep -Fq 'FelProbe.inc' "${KODI_DIR}/xbmc/cores/VideoPlayer/MediaPipelineWebOS.cpp"
  grep -Fq 'SendFelUnits' "${KODI_DIR}/xbmc/cores/VideoPlayer/MediaPipelineWebOS.cpp"
  git -C "${KODI_DIR}" diff --check

  # Zapisz patch obejmujący także nowe pliki FEL (intent-to-add)
  git -C "${KODI_DIR}" add -N \
    xbmc/cores/VideoPlayer/FelProbe.inc \
    xbmc/cores/VideoPlayer/felshvc.c \
    xbmc/cores/VideoPlayer/felshvc.h
  git -C "${KODI_DIR}" diff > "${OUT_DIR}/kodi-fel.patch"
  test -s "${OUT_DIR}/kodi-fel.patch"
}

cmd_compile() {
  local toolchain
  toolchain="$(find_toolchain)"

  CMAKE_ARGS=(
    -S "${KODI_DIR}"
    -B "${BUILD_DIR}"
    -G Ninja
    -DCMAKE_BUILD_TYPE=Release
    -DAPP_RENDER_SYSTEM=gles
    -DCORE_SYSTEM_NAME=webos
    -DENABLE_INTERNAL_FFMPEG=ON
  )

  if [ -n "${toolchain}" ]; then
    echo "Using TOOLCHAIN_FILE=${toolchain}"
    CMAKE_ARGS+=("-DCMAKE_TOOLCHAIN_FILE=${toolchain}")
  else
    echo "UWAGA: Nie znaleziono pliku toolchaina *.cmake (sprawdź katalog build/ oraz SDK webOS)."
  fi

  cmake "${CMAKE_ARGS[@]}"
  cmake --build "${BUILD_DIR}" --parallel

  FEL_OBJ="$(find "${BUILD_DIR}" -name 'felshvc.c.o' -print -quit || true)"
  KODI_BIN="$(find "${BUILD_DIR}" -type f -name 'kodi.bin' -print -quit || true)"

  test -n "${FEL_OBJ}" && test -s "${FEL_OBJ}"
  test -n "${KODI_BIN}" && test -s "${KODI_BIN}"

  {
    echo "FEL_OBJ=${FEL_OBJ}"
    echo "KODI_BIN=${KODI_BIN}"
    grep -o 'FEL-DIAG\|felshvc' "${KODI_BIN}" | sort -u || true
  } > "${OUT_DIR}/fel-verify.txt"

  grep -q 'FEL-DIAG' "${OUT_DIR}/fel-verify.txt"
}

case "${1:-}" in
  setup)   cmd_setup ;;
  compile) cmd_compile ;;
  *)
    echo "Użycie: $0 {setup|compile}" >&2
    exit 1
    ;;
esac
