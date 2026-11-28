# Hog migration for the acoustic camera PL

This branch introduces a Hog-owned Vivado project for the PYNQ-Z2 camera.
`Hog/Do CREATE` creates the Vivado project, and `Hog/Do WORKFLOW` is the intended
implementation entry point. The former `scripts/build_phase11_combined.sh`
remains available as a reference until the Hog result has been built and
checked on the board. No Hog synthesis or bitstream has yet been run for this
migration.

## Fixed inputs

- Hog is the `Hog2026.2-6` submodule at `Hog/`.
- PYNQ Base is the `vendor/PYNQ` submodule at commit
  `3c77124d86bab65ac7bb6beb0aa66e13c83508f2`.
- `vendor/pynq-hls/` contains five packaged HLS IPs used to parse the complete
  original PYNQ Base Tcl. The archives came from the existing
  `phase13-pl-pdoa-tdoa-20261126-r11` build cache derived from that PYNQ
  commit. Their SHA-256 values are recorded in `vendor/pynq-hls/SHA256SUMS`.
  `color_convert` and `pixel_unpack` remain in HDMI OUT; the other three are
  needed while Base is first created, then are pruned with HDMI IN and the
  trace analyzers.
- Vivado is fixed to 2024.2.2 in `Top/acoustic_camera/hog.conf`. The pinned
  PYNQ Base Tcl declares 2024.1; the staging script changes only that version
  marker in an isolated project copy and extracts its HDMI TX constraints.

The project sources are listed in `Top/acoustic_camera/list/`. At creation time,
`scripts/prepare_hog_pynq.py` stages PYNQ IP sources and the checked HLS
packages under the generated project directory. `post-creation.tcl` sources
PYNQ Base there, adds the current PCM/DMA, tracker, buzzer, and video marker
through `scripts/hog_camera_bd.tcl`, and generates the `base_wrapper` top.
The resulting address map is PCM `0x43C80000`, DMA `0x40400000`, marker GPIO
`0x43C90000`, buzzer `0x43CA0000`, tracker `0x43CB0000`. HDMI OUT stays on HP0;
PCM DMA stays on HP2. The Pmod B PCM pins, buzzer pin, timing constraints,
and marker CDC constraint are retained.

## Commands for the later, authorized validation

From a clean, committed checkout with Vivado 2024.2.2 in `PATH`:

```bash
git submodule update --init --recursive
./Hog/Do CREATE acoustic_camera
./Hog/Do WORKFLOW acoustic_camera
vivado -mode batch -source scripts/report_phase11_combined.tcl \
  -tclargs Projects/acoustic_camera/acoustic_camera.xpr
python3 scripts/package_hog_overlay.py \
  Projects/acoustic_camera /path/to/new/output-directory
```

The package command checks the current module-reference tree and tracker OOC
checkpoints, rejects the known stale R10 tracker checkpoint, checks key HWH
addresses, requires closed timing and the Phase 11 reports, and writes
`base.bit`, `base.hwh`, reports, and a SHA-256 manifest. It refuses
to overwrite an output directory or package from a dirty Git checkout. The
BIT/HWH files must still be checked in the PS and on the PYNQ-Z2 board before
this flow replaces the former build. In particular, physical AoA calibration,
continuous detection behavior, buzzer timing, and HDMI rendering have not been
accepted by this migration alone.

## Transition note

`scripts/hog_camera_bd.tcl` contains the current Phase 11 BD edits copied from
the two standalone Tcl entry points, with project opening, closing, and source
registration handled by Hog. While both build paths coexist, any camera BD
change must be applied to both. Once the Hog build and PS runtime are accepted,
the older build harness and its duplicated BD recipe can be retired in a
separate review.
