#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
KODI_DIR="${ROOT_DIR}/kodi"
OUT_DIR="${ROOT_DIR}/output"
BUILD_DIR="${ROOT_DIR}/build-webos26"
KODI_REPO="https://github.com/Redgrave961/xbmc.git"
KODI_SHA="${KODI_SHA:-fcb9eae8e1cbda6327230b70a2942eafcaed74f5}"
WEBOS_APP_ID="${WEBOS_APP_ID:-org.zakugif.kodi.felprobe26}"
WEBOS_APP_TITLE="${WEBOS_APP_TITLE:-Kodi FEL 26 Test}"
LIBTOOL_BIN="${LIBTOOL:-$(command -v libtool || command -v libtoolize || echo /usr/bin/libtool)}"

mkdir -p "${OUT_DIR}"

find_toolchain() {
  if [ -n "${TOOLCHAIN_FILE:-}" ] && [ -f "${TOOLCHAIN_FILE}" ]; then
    echo "${TOOLCHAIN_FILE}"
    return 0
  fi

  local search_dirs=(
    "${ROOT_DIR}/build"
    "${HOME}/webos-sdk"
    "${HOME}/.webos"
    "${HOME}/ares"
  )

  local dir candidate
  for dir in "${search_dirs[@]}"; do
    if [ -d "${dir}" ]; then
      candidate="$(find "${dir}" -maxdepth 5 -type f -name '*toolchain*.cmake' -print -quit 2>/dev/null || true)"
      if [ -n "${candidate}" ]; then
        echo "${candidate}"
        return 0
      fi
    fi
  done

  echo ""
}

patch_ffmpeg_platform_args() {
  python3 - "${KODI_DIR}" "${BUILD_DIR}" <<'PY'
import pathlib, re, sys

for arg in sys.argv[1:]:
    root = pathlib.Path(arg)
    if not root.exists():
        continue
    for f in root.rglob("*"):
        if not f.is_file() or f.stat().st_size > 8_000_000:
            continue
        if f.suffix not in (".cmake", ".txt", ".sh", ".in", ".ninja") and f.name != "build.ninja":
            continue
        try:
            txt = f.read_text(errors="ignore")
        except Exception:
            continue
        txt2 = txt
        if "CORE_PLATFORM_NAME" in txt2:
            txt2 = re.sub(r'"?-DCORE_PLATFORM_NAME=x11 wayland gbm"?', '"-DCORE_PLATFORM_NAME=x11;wayland;gbm"', txt2)
            txt2 = txt2.replace("CORE_PLATFORM_NAME=x11 wayland gbm", 'CORE_PLATFORM_NAME="x11;wayland;gbm"')
            txt2 = re.sub(r'(-DCORE_PLATFORM_NAME=x11)\s+wayland\s+gbm(?=\s+-DCPU=)', r'\1;wayland;gbm', txt2)
        if txt2 != txt:
            f.write_text(txt2)
PY
}

cmd_setup() {
  if [ ! -d "${KODI_DIR}/.git" ]; then
    rm -rf "${KODI_DIR}"
    git clone --filter=blob:none --no-checkout "${KODI_REPO}" "${KODI_DIR}"
  fi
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

  patch_ffmpeg_platform_args

  CMAKE_ARGS=(
    -S "${KODI_DIR}"
    -B "${BUILD_DIR}"
    -G Ninja
    -DCMAKE_BUILD_TYPE=Release
    -DAPP_RENDER_SYSTEM=gles
    -DCORE_PLATFORM_NAME="x11;wayland;gbm"
    -DENABLE_INTERNAL_FFMPEG=ON
    -DENABLE_INTERNAL_FLATBUFFERS=ON
    -DENABLE_INTERNAL_FSTRCMP=ON
    -DENABLE_INTERNAL_TAGLIB=ON
    -DENABLE_INTERNAL_TINYXML2=ON
    -DENABLE_INTERNAL_SWIG=ON
    -DENABLE_TESTING=OFF
    "-DLIBTOOL=${LIBTOOL_BIN}"
  )

  if [ -n "${toolchain}" ]; then
    echo "Using TOOLCHAIN_FILE=${toolchain}"
    CMAKE_ARGS+=("-DCMAKE_TOOLCHAIN_FILE=${toolchain}")
  else
    echo "UWAGA: Nie znaleziono pliku toolchaina *.cmake (sprawdź katalog build/, ~/webos-sdk oraz ~/.webos)."
  fi

  cmake "${CMAKE_ARGS[@]}"
  patch_ffmpeg_platform_args
  cmake --build "${BUILD_DIR}" --parallel

  FEL_OBJ="$(find "${BUILD_DIR}" -name 'felshvc.c.o' -print -quit || true)"
  KODI_BIN="$(find "${BUILD_DIR}" -type f -name 'kodi.bin' -print -quit || true)"

  test -n "${FEL_OBJ}" && test -s "${FEL_OBJ}"
  test -n "${KODI_BIN}" && test -s "${KODI_BIN}"

  {
    echo "FEL_OBJ=${FEL_OBJ}"
    echo "KODI_BIN=${KODI_BIN}"
    echo "WEBOS_APP_ID=${WEBOS_APP_ID}"
    echo "WEBOS_APP_TITLE=${WEBOS_APP_TITLE}"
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
