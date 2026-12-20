# ASS FFmpeg - manage.py per-project hooks (pure bash, zero PowerShell)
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

from manage_lib.builders.build_helpers import find_bash, get_project_install_dir, require_tools
from manage_lib.core.utils import download_file, extract_archive, run_cmd

logger = logging.getLogger(__name__)


def do_doctor(context, proj, proj_dir: Path) -> None:
    if context.options.dist == "distro" or getattr(context.options, "skip_build_checks", False):
        return
    plat = context.host.sys_platform
    if plat in ("linux", "steamrt"):
        require_tools(proj.name, ["bash", "make", "pkg-config"])
    elif plat == "darwin":
        require_tools(proj.name, ["bash", "make"])
    elif plat == "win32":
        require_tools(proj.name, ["bash"])


def _read_ffmpeg_version(proj_dir: Path) -> dict[str, str]:
    cfg: dict[str, str] = {}
    for line in (proj_dir / "ffmpeg.version").read_text(encoding="utf-8").splitlines():
        line = line.strip()
        if not line or line.startswith("#") or "=" not in line:
            continue
        k, v = line.split("=", 1)
        cfg[k.strip()] = v.strip()
    return cfg


def do_setup(context, proj, proj_dir: Path) -> None:
    if context.options.dist == "distro":
        return
    cfg = _read_ffmpeg_version(proj_dir)
    dl_dir = context.paths.workspace_dir / "download"
    src_root = proj_dir / "build" / "src"
    src_root.mkdir(parents=True, exist_ok=True)

    ffmpeg_ver = cfg["FFMPEG_VERSION"]
    tarball = dl_dir / f"ffmpeg-{ffmpeg_ver}.tar.xz"
    download_file(cfg["FFMPEG_URL"], tarball, sha256=cfg.get("FFMPEG_SHA256", ""))
    src_dir = src_root / f"ffmpeg-{ffmpeg_ver}"
    if not src_dir.is_dir():
        logger.info(f"[ffmpeg] Extracting {tarball.name}...")
        extract_archive(tarball, src_root)

    if context.host.sys_platform in ("linux", "steamrt", "win32"):
        nv_tag = cfg["NV_CODEC_HEADERS_TAG"]
        nv_tarball = dl_dir / f"nv-codec-headers-{nv_tag}.tar.gz"
        download_file(cfg["NV_CODEC_HEADERS_URL"], nv_tarball, sha256=cfg.get("NV_CODEC_HEADERS_SHA256", ""))
        nv_dir = src_root / f"nv-codec-headers-{nv_tag}"
        if not nv_dir.is_dir():
            logger.info(f"[ffmpeg] Extracting {nv_tarball.name}...")
            extract_archive(nv_tarball, src_root)


def do_make(context, proj, proj_dir: Path) -> None:
    if context.options.dist == "distro":
        return
    stage = proj_dir / "build" / "stage"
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

    for pc_file in stage.rglob("*.pc"):
        rel_depth = len(pc_file.parent.relative_to(stage).parts)
        rel_prefix = "${pcfiledir}" + ("/.." * rel_depth)
        lines = pc_file.read_text(encoding="utf-8").splitlines()
        pc_file.write_text(
            "\n".join(f"prefix={rel_prefix}" if line.startswith("prefix=") else line for line in lines) + "\n",
            encoding="utf-8",
        )
    examples_dir = stage / "share" / "ffmpeg" / "examples"
    if examples_dir.is_dir():
        shutil.rmtree(examples_dir)


def do_install(context, proj, proj_dir: Path) -> None:
    if context.options.dist == "distro":
        return
    stage = proj_dir / "build" / "stage"
    if not stage.is_dir():
        raise FileNotFoundError(f"[ffmpeg] Built output not found at {stage}. Run 'manage.py build ffmpeg' first.")
    inst_dir = get_project_install_dir(context, proj.name)
    if inst_dir.exists():
        shutil.rmtree(inst_dir)
    shutil.copytree(stage, inst_dir, symlinks=True)
    cands = [
        proj_dir / "src" / "COPYING.GPLv3",
        proj_dir / "src" / "LICENSE.md",
        proj_dir / "LICENSE",
        *sorted(proj_dir.glob("build/src/ffmpeg-*/COPYING.GPLv3")),
        *sorted(proj_dir.glob("build/src/ffmpeg-*/LICENSE.md")),
    ]
    for cand in cands:
        if cand.is_file():
            shutil.copy2(cand, inst_dir / "LICENSE")
            break
    logger.info(f"[ffmpeg] Installed {stage} -> {inst_dir}")
