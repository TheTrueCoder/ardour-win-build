# Ardour Windows cross-build

Build a 64-bit Windows version of [Ardour](https://ardour.org) inside a
Linux Docker container. No Windows machine, WSL, or MSYS2 install is
needed.

```
make            # builds the image and exports the installer to ./dist
```

The result is `dist/Ardour-<version>-w64-Setup.exe`, a normal NSIS
installer for Windows 10/11.

## How it works

The image is based on **Fedora 45**, whose `mingw64-*` packages provide a
cross GCC toolchain plus a large set of already cross-compiled libraries
(GLib/glibmm, Pango, Cairo, Boost, libxml2, TagLib, libarchive, FFTW, FLAC,
Ogg/Vorbis, libusb, PortAudio, drmingw, ...).

Ardour also needs a handful of audio libraries that Fedora does not
package. `scripts/build-deps.sh` builds those from pinned upstream
sources and installs them into the same mingw64 sysroot:

- LV2 stack: zix, serd, sord, lv2, sratom, lilv
- libsamplerate, libsndfile, liblo, vamp-plugin-sdk, rubberband, aubio
- FFTW 3.3.10 float (Fedora's 3.3.8 lacks `fftwf_make_planner_thread_safe`)
- JACK client headers/import library (from ardour.org's Windows package)

`scripts/build-ardour.sh` then configures Ardour with
`--dist-target=mingw --with-backends=jack,portaudio,dummy --cxx17
--ptformat --optimize` and compiles it. It applies two compatibility
fixes in the container: a tagged-struct tweak to GLib's
`G_DECLARE_FINAL_TYPE` for glibmm-2.4's generated headers, and `bcrypt`
in the mingw link libraries for Boost.UUID.

Finally `scripts/package-ardour.sh` runs Ardour's own
`tools/x-win/package.sh` (lightly patched to skip the commercial/bundled
extras and Debian-specific steps) to produce the NSIS installer
(`mingw-nsis-base` + `mingw32-nsis` provide `makensis` and the x86
stubs).

## Usage

```sh
make                # all of the above, output in ./dist
make deps           # only build the toolchain/deps/source image
make image          # build the full image up to the compiled state
make VERSION=9.10   # build a different Ardour tag
make JOBS=8         # use more parallel compile jobs (default: 4)
```

A full build is CPU-bound and slow (thousands of C++ translation units).
Subsequent runs reuse Docker's build cache for the dependency stack.

If your `docker` does not support `--output type=local` (BuildKit), use:

```sh
docker build --build-arg JOBS=4 --target builder -t ardour-win-builder .
mkdir -p dist
docker run --rm -v "$PWD/dist:/out" --entrypoint /bin/bash \
    ardour-win-builder -c 'cp -v /build/out/*.exe /out/'
```

## GitHub Actions

`.github/workflows/ardour-windows.yml` runs daily (and on manual
dispatch). It:

1. finds the newest stable Ardour tag (numeric `X.Y[.Z]` tags only),
2. checks whether an unexpired `Ardour-<version>-w64-Setup` artifact
   already exists, and skips the build if it does,
3. builds through this repository's Dockerfile with BuildKit/GHA layer
   caching, and
4. uploads `Ardour-<version>-w64-Setup.exe` as an artifact of the run.

Manual runs accept a version override and a `force` input to rebuild an
already-built version. The build job has a 6-hour timeout (the maximum for
standard GitHub-hosted runners); use a larger runner label if a full
first-time compile does not fit.

## Notes

- Verified output: `dist/Ardour-9.11.0-w64-Setup.exe` (about 91 MB),
  containing `bin/Ardour.exe` plus the Ardour DLLs, dependencies and
  shared data.
- The build is an optimized, unsigned source build. Windows SmartScreen
  may warn about an unknown publisher.
- Audio backends: JACK, PortAudio (WASAPI/MME/DirectSound) and the dummy
  backend. ASIO is not built because the ASIO SDK cannot be redistributed.
- The installer does not include JACK itself (same as the official Ardour
  Windows package); install JACK separately if you want the JACK backend.
- Extra third-party content shipped by ardour.org's official installer
  (Harrison plugins, x42 plugin pack, bundled demo media, harvid/xjadeo
  video tools) is not fetched by this build.
- Building takes a while, especially the first time. Re-running `make`
  reuses Docker layer cache for the dependency stack.
