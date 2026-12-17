#!/usr/bin/env python3
"""Create a container-friendly copy of Ardour's tools/x-win/package.sh.

The upstream script is written for the ardour.org build host. For this
self-contained build we:
  * disable downloads of extra (Harrison/x42) plugins, video tools and
    bundled media, which are not needed for a source build,
  * skip its apt-get call (we run on Fedora and install NSIS beforehand),
  * locate the mingw runtime DLLs with the cross compiler instead of
    Debian's update-alternatives.
"""

import pathlib

src = pathlib.Path("/build/ardour/tools/x-win/package.sh")
dst = pathlib.Path("/build/ardour/tools/x-win/package-local.sh")
s = src.read_text()

for var in ("WITH_HARRISON_LV2", "WITH_GMSYNTH", "WITH_HARVID", "WITH_XJADEO"):
    old = f"{var}=1"
    if old not in s:
        raise SystemExit(f"expected {old!r} in package.sh")
    s = s.replace(old, f"{var}=", 1)

old_apt = 'if [ "$(id -u)" = "0" ]; then'
if old_apt not in s:
    raise SystemExit("expected apt-get guard in package.sh")
s = s.replace(old_apt, "if false; then", 1)

old_media = 'elif test -z "$LIVETRAX" -a -z "$VBM"; then'
if old_media not in s:
    raise SystemExit("expected bundled-media block in package.sh")
s = s.replace(old_media, "elif false; then", 1)

# translations live under share/ardour9/locale in current Ardour
old_locale = "cp -r $PREFIX/share/locale $DESTDIR/share/"
if old_locale not in s:
    raise SystemExit("expected share/locale copy in package.sh")
s = s.replace(
    old_locale,
    'if test -d "$PREFIX/share/locale"; then cp -r $PREFIX/share/locale $DESTDIR/share/; fi',
    1,
)

start = s.index("# TODO use -static-libgcc")
end = s.index("cp -r $PREFIX/share/${LOWERCASE_DIRNAME}", start)
runtime_dlls = """# locate the mingw runtime DLLs with the cross compiler
for dll in libgcc_s_seh-1.dll libstdc++-6.dll libwinpthread-1.dll; do
	f=$(${XPREFIX}-gcc -print-file-name=$dll)
	if test -f "$f"; then
		cp "$f" $DESTDIR/bin/
	fi
done

"""
s = s[:start] + runtime_dlls + s[end:]

dst.write_text(s)
dst.chmod(0o755)
print(f"wrote {dst}")
