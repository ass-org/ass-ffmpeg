# ASS (Advanced Streaming Software) - manage.py per-project hooks (delegates to bash scripts)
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

import logging
import shutil
from pathlib import Path

from manage_lib.build_helpers import get_project_install_dir, require_tools
from manage_lib.utils import run_cmd

logger = logging.getLogger(__name__)


def do_doctor(context, proj, proj_dir: Path) -> None:
    if context.options.profile == "distro" or getattr(context.options, "skip_build_checks", False):
        return
    plat = context.host.sys_platform
    if plat in ("linux", "steamrt"):
        require_tools(proj.name, ["bash", "make", "pkg-config"])
    elif plat == "darwin":
        require_tools(proj.name, ["bash", "make"])
    elif plat == "win32":
        require_tools(proj.name, ["bash"])


def do_setup(context, proj, proj_dir: Path) -> None:
    if context.options.profile == "distro":
        logger.info("[ffmpeg] Distro profile uses system FFmpeg; skipping source fetch.")
        return
    cmd = ["bash", "scripts/fetch-ffmpeg.sh"]
    if context.host.sys_platform in ("linux", "steamrt", "win32"):
        cmd.append("--with-nv-codec-headers")
    run_cmd(proj_dir, cmd)


def do_make(context, proj, proj_dir: Path) -> None:
    if context.options.profile == "distro":
        logger.info("[ffmpeg] Distro profile uses system FFmpeg; skipping build.")
        return
    plat = context.host.sys_platform
    if plat in ("linux", "steamrt"):
        run_cmd(proj_dir, ["bash", "scripts/build-linux.sh"])
    elif plat == "darwin":
        run_cmd(proj_dir, ["bash", "scripts/build-darwin.sh"])
    elif plat == "win32":
        run_cmd(proj_dir, ["bash", "scripts/build-win32.sh"])
    else:
        raise RuntimeError(f"Unsupported platform for ass-ffmpeg: {plat}")


def do_install(context, proj, proj_dir: Path) -> None:
    if context.options.profile == "distro":
        logger.info("[ffmpeg] Distro profile uses system FFmpeg; skipping install.")
        return
    plat = context.host.sys_platform
    subdir = {"linux": "linux64", "steamrt": "linux64", "darwin": "macos", "win32": "win64"}.get(plat, plat)
    stage_src = proj_dir / "build" / subdir
    if not stage_src.is_dir():
        raise FileNotFoundError(
            f"[ffmpeg] Built output not found at {stage_src}. Run 'manage.py make ffmpeg' first."
        )
    inst_dir = get_project_install_dir(context, proj.name)
    if inst_dir.exists():
        shutil.rmtree(inst_dir)
    shutil.copytree(stage_src, inst_dir, symlinks=True)
    logger.info(f"[ffmpeg] Installed {stage_src} -> {inst_dir}")
