#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT_DIR="$(cd "${SCRIPT_DIR}/.." && pwd)"
source "${ROOT_DIR}/ffmpeg.version"
source "${SCRIPT_DIR}/common.sh"

PREFIX="${ROOT_DIR}/../ass/external/macos/ffmpeg"
ARCH="universal"

for arg in "$@"; do
    case "$arg" in
        --prefix=*) PREFIX="${arg#*=}" ;;
        --arch=*)   ARCH="${arg#*=}" ;;
        *) echo "Unknown argument: $arg"; exit 1 ;;
    esac
done

"${SCRIPT_DIR}/fetch-ffmpeg.sh"

SRC_DIR="${ROOT_DIR}/build/src/ffmpeg-${FFMPEG_VERSION}"
NCPU="$(sysctl -n hw.ncpu 2>/dev/null || echo 4)"

build_single_arch() {
    local target_arch="$1"
    local install_dir="$2"
    local build_dir="${ROOT_DIR}/build/macos-${target_arch}"
    local host_arch
    host_arch="$(uname -m)"

    if [[ -d "${build_dir}" ]] && [[ "$(cat "${build_dir}/.ffmpeg-version" 2>/dev/null || true)" != "${FFMPEG_VERSION}" ]]; then
        echo "[ass-ffmpeg] FFmpeg version changed -> cleaning ${build_dir}..."
        rm -rf "${build_dir}"
    fi
    mkdir -p "${build_dir}" "${install_dir}"
    printf '%s\n' "${FFMPEG_VERSION}" > "${build_dir}/.ffmpeg-version"

    local asm_flags=()
    local cross_flags=()
    if [[ "${target_arch}" == "x86_64" ]]; then
        if ! command -v nasm >/dev/null 2>&1 && ! command -v yasm >/dev/null 2>&1; then
            echo "[ass-ffmpeg] nasm/yasm not found, passing --disable-x86asm"
            asm_flags+=(--disable-x86asm)
        fi
    fi
    if [[ "${target_arch}" != "${host_arch}" ]]; then
        cross_flags+=(--enable-cross-compile --target-os=darwin)
    fi

    local extra_cflags="-arch ${target_arch} -mmacosx-version-min=12.0"
    local extra_ldflags="-arch ${target_arch} -mmacosx-version-min=12.0"

    echo "[ass-ffmpeg] Configuring FFmpeg ${FFMPEG_VERSION} for macOS (${target_arch}) -> ${install_dir}"
    (
        cd "${build_dir}"
        "${SRC_DIR}/configure" \
            --prefix="${install_dir}" \
            --arch="${target_arch}" \
            ${cross_flags[@]+"${cross_flags[@]}"} \
            --cc="clang" \
            --extra-cflags="${extra_cflags}" \
            --extra-ldflags="${extra_ldflags}" \
            "${FFMPEG_COMMON_FLAGS[@]}" \
            ${asm_flags[@]+"${asm_flags[@]}"} \
            --enable-videotoolbox \
            --enable-securetransport \
            --enable-encoder=h264_videotoolbox,hevc_videotoolbox
    )

    echo "[ass-ffmpeg] Building (${target_arch}) with ${NCPU} jobs..."
    make -C "${build_dir}" -j"${NCPU}"
    make -C "${build_dir}" install
}

if [[ "${ARCH}" == "universal" ]]; then
    STAGE_X64="${ROOT_DIR}/build/stage-macos-x86_64"
    STAGE_ARM="${ROOT_DIR}/build/stage-macos-arm64"
    rm -rf "${STAGE_X64}" "${STAGE_ARM}"
    build_single_arch "x86_64" "${STAGE_X64}"
    build_single_arch "arm64" "${STAGE_ARM}"

    rm -rf "${PREFIX}/lib" "${PREFIX}/include"
    mkdir -p "${PREFIX}/lib" "${PREFIX}/include"
    cp -R "${STAGE_X64}/include/"* "${PREFIX}/include/"

    # Copy symlinks and lipo-merge real dylibs
    for entry in "${STAGE_X64}/lib"/*.dylib; do
        base="$(basename "${entry}")"
        if [[ -L "${entry}" ]]; then
            cp -P "${entry}" "${PREFIX}/lib/${base}"
        elif [[ -f "${entry}" ]]; then
            lipo -create "${STAGE_X64}/lib/${base}" "${STAGE_ARM}/lib/${base}" -output "${PREFIX}/lib/${base}"
        fi
    done
    if [[ -d "${STAGE_X64}/lib/pkgconfig" ]]; then
        cp -R "${STAGE_X64}/lib/pkgconfig" "${PREFIX}/lib/"
    fi
else
    build_single_arch "${ARCH}" "${PREFIX}"
fi

echo "[ass-ffmpeg] Fixing dylib install_name / rpath in ${PREFIX}/lib..."
for dylib in "${PREFIX}/lib"/libav*.dylib "${PREFIX}/lib"/libswscale*.dylib "${PREFIX}/lib"/libswresample*.dylib; do
    [[ -L "${dylib}" || ! -f "${dylib}" ]] && continue
    base="$(basename "${dylib}")"
    install_name_tool -id "@rpath/${base}" "${dylib}"
    for dep in $(otool -L "${dylib}" | awk 'NR>1 {print $1}' | grep -E "^(${PREFIX}|${ROOT_DIR}/build/stage-macos-[^/]+)/lib/" || true); do
        dep_base="$(basename "${dep}")"
        install_name_tool -change "${dep}" "@loader_path/${dep_base}" "${dylib}"
    done
done

echo "[ass-ffmpeg] Done! Installed to ${PREFIX}"
