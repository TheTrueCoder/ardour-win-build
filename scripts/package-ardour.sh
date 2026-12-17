#!/usr/bin/env bash
#
# Package the compiled Ardour tree into a Windows NSIS installer using
# Ardour's own tools/x-win/package.sh (lightly patched for this container).

set -euo pipefail

MINGW_PREFIX="${MINGW_PREFIX:-/usr/x86_64-w64-mingw32/sys-root/mingw}"
HOST=x86_64-w64-mingw32
JOBS="${JOBS:-$(nproc)}"

cd /build/ardour

# Ardour's package.sh defaults to a 32-bit (i686) build and an
# /home/ardour prefix; point it at the 64-bit target and our sysroot.
export XARCH=x86_64
export ROOT=/build
export PREFIX="$MINGW_PREFIX"

export CC=${HOST}-gcc
export CXX=${HOST}-g++
export AR=${HOST}-ar
export LD=${HOST}-ld
export NM=${HOST}-nm
export RANLIB=${HOST}-ranlib
export STRIP=${HOST}-strip
export WINRC=${HOST}-windres
export WINDRES=${HOST}-windres
export PKG_CONFIG=/usr/bin/pkg-config
export PKG_CONFIG_LIBDIR="$MINGW_PREFIX/lib/pkgconfig:$MINGW_PREFIX/share/pkgconfig"
unset PKG_CONFIG_PATH || true

python3 /build/scripts/patch-package.py

mkdir -p /build/tmp /build/sources /build/out
export TMPDIR=/build/tmp
export SRCCACHE=/build/sources
export MAKEFLAGS="-j${JOBS}"
# zlib compression: much faster than solid LZMA, still a normal installer.
export QUICKZIP=1

bash tools/x-win/package-local.sh

cp -v /build/tmp/Ardour-*-Setup.exe /build/out/
