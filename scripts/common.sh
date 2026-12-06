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
