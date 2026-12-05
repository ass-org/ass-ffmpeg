#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT_DIR="$(cd "${SCRIPT_DIR}/.." && pwd)"
source "${ROOT_DIR}/ffmpeg.version"

WITH_NV_HEADERS=0
if [[ "${1:-}" == "--with-nv-codec-headers" ]]; then
    WITH_NV_HEADERS=1
fi

mkdir -p "${ROOT_DIR}/downloads" "${ROOT_DIR}/build/src"

fetch_file() {
    local url="$1"
    local dest="$2"
    local base
    base="$(basename "${dest}")"

    if [[ -f "${dest}" ]]; then
        return 0
    fi

    echo "[ass-ffmpeg] Downloading ${url}..."
    curl -fsSL -o "${dest}" "${url}"
}

TARBALL="${ROOT_DIR}/downloads/ffmpeg-${FFMPEG_VERSION}.tar.xz"
SRC_DIR="${ROOT_DIR}/build/src/ffmpeg-${FFMPEG_VERSION}"
fetch_file "${FFMPEG_URL}" "${TARBALL}"

if [[ ! -d "${SRC_DIR}" ]]; then
    echo "[ass-ffmpeg] Extracting ffmpeg-${FFMPEG_VERSION}..."
    tar -xf "${TARBALL}" -C "${ROOT_DIR}/build/src"
fi

if [[ "${WITH_NV_HEADERS}" -eq 1 ]]; then
    NV_TARBALL="${ROOT_DIR}/downloads/nv-codec-headers-${NV_CODEC_HEADERS_TAG}.tar.gz"
    NV_DIR="${ROOT_DIR}/build/src/nv-codec-headers-${NV_CODEC_HEADERS_TAG}"
    fetch_file "${NV_CODEC_HEADERS_URL}" "${NV_TARBALL}"
    if [[ ! -d "${NV_DIR}" ]]; then
        echo "[ass-ffmpeg] Extracting nv-codec-headers-${NV_CODEC_HEADERS_TAG}..."
        tar -xzf "${NV_TARBALL}" -C "${ROOT_DIR}/build/src"
    fi
fi

echo "[ass-ffmpeg] Sources ready in ${SRC_DIR}"
