#!/bin/bash
set -euo pipefail

# Build static C libraries for AnyZip (universal: arm64 + x86_64)
# Usage: ./Scripts/build-clibs.sh

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
PROJECT_DIR="$(dirname "$SCRIPT_DIR")"
CLIBS_DIR="$PROJECT_DIR/CLibs"
SRC_DIR="$CLIBS_DIR/src"
LIB_DIR="$CLIBS_DIR/lib"
INCLUDE_DIR="$CLIBS_DIR/include"

MACOS_MIN="14.0"
NPROC=$(sysctl -n hw.ncpu)

mkdir -p "$SRC_DIR" "$LIB_DIR" "$INCLUDE_DIR"

echo "=== Building C libraries for AnyZip ==="

# ---- libarchive ----
LIBARCHIVE_VERSION="3.7.7"
LIBARCHIVE_URL="https://github.com/libarchive/libarchive/releases/download/v${LIBARCHIVE_VERSION}/libarchive-${LIBARCHIVE_VERSION}.tar.xz"

if [ ! -f "$LIB_DIR/libarchive.a" ]; then
    echo "--- Building libarchive ${LIBARCHIVE_VERSION} ---"
    cd "$SRC_DIR"

    if [ ! -d "libarchive-${LIBARCHIVE_VERSION}" ]; then
        curl -L "$LIBARCHIVE_URL" -o libarchive.tar.xz
        tar xf libarchive.tar.xz
        rm libarchive.tar.xz
    fi

    build_libarchive() {
        local arch=$1
        local build_dir="$SRC_DIR/libarchive-build-${arch}"
        mkdir -p "$build_dir" && cd "$build_dir"

        # Everything off except what macOS itself ships (zlib, bz2, lzma, iconv).
        # cmake otherwise autodetects whatever Homebrew happens to have installed
        # and emits references to zstd/lz4/libxml2 that nothing links — and that
        # even a successful local link would only satisfy from /opt/homebrew,
        # which is not present on a user's machine. The app ships static.
        cmake "../libarchive-${LIBARCHIVE_VERSION}" \
            -DCMAKE_BUILD_TYPE=Release \
            -DCMAKE_POLICY_VERSION_MINIMUM=3.5 \
            -DCMAKE_OSX_ARCHITECTURES="$arch" \
            -DCMAKE_OSX_DEPLOYMENT_TARGET="$MACOS_MIN" \
            -DENABLE_TEST=OFF \
            -DENABLE_TAR=OFF \
            -DENABLE_CPIO=OFF \
            -DENABLE_CAT=OFF \
            -DENABLE_UNZIP=OFF \
            -DENABLE_ZSTD=OFF \
            -DENABLE_LZ4=OFF \
            -DENABLE_LIBXML2=OFF \
            -DENABLE_EXPAT=OFF \
            -DENABLE_OPENSSL=OFF \
            -DENABLE_LIBB2=OFF \
            -DENABLE_NETTLE=OFF \
            -DENABLE_PCREPOSIX=OFF \
            -DENABLE_PCRE2POSIX=OFF \
            -DBUILD_SHARED_LIBS=OFF

        cmake --build . --parallel "$NPROC"
    }

    build_libarchive arm64
    build_libarchive x86_64

    lipo -create \
        "$SRC_DIR/libarchive-build-arm64/libarchive/libarchive.a" \
        "$SRC_DIR/libarchive-build-x86_64/libarchive/libarchive.a" \
        -output "$LIB_DIR/libarchive.a"

    cp "$SRC_DIR/libarchive-${LIBARCHIVE_VERSION}/libarchive/archive.h" "$INCLUDE_DIR/"
    cp "$SRC_DIR/libarchive-${LIBARCHIVE_VERSION}/libarchive/archive_entry.h" "$INCLUDE_DIR/"

    echo "libarchive: OK"
else
    echo "libarchive: already built, skipping"
fi

# ---- unrar ----
UNRAR_VERSION="7.1.3"
UNRAR_URL="https://www.rarlab.com/rar/unrarsrc-${UNRAR_VERSION}.tar.gz"

if [ ! -f "$LIB_DIR/libunrar.a" ]; then
    echo "--- Building unrar ${UNRAR_VERSION} ---"
    cd "$SRC_DIR"

    if [ ! -d "unrar" ]; then
        curl -L "$UNRAR_URL" -o unrar.tar.gz
        tar xf unrar.tar.gz
        rm unrar.tar.gz
    fi

    build_unrar() {
        local arch=$1
        cd "$SRC_DIR/unrar"
        make clean 2>/dev/null || true
        make lib \
            CXX="clang++ -arch $arch -mmacosx-version-min=$MACOS_MIN" \
            CXXFLAGS="-std=c++14 -O2 -DSILENT -DRARDLL" \
            -j"$NPROC"
        cp libunrar.a "$LIB_DIR/libunrar-${arch}.a"
    }

    build_unrar arm64
    build_unrar x86_64

    lipo -create \
        "$LIB_DIR/libunrar-arm64.a" \
        "$LIB_DIR/libunrar-x86_64.a" \
        -output "$LIB_DIR/libunrar.a"

    rm -f "$LIB_DIR/libunrar-arm64.a" "$LIB_DIR/libunrar-x86_64.a"

    mkdir -p "$INCLUDE_DIR/unrar"
    cp "$SRC_DIR/unrar/dll.hpp" "$INCLUDE_DIR/unrar/"
    cp "$SRC_DIR/unrar/raros.hpp" "$INCLUDE_DIR/unrar/"
    cp "$SRC_DIR/unrar/rartypes.hpp" "$INCLUDE_DIR/unrar/"

    echo "unrar: OK"
else
    echo "unrar: already built, skipping"
fi

echo ""
echo "=== All libraries built ==="
echo "Static libs:  $LIB_DIR/"
ls -la "$LIB_DIR/"*.a 2>/dev/null
echo "Headers:      $INCLUDE_DIR/"
ls "$INCLUDE_DIR/" 2>/dev/null
