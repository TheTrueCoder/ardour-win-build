# syntax=docker/dockerfile:1.7

# Cross-compile Ardour for 64-bit Windows from a Linux container.
#
# The target is x86_64-w64-mingw32 (GCC, posix threads). Fedora provides
# a large set of prebuilt mingw64 libraries; the few audio libraries that
# Fedora does not package are built from source by scripts/build-deps.sh.

FROM fedora:45 AS deps

ARG ARDOUR_VERSION=9.11
ARG JOBS=4

ENV LANG=C.UTF-8 \
    ARDOUR_VERSION=${ARDOUR_VERSION} \
    JOBS=${JOBS} \
    MINGW_SYSROOT=/usr/x86_64-w64-mingw32/sys-root \
    MINGW_PREFIX=/usr/x86_64-w64-mingw32/sys-root/mingw

# Host build tools + mingw64 cross toolchain + cross-compiled libraries.
RUN dnf -y install --setopt=install_weak_deps=False \
        make cmake ninja-build meson pkgconf-pkg-config \
        gcc gcc-c++ autoconf automake libtool gettext gettext-devel \
        git curl wget tar xz bzip2 patch zip unzip rsync file which \
        perl python3 \
        mingw-nsis-base mingw32-nsis \
        mingw64-gcc mingw64-gcc-c++ mingw64-binutils \
        mingw64-crt mingw64-headers mingw64-winpthreads \
        mingw64-glib2 mingw64-glibmm24 mingw64-cairomm mingw64-pangomm \
        mingw64-libsigc++20 mingw64-libxml2 mingw64-boost \
        mingw64-libarchive mingw64-curl mingw64-taglib \
        mingw64-fftw mingw64-flac mingw64-libogg mingw64-libvorbis \
        mingw64-opus mingw64-libpng mingw64-libjpeg-turbo mingw64-pixman \
        mingw64-freetype mingw64-fontconfig mingw64-harfbuzz \
        mingw64-fribidi mingw64-expat mingw64-zlib mingw64-libusb1 \
        mingw64-portaudio mingw64-drmingw-devel mingw64-gettext \
        mingw64-hidapi mingw64-readline mingw64-termcap mingw64-openssl \
        mingw64-libwebp mingw64-libtheora mingw64-libgnurx \
        mingw64-libxslt mingw64-lcms2 mingw64-wavpack mingw64-sqlite \
    && dnf clean all

# Libraries missing from Fedora's mingw64 package set.
COPY scripts/mingw-cross.txt scripts/build-deps.sh /build/scripts/
RUN --mount=type=cache,target=/build/sources \
    bash /build/scripts/build-deps.sh

# Ardour itself.
RUN git clone --depth 1 --branch "${ARDOUR_VERSION}" \
        https://github.com/Ardour/ardour.git /build/ardour

# Compile and package. Kept as separate stages/layers so the dependency
# image can be reused for incremental builds.
FROM deps AS builder
COPY scripts/build-ardour.sh /build/scripts/
RUN bash /build/scripts/build-ardour.sh
COPY scripts/package-ardour.sh scripts/patch-package.py /build/scripts/
RUN bash /build/scripts/package-ardour.sh

# Export stage: `docker build --target export --output type=local,dest=dist .`
FROM scratch AS export
COPY --from=builder /build/out/ /
