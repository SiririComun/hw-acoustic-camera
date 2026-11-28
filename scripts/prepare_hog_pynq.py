#!/usr/bin/env python3
"""Stage the pinned PYNQ Base inputs for a Hog-created Vivado project."""

from __future__ import annotations

import hashlib
from pathlib import Path
import shutil
import subprocess
import sys
from zipfile import ZipFile

PYNQ_COMMIT = "3c77124d86bab65ac7bb6beb0aa66e13c83508f2"
PACKAGES = {
    "color_convert": "xilinx_com_hls_color_convert_1_0.zip",
    "pixel_pack": "xilinx_com_hls_pixel_pack_1_0.zip",
    "pixel_unpack": "xilinx_com_hls_pixel_unpack_1_0.zip",
    "trace_cntrl_32": "xilinx_com_hls_trace_cntrl_32_1_4.zip",
    "trace_cntrl_64": "xilinx_com_hls_trace_cntrl_64_1_4.zip",
}
STAGING_MARKER = ".hog-pynq-staging"
INPUT_MANIFEST = (
    f"PYNQ commit: {PYNQ_COMMIT}\n"
    "PYNQ Base Tcl: patched only for Vivado 2024.2\n"
    "HDMI TX XDC: extracted from pinned PYNQ Base\n"
    "HLS package hashes: vendor/pynq-hls/SHA256SUMS\n"
)


def main(repo: Path, project: Path) -> None:
    pynq = repo / "vendor/PYNQ"
    actual = subprocess.check_output(
        ["git", "-C", str(pynq), "rev-parse", "HEAD"], text=True
    ).strip()
    if actual != PYNQ_COMMIT:
        raise SystemExit(f"Expected PYNQ {PYNQ_COMMIT}; found {actual}")
    if subprocess.check_output(
        ["git", "-C", str(pynq), "status", "--porcelain"], text=True
    ).strip():
        raise SystemExit("PYNQ submodule has local changes")

    destination = project / "pynq/boards"
    if destination.exists():
        marker = project / STAGING_MARKER
        legacy_manifest = project / "pynq-inputs.txt"
        owned_stage = marker.is_file() and marker.read_text().strip() == PYNQ_COMMIT
        owned_legacy_stage = legacy_manifest.is_file() and legacy_manifest.read_text() == INPUT_MANIFEST
        if not owned_stage and not owned_legacy_stage:
            raise SystemExit(f"Refusing to replace unrecognized PYNQ project data: {destination}")
        shutil.rmtree(project / "pynq")
    destination.mkdir(parents=True)
    shutil.copytree(pynq / "boards/ip", destination / "ip")
    base = destination / "Pynq-Z2/base"
    base.mkdir(parents=True)

    original = (pynq / "boards/Pynq-Z2/base/base.tcl").read_text()
    marker = "set scripts_vivado_version 2024.1"
    if original.count(marker) != 1:
        raise SystemExit("Pinned PYNQ Base Vivado version marker changed")
    (base / "base.tcl").write_text(
        original.replace(marker, "set scripts_vivado_version 2024.2", 1)
    )

    xdc = (pynq / "boards/Pynq-Z2/base/vivado/constraints/base.xdc").read_text()
    start, end = "## HDMI TX\n", "## Raspberry PI \n"
    if xdc.count(start) != 1 or xdc.count(end) != 1:
        raise SystemExit("Pinned PYNQ Base HDMI constraint delimiters changed")
    section = xdc.split(start, 1)[1].split(end, 1)[0]
    (base / "hdmi_tx.xdc").write_text(
        "# HDMI TX from pinned PYNQ Base; other Base pins are removed.\n"
        + start + section
    )

    manifest = {}
    for line in (repo / "vendor/pynq-hls/SHA256SUMS").read_text().splitlines():
        digest, name = line.split(maxsplit=1)
        manifest[Path(name).name] = digest
    if set(manifest) != set(PACKAGES.values()):
        raise SystemExit("HLS package manifest does not match required Base IPs")

    for name, archive_name in PACKAGES.items():
        archive = repo / "vendor/pynq-hls" / archive_name
        if hashlib.sha256(archive.read_bytes()).hexdigest() != manifest[archive_name]:
            raise SystemExit(f"HLS package SHA-256 mismatch: {archive}")
        target = destination / "ip/hls" / name / "solution1/impl/ip"
        target.mkdir(parents=True, exist_ok=True)
        with ZipFile(archive) as package:
            for member in package.infolist():
                member_path = Path(member.filename)
                if member_path.is_absolute() or ".." in member_path.parts:
                    raise SystemExit(f"Unsafe HLS archive member: {member.filename}")
            package.extractall(target)
        if not (target / "component.xml").is_file():
            raise SystemExit(f"HLS package lacks component.xml: {archive}")

    (project / "pynq-inputs.txt").write_text(INPUT_MANIFEST)
    (project / STAGING_MARKER).write_text(PYNQ_COMMIT + "\n")


if __name__ == "__main__":
    if len(sys.argv) != 3:
        raise SystemExit("Usage: prepare_hog_pynq.py REPO_ROOT PROJECT_DIRECTORY")
    main(Path(sys.argv[1]).resolve(), Path(sys.argv[2]).resolve())
