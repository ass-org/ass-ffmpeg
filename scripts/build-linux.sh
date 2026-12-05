#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT_DIR="$(cd "${SCRIPT_DIR}/.." && pwd)"
source "${ROOT_DIR}/ffmpeg.version"
source "${SCRIPT_DIR}/common.sh"

PREFIX="${ROOT_DIR}/../ass/external/linux64/ffmpeg"
ARCH="$(uname -m)"

for arg in "$@"; do
    case "$arg" in
        --prefix=*) PREFIX="${arg#*=}" ;;
        --arch=*)   ARCH="${arg#*=}" ;;
        *) echo "Unknown argument: $arg"; exit 1 ;;
    esac
done

"${SCRIPT_DIR}/fetch-ffmpeg.sh" --with-nv-codec-headers

SRC_DIR="${ROOT_DIR}/build/src/ffmpeg-${FFMPEG_VERSION}"
NV_DIR="${ROOT_DIR}/build/src/nv-codec-headers-${NV_CODEC_HEADERS_TAG}"
BUILD_DIR="${ROOT_DIR}/build/linux-${ARCH}"
if [[ -d "${BUILD_DIR}" ]] && [[ "$(cat "${BUILD_DIR}/.ffmpeg-version" 2>/dev/null || true)" != "${FFMPEG_VERSION}" ]]; then
    echo "[ass-ffmpeg] FFmpeg version changed -> cleaning ${BUILD_DIR}..."
    rm -rf "${BUILD_DIR}"
fi
NV_PREFIX="${BUILD_DIR}/nvcodec-prefix"
mkdir -p "${BUILD_DIR}" "${NV_PREFIX}" "${PREFIX}"
printf '%s\n' "${FFMPEG_VERSION}" > "${BUILD_DIR}/.ffmpeg-version"

# Stage nv-codec-headers locally so pkg-config finds ffnvcodec without root install
make -C "${NV_DIR}" PREFIX="${NV_PREFIX}" install
export PKG_CONFIG_PATH="${NV_PREFIX}/lib/pkgconfig:${PKG_CONFIG_PATH:-}"

ASM_FLAGS=()
if ! command -v nasm >/dev/null 2>&1 && ! command -v yasm >/dev/null 2>&1; then
    echo "[ass-ffmpeg] nasm/yasm not found, passing --disable-x86asm"
    ASM_FLAGS+=(--disable-x86asm)
fi

HW_FLAGS=(
    --enable-ffnvcodec
    --enable-nvenc
)
ENCODERS="h264_nvenc,hevc_nvenc,av1_nvenc"

if command -v pkg-config >/dev/null 2>&1 && pkg-config --exists libva libva-drm; then
    echo "[ass-ffmpeg] libva detected: enabling VA-API H.264/HEVC/AV1 hardware encoders"
    HW_FLAGS+=(--enable-vaapi)
    ENCODERS="${ENCODERS},h264_vaapi,hevc_vaapi,av1_vaapi"
fi

if command -v pkg-config >/dev/null 2>&1; then
    if pkg-config --exists openssl; then
        echo "[ass-ffmpeg] openssl detected: enabling RTMPS/TLS (--enable-version3)"
        HW_FLAGS+=(--enable-openssl --enable-version3)
    elif pkg-config --exists gnutls; then
        echo "[ass-ffmpeg] gnutls detected: enabling RTMPS/TLS"
        HW_FLAGS+=(--enable-gnutls)
    fi
    if pkg-config --exists x264; then
        echo "[ass-ffmpeg] x264 detected: enabling GPL CPU H.264 encoder (libx264, AGPLv3-compatible)"
        HW_FLAGS+=(--enable-gpl --enable-libx264)
        ENCODERS="${ENCODERS},libx264"
    fi
fi

echo "[ass-ffmpeg] Configuring FFmpeg ${FFMPEG_VERSION} for Linux (${ARCH}) -> ${PREFIX}"
(
    cd "${BUILD_DIR}"
    "${SRC_DIR}/configure" \
        --prefix="${PREFIX}" \
        --arch="${ARCH}" \
        "${FFMPEG_COMMON_FLAGS[@]}" \
        "${ASM_FLAGS[@]}" \
        "${HW_FLAGS[@]}" \
        --enable-encoder="${ENCODERS}"
)
# Ensure make's $(eval) + recipe double-expansion passes literal $ORIGIN to the linker
printf '\nLDFLAGS += -Wl,-z,origin -Wl,-rpath,'\''$$$$ORIGIN'\''\n' >> "${BUILD_DIR}/ffbuild/config.mak"

NCPU="$(nproc 2>/dev/null || echo 4)"
echo "[ass-ffmpeg] Building with ${NCPU} jobs..."
make -C "${BUILD_DIR}" -j"${NCPU}"
make -C "${BUILD_DIR}" install

echo "[ass-ffmpeg] Done! Installed to ${PREFIX}"
