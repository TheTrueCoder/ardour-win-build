#!/usr/bin/env bash
#
# Configure and compile Ardour for 64-bit Windows with the mingw64
# cross toolchain. The dependency stack lives in the mingw64 sysroot.

set -euo pipefail

MINGW_PREFIX="${MINGW_PREFIX:-/usr/x86_64-w64-mingw32/sys-root/mingw}"
HOST=x86_64-w64-mingw32
JOBS="${JOBS:-$(nproc)}"

cd /build/ardour
test -f gtk2_ardour/wscript

# GLib's G_DECLARE_FINAL_TYPE defines the *Class type as an anonymous struct,
# while glibmm-2.4's generated headers alias it as `struct _XClass`. Give the
# struct a tag so the two declarations agree.
python3 - <<'PY'
import pathlib
p = pathlib.Path(
    "/usr/x86_64-w64-mingw32/sys-root/mingw/include/glib-2.0/gobject/gtype.h"
)
s = p.read_text()
old = "typedef struct { ParentName##Class parent_class; } ModuleObjName##Class;"
new = (
    "typedef struct _##ModuleObjName##Class { ParentName##Class parent_class; } "
    "ModuleObjName##Class;"
)
if old in s:
    p.write_text(s.replace(old, new, 1))
elif new not in s:
    raise SystemExit("G_DECLARE_FINAL_TYPE macro not found")
PY

# Boost.UUID on Windows uses the BCrypt API; make sure it is linked.
python3 - <<'PY'
import pathlib
p = pathlib.Path("/build/ardour/wscript")
s = p.read_text()
marker = "conf.env.append_value('LIB', 'bcrypt')"
if marker not in s:
    old = "        conf.env.append_value('LIB', 'dbghelp')\n"
    if old not in s:
        raise SystemExit("mingw LIB block not found in wscript")
    p.write_text(s.replace(old, old + "        " + marker + "\n", 1))
PY

export CC=${HOST}-gcc
export CXX=${HOST}-g++
export CPP=${HOST}-cpp
export AR=${HOST}-ar
export LD=${HOST}-ld
export NM=${HOST}-nm
export AS=${HOST}-as
export RANLIB=${HOST}-ranlib
export STRIP=${HOST}-strip
export WINRC=${HOST}-windres
export WINDRES=${HOST}-windres
export DLLTOOL=${HOST}-dlltool
export PKG_CONFIG=/usr/bin/pkg-config
export PKG_CONFIG_LIBDIR="$MINGW_PREFIX/lib/pkgconfig:$MINGW_PREFIX/share/pkgconfig"
unset PKG_CONFIG_PATH || true

./waf configure \
    --dist-target=mingw \
    --prefix="$MINGW_PREFIX" \
    --libdir=lib \
    --ptformat \
    --with-backends=jack,portaudio,dummy \
    --cxx17 \
    --optimize

./waf build -j "$JOBS"
./waf i18n
