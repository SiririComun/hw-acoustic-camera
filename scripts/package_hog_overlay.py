#!/usr/bin/env python3
"""Package a finished Hog WORKFLOW result as a checked PYNQ BIT/HWH pair."""

from __future__ import annotations

import hashlib
import json
from pathlib import Path
import shutil
import subprocess
import sys

STALE_TRACKER_SHA256 = "65ca6fae023b54b87e6255a795458bf1adf95625f2936b28a09bedb6929f5621"
REQUIRED_HWH = (
    "0x43C80000",  # PCM control
    "0x40400000",  # PCM DMA
    "0x43C90000",  # video marker GPIO
    "0x43CA0000",  # buzzer
    "0x43CB0000",  # PDoA/TDoA tracker
    "acoustic_pcm_iq_tracker",
    "acoustic_marker_gpio",
)


def sha256(path: Path) -> str:
    return hashlib.sha256(path.read_bytes()).hexdigest()


def git(repo: Path, *args: str) -> str:
    return subprocess.check_output(["git", "-C", str(repo), *args], text=True).strip()


def main(project: Path, output: Path) -> None:
    repo = Path(__file__).resolve().parent.parent
    if git(repo, "status", "--porcelain", "--ignore-submodules=none"):
        raise SystemExit("Commit the Hog design sources before packaging a release candidate")
    name = project.name
    if name != "acoustic_camera":
        raise SystemExit(f"Unexpected Hog project name: {name}")
    bit = project / f"{name}.runs/impl_1/base_wrapper.bit"
    hwh = project / f"{name}.gen/sources_1/bd/base/hw_handoff/base.hwh"
    mref = project / f"{name}.gen/sources_1/bd/mref"
    tracker_run = project / f"{name}.runs/base_acoustic_pcm_iq_tracker_0_synth_1"
    tracker_dcp = tracker_run / "base_acoustic_pcm_iq_tracker_0.dcp"
    generated_dcp = project / (
        f"{name}.gen/sources_1/bd/base/ip/base_acoustic_pcm_iq_tracker_0/"
        "base_acoustic_pcm_iq_tracker_0.dcp"
    )
    run_script = tracker_run / "base_acoustic_pcm_iq_tracker_0.tcl"
    timing = project / f"{name}.runs/impl_1/base_wrapper_timing_summary_routed.rpt"
    reports = project / "phase11_reports"
    for required in (bit, hwh, tracker_dcp, generated_dcp, run_script, timing,
                     reports / "timing_summary.rpt", reports / "cdc.rpt",
                     reports / "drc.rpt", reports / "io.rpt"):
        if not required.is_file():
            raise SystemExit(f"Missing completed Hog build artifact: {required}")
    if "All user specified timing constraints are met." not in timing.read_text():
        raise SystemExit("Hog implementation did not meet timing")
    if not mref.is_dir() or str(mref) not in run_script.read_text():
        raise SystemExit("Tracker OOC run did not use this project's module-reference tree")
    tracker_hash = sha256(tracker_dcp)
    if tracker_hash == STALE_TRACKER_SHA256 or tracker_hash != sha256(generated_dcp):
        raise SystemExit("Tracker OOC checkpoints are stale or inconsistent")
    hwh_text = hwh.read_text()
    for expected in REQUIRED_HWH:
        if expected.lower() not in hwh_text.lower():
            raise SystemExit(f"Required camera mapping is absent from HWH: {expected}")
    if hwh.stat().st_mtime < (project / f"{name}.srcs/sources_1/bd/base/base.bd").stat().st_mtime:
        raise SystemExit("HWH predates the final Base block design")
    if output.exists():
        raise SystemExit(f"Refusing to overwrite output directory: {output}")
    output.mkdir(parents=True)
    shutil.copy2(bit, output / "base.bit")
    shutil.copy2(hwh, output / "base.hwh")
    shutil.copytree(reports, output / "phase11_reports")
    manifest = {
        "hw_commit": git(repo, "rev-parse", "HEAD"),
        "hog_commit": git(repo / "Hog", "rev-parse", "HEAD"),
        "pynq_commit": git(repo / "vendor/PYNQ", "rev-parse", "HEAD"),
        "tracker_ooc_dcp_sha256": tracker_hash,
        "base.bit_sha256": sha256(output / "base.bit"),
        "base.hwh_sha256": sha256(output / "base.hwh"),
        "timing_report_sha256": sha256(timing),
        "validation": "Hog workflow and static artifact checks; physical AoA and HDMI acceptance pending",
    }
    (output / "build-manifest.json").write_text(json.dumps(manifest, indent=2) + "\n")


if __name__ == "__main__":
    if len(sys.argv) != 3:
        raise SystemExit("Usage: package_hog_overlay.py PROJECT_DIRECTORY NEW_OUTPUT_DIRECTORY")
    main(Path(sys.argv[1]).resolve(), Path(sys.argv[2]).resolve())
