#!/usr/bin/env bash
set -euo pipefail
export PATH="/usr/bin:${PATH}"

# Executed inside Git Bash on Windows with MSVC (cl/link/lib) and GNU make on PATH.
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT_DIR="$(cd "${SCRIPT_DIR}/.." && pwd)"
source "${ROOT_DIR}/ffmpeg.version"
source "${SCRIPT_DIR}/common.sh"

PREFIX="${1:-${ROOT_DIR}/../ass/external/win64/ffmpeg}"
mkdir -p "${PREFIX}"
PREFIX_WIN="$(cygpath -m "${PREFIX}" 2>/dev/null || echo "${PREFIX}")"

"${SCRIPT_DIR}/fetch-ffmpeg.sh" --with-nv-codec-headers

SRC_DIR="${ROOT_DIR}/src/ffmpeg-${FFMPEG_VERSION}"
SRC_REL="../../src/ffmpeg-${FFMPEG_VERSION}"
NV_DIR="${ROOT_DIR}/src/nv-codec-headers-${NV_CODEC_HEADERS_TAG}"
BUILD_DIR="${ROOT_DIR}/build/win64"
if [[ -d "${BUILD_DIR}" ]] && [[ "$(cat "${BUILD_DIR}/.ffmpeg-version" 2>/dev/null || true)" != "${FFMPEG_VERSION}" ]]; then
    echo "[ass-ffmpeg] FFmpeg version changed -> cleaning ${BUILD_DIR}..."
    rm -rf "${BUILD_DIR}"
fi
TOOLS_DIR="${ROOT_DIR}/build/win64-tools"
mkdir -p "${BUILD_DIR}" "${TOOLS_DIR}"
printf '%s\n' "${FFMPEG_VERSION}" > "${BUILD_DIR}/.ffmpeg-version"

NV_INC_WIN="$(cygpath -m "${NV_DIR}/include" 2>/dev/null || echo "${NV_DIR}/include")"
NV_PC_DIR="${BUILD_DIR}/nvcodec-pc"
mkdir -p "${NV_PC_DIR}"
cat > "${NV_PC_DIR}/ffnvcodec.pc" <<EOF
Name: ffnvcodec
Description: FFmpeg version of Nvidia Codec SDK headers
Version: ${NV_CODEC_HEADERS_TAG#n}
Cflags: -I${NV_INC_WIN}
EOF
export PKG_CONFIG_PATH="${NV_PC_DIR}:${PKG_CONFIG_PATH:-}"

# Minimal pkg-config shim so FFmpeg configure detects ffnvcodec without MSYS2 pkg-config
if ! command -v pkg-config >/dev/null 2>&1; then
    cat > "${TOOLS_DIR}/pkg-config" <<EOF
#!/usr/bin/env bash
for arg in "\$@"; do
    case "\$arg" in
        --version)
            echo "0.29.2" ; exit 0 ;;
        --exists)
            [[ "\$*" == *ffnvcodec* ]] && exit 0 || exit 1 ;;
        --atleast-version=*)
            exit 0 ;;
        --modversion)
            echo "${NV_CODEC_HEADERS_TAG#n}" ; exit 0 ;;
        --cflags)
            echo "-I${NV_INC_WIN}" ; exit 0 ;;
        --libs)
            exit 0 ;;
    esac
done
exit 0
EOF
    chmod +x "${TOOLS_DIR}/pkg-config"
    export PATH="${TOOLS_DIR}:${PATH}"
fi

ASM_FLAGS=()
if ! command -v nasm >/dev/null 2>&1 && ! command -v yasm >/dev/null 2>&1; then
    echo "[ass-ffmpeg] nasm/yasm not found, passing --disable-x86asm"
    ASM_FLAGS+=(--disable-x86asm)
fi

echo "[ass-ffmpeg] Configuring FFmpeg ${FFMPEG_VERSION} for win64 (MSVC) -> ${PREFIX_WIN}"
(
    cd "${BUILD_DIR}"
    "${SRC_REL}/configure" \
        --prefix="${PREFIX_WIN}" \
        --toolchain=msvc \
        --target-os=win64 \
        --arch=x86_64 \
        "${FFMPEG_COMMON_FLAGS[@]}" \
        "${ASM_FLAGS[@]}" \
        --enable-d3d11va \
        --enable-ffnvcodec \
        --enable-nvenc \
        --enable-mediafoundation \
        --enable-schannel \
        --enable-encoder=h264_nvenc,hevc_nvenc,av1_nvenc,h264_mf,hevc_mf,av1_mf
)

NCPU="${NUMBER_OF_PROCESSORS:-4}"
SH_WIN="$(cygpath -m "$(command -v sh)")"
sed -i "s|${SRC_DIR}|${SRC_REL}|g" "${BUILD_DIR}/Makefile" "${BUILD_DIR}/ffbuild/config.mak"

echo "[ass-ffmpeg] Building with ${NCPU} jobs..."
make -C "${BUILD_DIR}" SHELL="${SH_WIN}" CCDEP= ASDEP= -j"${NCPU}"
make -C "${BUILD_DIR}" SHELL="${SH_WIN}" CCDEP= ASDEP= install-libs \
    install-libavcodec-headers install-libavformat-headers install-libswscale-headers install-libswresample-headers
mkdir -p "${PREFIX}/include/libavutil"
cp "${SRC_DIR}"/libavutil/*.h "${BUILD_DIR}/libavutil/avconfig.h" "${BUILD_DIR}/libavutil/ffversion.h" "${PREFIX}/include/libavutil/"

echo "[ass-ffmpeg] Done! Installed to ${PREFIX}"
