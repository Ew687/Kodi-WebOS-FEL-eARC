#!/usr/bin/env bash
set -euo pipefail
root=$PWD
sdk="$HOME/arm-webos-linux-gnueabi_sdk-buildroot"
out="$root/output"
jobs=$(nproc)
case "${1:?expected setup, depends or compile}" in
setup)
sha=$KODI_SHA
mkdir -p "$out"
git init -q kodi
cd kodi
git fetch --depth=1 https://github.com/Redgrave961/xbmc.git "$sha"
git checkout --detach FETCH_HEAD
test "$(git rev-parse HEAD)" = "$sha"
git grep -q 'STREAM_TYPE_TRUEHD' -- '*AudioBypassWebOS.cpp'
sed -i 's/^APP_PACKAGE org.xbmc.kodi$/APP_PACKAGE org.zakugif.kodi.earc/' version.txt
sed -i 's/"title": "@APP_NAME@"/"title": "Kodi eARC Test"/' tools/webOS/packaging/appinfo.json.in
git diff > "$out/branding.patch"
echo "$sha" > "$out/source.txt"
echo '::group::Runner disk space'
df -h "$PWD"
# These SDKs are unused by the ARM webOS build on the ephemeral runner.
if [[ ${GITHUB_ACTIONS:-} == true && ${RUNNER_ENVIRONMENT:-} == github-hosted ]]; then
  sudo rm -rf /usr/share/dotnet /usr/local/lib/android /opt/ghc /usr/local/.ghcup
fi
df -h "$PWD"
df -i "$PWD"
echo '::endgroup::'
echo '::group::Build tools'
sudo apt-get update -qq
sudo apt-get install -y autoconf automake autopoint bison build-essential ccache cmake curl libcurl4-openssl-dev default-jdk flex gawk gettext gperf libtool libtool-bin libssl-dev liblzo2-dev libxml2-utils nasm ninja-build patch pkg-config python3-dev python3-setuptools python3-pip python3-mako python3-six python3-packaging swig unzip wget xz-utils yasm zip zlib1g-dev libncurses-dev texinfo rsync libffi-dev jq
archive="$root/sdk.tar.gz"
if [[ ! -s "$archive" ]]; then
  curl -fLsS --retry 3 https://github.com/openlgtv/buildroot-nc4/releases/download/2026.11-webos/arm-webos-linux-gnueabi_sdk-buildroot-x86_64.tar.gz -o "$archive"
fi
echo "$SDK_SHA256  $archive" | sha256sum --check
sha256sum "$archive" >> "$out/source.txt"
tar -xzf "$archive" -C "$HOME"
"$sdk/relocate-sdk.sh"
"$sdk/bin/arm-webos-linux-gnueabi-g++" --version
echo '::endgroup::'
;;
depends)
cd kodi/tools/depends
./bootstrap
./configure --prefix="$HOME/kodi-deps" --host=arm-webos-linux-gnueabi --with-toolchain="$sdk" --enable-debug=no
if [[ ${DEPS_HIT:-false} != true ]]; then
  make -j"$jobs" || make -j1
  make -C target/nghttp2 all -j"$jobs" || make -C target/nghttp2 all -j1
fi
test -n "$(find "$HOME/kodi-deps/arm-webos-linux-gnueabi-release" -name libnghttp2.a -size +0c -print -quit)"
df -h "$PWD"
;;
compile)
cd kodi
ccache --zero-stats
make -C tools/depends/target/cmakebuildsys CMAKE_EXTRA_ARGUMENTS="-DCMAKE_BUILD_TYPE=Release -DCMAKE_C_COMPILER_LAUNCHER=ccache -DCMAKE_CXX_COMPILER_LAUNCHER=ccache"
cd build
meta=tools/webOS/packaging/appinfo.json
jq -e '.id=="org.zakugif.kodi.earc" and .title=="Kodi eARC Test"' "$meta"
make -j"$jobs"
make strip
cp "$meta" "$out/"
mkdir -p "$root/bundle"
tar -cf "$root/bundle/kodi.tar" -C "$root" output -C "$root/kodi/build/tools/webOS" packaging
;;
*) exit 2 ;;
esac
