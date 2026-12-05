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

verify_sha256() {
    local file="$1"
    local expected="${2:-}"
    if [[ -z "${expected}" ]]; then
        return 0
    fi
    local actual=""
    if command -v sha256sum >/dev/null 2>&1; then
        actual="$(sha256sum "${file}" | awk '{print $1}')"
    elif command -v shasum >/dev/null 2>&1; then
        actual="$(shasum -a 256 "${file}" | awk '{print $1}')"
    else
        echo "[ass-ffmpeg] ERROR: neither sha256sum nor shasum found to verify ${file}" >&2
        exit 1
    fi
    local actual_lc expected_lc
    actual_lc="$(printf '%s' "${actual}" | tr '[:upper:]' '[:lower:]')"
    expected_lc="$(printf '%s' "${expected}" | tr '[:upper:]' '[:lower:]')"
    if [[ "${actual_lc}" != "${expected_lc}" ]]; then
        echo "[ass-ffmpeg] SHA-256 mismatch for $(basename "${file}"): expected ${expected}, got ${actual}" >&2
        exit 1
    fi
}

fetch_file() {
    local url="$1"
    local dest="$2"
    local sha256="${3:-}"
    if [[ -f "${dest}" ]]; then
        verify_sha256 "${dest}" "${sha256}"
        return 0
    fi
    local tmp_dest
    tmp_dest="$(dirname "${dest}")/unverified-$(basename "${dest}")"
    echo "[ass-ffmpeg] Downloading ${url}..."
    if ! curl -fsSL -o "${tmp_dest}" "${url}"; then
        rm -f "${tmp_dest}"
        exit 1
    fi
    if ! verify_sha256 "${tmp_dest}" "${sha256}"; then
        rm -f "${tmp_dest}"
        exit 1
    fi
    mv -f "${tmp_dest}" "${dest}"
}

TARBALL="${ROOT_DIR}/downloads/ffmpeg-${FFMPEG_VERSION}.tar.xz"
SRC_DIR="${ROOT_DIR}/build/src/ffmpeg-${FFMPEG_VERSION}"
fetch_file "${FFMPEG_URL}" "${TARBALL}" "${FFMPEG_SHA256:-}"

if [[ ! -d "${SRC_DIR}" ]]; then
    echo "[ass-ffmpeg] Extracting ffmpeg-${FFMPEG_VERSION}..."
    tar -xf "${TARBALL}" -C "${ROOT_DIR}/build/src"
fi

if [[ "${WITH_NV_HEADERS}" -eq 1 ]]; then
    NV_TARBALL="${ROOT_DIR}/downloads/nv-codec-headers-${NV_CODEC_HEADERS_TAG}.tar.gz"
    NV_DIR="${ROOT_DIR}/build/src/nv-codec-headers-${NV_CODEC_HEADERS_TAG}"
    fetch_file "${NV_CODEC_HEADERS_URL}" "${NV_TARBALL}" "${NV_CODEC_HEADERS_SHA256:-}"
    if [[ ! -d "${NV_DIR}" ]]; then
        echo "[ass-ffmpeg] Extracting nv-codec-headers-${NV_CODEC_HEADERS_TAG}..."
        tar -xzf "${NV_TARBALL}" -C "${ROOT_DIR}/build/src"
    fi
fi

echo "[ass-ffmpeg] Sources ready in ${SRC_DIR}"
