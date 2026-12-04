#!/usr/bin/env bash
# Shared minimal FFmpeg configure flags for ass-tx (LGPL, zero-copy HW encode only)

FFMPEG_COMMON_FLAGS=(
    --enable-shared
    --disable-static
    --disable-programs
    --disable-doc
    --disable-avdevice
    --disable-avfilter
    --enable-swresample
    --disable-everything
    --disable-autodetect
    --enable-swscale
    --enable-network
    --enable-muxer=mp4,flv,mpegts,matroska,mov
    --enable-protocol=file,pipe,rtmp,rtmps,tls,tcp,udp
    --enable-bsf=h264_mp4toannexb,hevc_mp4toannexb,extract_extradata,av1_frame_split
    --enable-encoder=aac
)
