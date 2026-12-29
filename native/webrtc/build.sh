#!/usr/bin/env sh
set -eu
ROOT=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
BUILD_DIR=${BUILD_DIR:-"$ROOT/build"}
: "${LIBDATACHANNEL_ROOT:?Set LIBDATACHANNEL_ROOT to the libdatachannel install prefix}"
: "${LUAJIT_ROOT:?Set LUAJIT_ROOT to the LuaJIT install prefix}"
cmake -S "$ROOT" -B "$BUILD_DIR" -G Ninja -DCMAKE_BUILD_TYPE=Release -DLIBDATACHANNEL_ROOT="$LIBDATACHANNEL_ROOT" -DLUAJIT_ROOT="$LUAJIT_ROOT"
cmake --build "$BUILD_DIR" --parallel
cmake --install "$BUILD_DIR" --prefix "${INSTALL_PREFIX:-$ROOT/dist}"
printf '\nBuilt module files:\n'
find "${INSTALL_PREFIX:-$ROOT/dist}" -type f -name 'webrtc_native*' -print
