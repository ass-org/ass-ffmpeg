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

from manage_lib.build_helpers import find_bash, get_project_install_dir, require_tools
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
    bash = find_bash() or "bash"
    cmd = [bash, "scripts/fetch-ffmpeg.sh"]
    if context.host.sys_platform in ("linux", "steamrt", "win32"):
        cmd.append("--with-nv-codec-headers")
    run_cmd(proj_dir, cmd)


def _stage_dir(proj_dir: Path) -> Path:
    return proj_dir / "build" / "stage"


def do_build(context, proj, proj_dir: Path) -> None:
    if context.options.profile == "distro":
        logger.info("[ffmpeg] Distro profile uses system FFmpeg; skipping build.")
        return
    stage = _stage_dir(proj_dir)
    bash = find_bash() or "bash"
    plat = context.host.sys_platform
    if plat in ("linux", "steamrt"):
        run_cmd(proj_dir, [bash, "scripts/build-linux.sh", f"--prefix={stage}"])
    elif plat == "darwin":
        run_cmd(proj_dir, [bash, "scripts/build-darwin.sh", f"--prefix={stage}"])
    elif plat == "win32":
        run_cmd(proj_dir, [bash, "scripts/build-win32.sh", str(stage)])
    else:
        raise RuntimeError(f"Unsupported platform for ass-ffmpeg: {plat}")

    # Make pkg-config .pc files relocatable and drop unneeded C example sources
    for pc_file in stage.rglob("*.pc"):
        rel_depth = len(pc_file.parent.relative_to(stage).parts)
        rel_prefix = "${pcfiledir}" + ("/.." * rel_depth)
        lines = pc_file.read_text(encoding="utf-8").splitlines()
        new_lines = [f"prefix={rel_prefix}" if l.startswith("prefix=") else l for l in lines]
        pc_file.write_text("\n".join(new_lines) + "\n", encoding="utf-8")
    examples_dir = stage / "share" / "ffmpeg" / "examples"
    if examples_dir.is_dir():
        shutil.rmtree(examples_dir)


def do_install(context, proj, proj_dir: Path) -> None:
    if context.options.profile == "distro":
        logger.info("[ffmpeg] Distro profile uses system FFmpeg; skipping install.")
        return
    stage_src = _stage_dir(proj_dir)
    if not stage_src.is_dir():
        raise FileNotFoundError(
            f"[ffmpeg] Built output not found at {stage_src}. Run 'manage.py build ffmpeg' first."
        )
    inst_dir = get_project_install_dir(context, proj.name)
    if inst_dir.exists():
        shutil.rmtree(inst_dir)
    shutil.copytree(stage_src, inst_dir, symlinks=True)
    logger.info(f"[ffmpeg] Installed {stage_src} -> {inst_dir}")
