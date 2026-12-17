#!/usr/bin/env bash
#
# Build the mingw64 libraries that Fedora does not package but Ardour
# requires (or benefits from): the LV2 stack, sndfile, liblo, vamp-sdk,
# rubberband, libsamplerate, aubio, and the JACK client headers/import lib.
#
# Everything is installed into the mingw64 sysroot so that a single
# pkg-config search path sees Fedora's packages and these builds alike.

set -euo pipefail

MINGW_PREFIX="${MINGW_PREFIX:-/usr/x86_64-w64-mingw32/sys-root/mingw}"
HOST=x86_64-w64-mingw32
JOBS="${JOBS:-$(nproc)}"
SRC=/build/sources
WORK=/build/deps
CROSS_FILE=/build/scripts/mingw-cross.txt

mkdir -p "$SRC" "$WORK" "$MINGW_PREFIX"/{bin,lib/pkgconfig,include}

# Some upstream build scripts (aubio's waf) call `python`, which Fedora
# only provides as python3.
command -v python >/dev/null 2>&1 || ln -sf /usr/bin/python3 /usr/local/bin/python

export CC=${HOST}-gcc
export CXX=${HOST}-g++
export CPP=${HOST}-cpp
export AR=${HOST}-ar
export LD=${HOST}-ld
export NM=${HOST}-nm
export RANLIB=${HOST}-ranlib
export STRIP=${HOST}-strip
export WINDRES=${HOST}-windres
export DLLTOOL=${HOST}-dlltool
export PKG_CONFIG=/usr/bin/pkg-config
export PKG_CONFIG_LIBDIR="$MINGW_PREFIX/lib/pkgconfig:$MINGW_PREFIX/share/pkgconfig"
unset PKG_CONFIG_PATH || true

fetch() {
    local file=$1 url=$2
    if [ ! -s "$SRC/$file" ]; then
        echo "--- fetching $file"
        curl -fL --retry 3 --retry-delay 2 -o "$SRC/$file" "$url"
    fi
}

extract() {
    local file=$1 dir=$2
    rm -rf "$WORK/$dir"
    mkdir -p "$WORK/$dir"
    tar -xf "$SRC/$file" -C "$WORK/$dir" --strip-components=1
}

meson_build() {
    local dir=$1
    shift
    meson setup "$dir/build" "$dir" \
        --cross-file "$CROSS_FILE" \
        --prefix="$MINGW_PREFIX" \
        --libdir=lib \
        --buildtype=release \
        --default-library=shared \
        "$@"
    meson compile -C "$dir/build" -j "$JOBS"
    meson install -C "$dir/build"
}

autotools_build() {
    local dir=$1
    shift
    (
        cd "$dir"
        CFLAGS="${CFLAGS:-} -std=gnu11" \
        CXXFLAGS="${CXXFLAGS:-} -std=gnu++11" \
        ./configure \
            --host="$HOST" \
            --prefix="$MINGW_PREFIX" \
            --enable-shared \
            --disable-static \
            "$@"
        make -j "$JOBS"
        make install
    )
}

cmake_build() {
    local dir=$1
    shift
    cmake -S "$dir" -B "$dir/build" \
        -DCMAKE_SYSTEM_NAME=Windows \
        -DCMAKE_C_COMPILER="${HOST}-gcc" \
        -DCMAKE_CXX_COMPILER="${HOST}-g++" \
        -DCMAKE_RC_COMPILER="${HOST}-windres" \
        -DCMAKE_INSTALL_PREFIX="$MINGW_PREFIX" \
        -DCMAKE_BUILD_TYPE=Release \
        -DCMAKE_POLICY_VERSION_MINIMUM=3.5 \
        -DBUILD_SHARED_LIBS=ON \
        "$@"
    cmake --build "$dir/build" --parallel "$JOBS"
    cmake --install "$dir/build"
}

################################################################################
# LV2 stack
################################################################################

fetch zix-0.4.2.tar.xz https://download.drobilla.net/zix-0.4.2.tar.xz
extract zix-0.4.2.tar.xz zix
meson_build "$WORK/zix" -Dtests=disabled -Ddocs=disabled -Dbenchmarks=disabled

fetch serd-0.30.16.tar.xz https://download.drobilla.net/serd-0.30.16.tar.xz
extract serd-0.30.16.tar.xz serd
meson_build "$WORK/serd" -Dtests=disabled -Dtools=disabled -Ddocs=disabled

fetch sord-0.16.16.tar.xz https://download.drobilla.net/sord-0.16.16.tar.xz
extract sord-0.16.16.tar.xz sord
meson_build "$WORK/sord" -Dtests=disabled -Dtools=disabled -Ddocs=disabled

fetch lv2-1.18.10.tar.gz https://github.com/lv2/lv2/archive/refs/tags/v1.18.10.tar.gz
extract lv2-1.18.10.tar.gz lv2
meson_build "$WORK/lv2" -Dplugins=disabled -Dtests=disabled -Ddocs=disabled

fetch sratom-0.6.14.tar.xz https://download.drobilla.net/sratom-0.6.14.tar.xz
extract sratom-0.6.14.tar.xz sratom
meson_build "$WORK/sratom" -Dtests=disabled -Ddocs=disabled

fetch lilv-0.24.22.tar.xz https://download.drobilla.net/lilv-0.24.22.tar.xz
extract lilv-0.24.22.tar.xz lilv
meson_build "$WORK/lilv" \
    -Dtests=disabled -Dtools=disabled -Ddocs=disabled \
    -Dbindings_cpp=disabled -Dbindings_py=disabled

################################################################################
# Audio libraries
################################################################################

fetch libsamplerate-0.2.2.tar.gz \
    https://archive.ubuntu.com/ubuntu/pool/main/libs/libsamplerate/libsamplerate_0.2.2.orig.tar.gz
extract libsamplerate-0.2.2.tar.gz libsamplerate
cmake_build "$WORK/libsamplerate" \
    -DLIBSAMPLERATE_EXAMPLES=OFF \
    -DBUILD_TESTING=OFF

fetch libsndfile-1.2.2.tar.xz \
    https://github.com/libsndfile/libsndfile/releases/download/1.2.2/libsndfile-1.2.2.tar.xz
extract libsndfile-1.2.2.tar.xz libsndfile
autotools_build "$WORK/libsndfile" --disable-sqlite --disable-test-coverage

fetch liblo-0.32.tar.gz \
    https://archive.ubuntu.com/ubuntu/pool/universe/libl/liblo/liblo_0.32.orig.tar.gz
extract liblo-0.32.tar.gz liblo
CFLAGS="-std=gnu11 -Wno-unused-variable" \
autotools_build "$WORK/liblo" --disable-tests --disable-tools --disable-examples

# Ardour calls fftwf_make_planner_thread_safe(), added in FFTW 3.3.9;
# Fedora's mingw64-fftw is still 3.3.8.
fetch fftw-3.3.10.tar.gz https://fftw.org/fftw-3.3.10.tar.gz
extract fftw-3.3.10.tar.gz fftw
autotools_build "$WORK/fftw" \
    --enable-float --enable-threads --with-combined-threads \
    --disable-fortran --disable-doc --disable-alloca --with-pic

fetch vamp-plugin-sdk-2.10.0.tar.gz \
    https://archive.ubuntu.com/ubuntu/pool/universe/v/vamp-plugin-sdk/vamp-plugin-sdk_2.10.0.orig.tar.gz
extract vamp-plugin-sdk-2.10.0.tar.gz vamp
python3 - <<'PY'
p = "/build/deps/vamp/src/vamp-hostsdk/Window.h"
s = open(p).read()
s = s.replace(
    "#include <cmath>\n",
    "#include <cmath>\n#ifndef M_PI\n#define M_PI 3.14159265358979323846\n#endif\n",
    1,
)
open(p, "w").write(s)
PY
# mingw appends .exe to executables; teach install target about that.
sed -i -e 's/vamp-simple-host$/vamp-simple-host.exe/' \
    -e 's/vamp-rdf-template-generator$/vamp-rdf-template-generator.exe/' \
    "$WORK/vamp/Makefile.in"
(
    cd "$WORK/vamp"
    CFLAGS="-std=gnu11 -O2" CXXFLAGS="-std=gnu++11 -O2" \
        ./configure --host="$HOST" --prefix="$MINGW_PREFIX"
    make -j "$JOBS" sdk
    make install
)
# libdl does not exist on mingw
sed -i 's/ -ldl//' "$MINGW_PREFIX/lib/pkgconfig/vamp-hostsdk.pc"

fetch rubberband-3.3.0.tar.gz \
    https://github.com/breakfastquay/rubberband/archive/refs/tags/v3.3.0.tar.gz
extract rubberband-3.3.0.tar.gz rubberband
meson_build "$WORK/rubberband" \
    -Dc_std=c11 -Dcpp_std=c++17 \
    -Dfft=fftw -Dresampler=libsamplerate \
    -Dvamp=disabled -Dladspa=disabled -Dlv2=disabled \
    -Dcmdline=disabled -Dtests=disabled -Djni=disabled

fetch aubio-0.4.9.tar.bz2 \
    https://archive.ubuntu.com/ubuntu/pool/universe/a/aubio/aubio_0.4.9.orig.tar.bz2
extract aubio-0.4.9.tar.bz2 aubio
# aubio ships an old waf that uses Python APIs removed in 3.12+/3.15
# (`imp`, and legacy `rU` file modes).
python3 - <<'PY'
import pathlib
root = pathlib.Path("/build/deps/aubio/waflib")
for p in root.rglob("*.py"):
    s = p.read_text()
    s = s.replace("'rU'", "'r'").replace('"rU"', '"r"')
    if p.name == "Context.py":
        s = s.replace("import os,re,imp,sys", "import os,re,sys,types")
        s = s.replace("module=imp.new_module(WSCRIPT_FILE)", "module=types.ModuleType(WSCRIPT_FILE)")
    p.write_text(s)

# mingw has neither POSIX strerror_r nor MSVC's strerror_s.
p = pathlib.Path("/build/deps/aubio/src/aubio_priv.h")
s = p.read_text()
old = """#if !defined(_MSC_VER)
#define AUBIO_STRERROR(errno,buf,len) strerror_r(errno, buf, len)
#else
#define AUBIO_STRERROR(errno,buf,len) strerror_s(buf, len, errno)
#endif"""
new = """#if !defined(_MSC_VER) && !defined(_WIN32)
#define AUBIO_STRERROR(errno,buf,len) strerror_r(errno, buf, len)
#elif defined(_MSC_VER)
#define AUBIO_STRERROR(errno,buf,len) strerror_s(buf, len, errno)
#else
#define AUBIO_STRERROR(errno,buf,len) snprintf(buf, len, "%s", strerror(errno))
#endif"""
if old not in s:
    raise SystemExit("aubio_priv.h strerror block not found")
p.write_text(s.replace(old, new, 1))

# never build/execute tests when cross-compiling for Windows
p = pathlib.Path("/build/deps/aubio/wscript")
s = p.read_text()
old = "if bld.options.enable_tests:"
if old not in s:
    raise SystemExit("aubio test guard not found")
p.write_text(s.replace(old, "if False:", 1))
PY
(
    cd "$WORK/aubio"
    CFLAGS="-std=gnu11" CXXFLAGS="-std=gnu++11" \
    python3 ./waf configure \
        --prefix="$MINGW_PREFIX" \
        --libdir="$MINGW_PREFIX/lib" \
        --with-target-platform=win64 \
        --enable-fftw3f \
        --disable-jack \
        --disable-sndfile \
        --disable-avcodec \
        --disable-samplerate \
        --disable-tests \
        --disable-docs \
        --disable-examples
    python3 ./waf build -j "$JOBS" --notests
    python3 ./waf install
)
# aubio's pkg-config file historically omits the FFTW dependency.
sed -i 's| -laubio| -laubio -lfftw3f|' "$MINGW_PREFIX/lib/pkgconfig/aubio.pc"

################################################################################
# JACK client headers and import library (official Ardour Windows package)
################################################################################

fetch jack_win3264.tar.xz https://ardour.org/files/deps/jack_win3264.tar.xz
tar -xf "$SRC/jack_win3264.tar.xz" -C "$MINGW_PREFIX"
rm -f "$MINGW_PREFIX/update_pc_prefix.sh"
(
    cd "$MINGW_PREFIX/lib"
    "$DLLTOOL" -d libjack64.def -D libjack64.dll -l libjack64.dll.a
    "$DLLTOOL" -d libjack.def -D libjack.dll -l libjack.dll.a
)
cat > "$MINGW_PREFIX/lib/pkgconfig/jack.pc" <<EOF
prefix=$MINGW_PREFIX
exec_prefix=\${prefix}
libdir=\${exec_prefix}/lib
includedir=\${prefix}/include

Name: jack
Description: JACK Audio Connection Kit client library
Version: 1.9.10
Libs: -L\${libdir} -ljack64
Cflags: -I\${includedir}
EOF

echo "=== dependency stack installed in $MINGW_PREFIX"
