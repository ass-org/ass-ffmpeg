#!/usr/bin/env bash
# This file is part of ASS.
#
# ASS is free software: you can redistribute it and/or modify it under the terms of the Affero GNU
# General Public License as published by the Free Software Foundation, either version 3 of the
# License, or (at your option) any later version.
#
# ASS is distributed in the hope that it will be useful, but WITHOUT ANY WARRANTY; without even
# the implied warranty of MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE. See the Affero GNU
# General Public License for more details.
#
# You should have received a copy of the Affero GNU General Public License along with ASS.
# If not, see <https://www.gnu.org/licenses/>
#
# Copyright 2026 ludolpif <ludolpif@ass-project.org> and ASS contributors.

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT_DIR="$(cd "${SCRIPT_DIR}/.." && pwd)"
source "${ROOT_DIR}/ffmpeg.version"
source "${SCRIPT_DIR}/common.sh"

PREFIX="${ROOT_DIR}/build/stage"
ARCH="$(uname -m)"

for arg in "$@"; do
    case "$arg" in
        --prefix=*) PREFIX="${arg#*=}" ;;
        --arch=*)   ARCH="${arg#*=}" ;;
        *) echo "Unknown argument: $arg"; exit 1 ;;
    esac
done


SRC_DIR="${ROOT_DIR}/build/src/ffmpeg-${FFMPEG_VERSION}"
NV_DIR="${ROOT_DIR}/build/src/nv-codec-headers-${NV_CODEC_HEADERS_TAG}"
BUILD_DIR="${ROOT_DIR}/build/linux-${ARCH}"
if [[ -d "${BUILD_DIR}" ]] && [[ "$(cat "${BUILD_DIR}/.ffmpeg-version" 2>/dev/null || true)" != "${FFMPEG_VERSION}" ]]; then
    rm -rf "${BUILD_DIR}"
fi
NV_PREFIX="${BUILD_DIR}/nvcodec-prefix"
mkdir -p "${BUILD_DIR}" "${NV_PREFIX}" "${PREFIX}"
printf '%s\n' "${FFMPEG_VERSION}" > "${BUILD_DIR}/.ffmpeg-version"

make -C "${NV_DIR}" PREFIX="${NV_PREFIX}" install
export PKG_CONFIG_PATH="${NV_PREFIX}/lib/pkgconfig:${PKG_CONFIG_PATH:-}"

ASM_FLAGS=()
if ! command -v nasm >/dev/null 2>&1 && ! command -v yasm >/dev/null 2>&1; then
    ASM_FLAGS+=(--disable-x86asm)
fi

HW_FLAGS=(--enable-ffnvcodec --enable-nvenc)
ENCODERS="h264_nvenc,hevc_nvenc,av1_nvenc"

if command -v pkg-config >/dev/null 2>&1 && pkg-config --exists libva libva-drm; then
    HW_FLAGS+=(--enable-vaapi)
    ENCODERS="${ENCODERS},h264_vaapi,hevc_vaapi,av1_vaapi"
fi

if command -v pkg-config >/dev/null 2>&1; then
    if pkg-config --exists openssl; then
        HW_FLAGS+=(--enable-openssl --enable-version3)
    elif pkg-config --exists gnutls; then
        HW_FLAGS+=(--enable-gnutls)
    fi
    if pkg-config --exists x264; then
        HW_FLAGS+=(--enable-gpl --enable-libx264)
        ENCODERS="${ENCODERS},libx264"
    fi
fi

(
    cd "${BUILD_DIR}"
    "${SRC_DIR}/configure" \
        --prefix="${PREFIX}" \
        --arch="${ARCH}" \
        --extra-cflags="-fno-omit-frame-pointer" \
        "${FFMPEG_COMMON_FLAGS[@]}" \
        "${ASM_FLAGS[@]}" \
        "${HW_FLAGS[@]}" \
        --enable-encoder="${ENCODERS}"
)
printf '\nLDFLAGS += -Wl,-z,origin -Wl,-rpath,'\''$$$$ORIGIN'\''\n' >> "${BUILD_DIR}/ffbuild/config.mak"

NCPU="$(nproc 2>/dev/null || echo 4)"
make -C "${BUILD_DIR}" -j"${NCPU}"
make -C "${BUILD_DIR}" install
echo "[ass-ffmpeg] Done! Installed to ${PREFIX}"
