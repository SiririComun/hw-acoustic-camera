# HW Acoustic Camera

PL design sources and build scripts for the PYNQ-Z2 acoustic camera.

## Current design and build

Hog owns the Vivado project for the PYNQ-Z2 camera. Its configuration and
source lists are under [`Top/acoustic_camera`](Top/acoustic_camera); the
post-creation hook stages pinned PYNQ Base sources and adds the camera logic
using [`scripts/hog_camera_bd.tcl`](scripts/hog_camera_bd.tcl). The reproducible
entry points are:

```bash
git submodule update --init --recursive
./Hog/Do CREATE acoustic_camera
./Hog/Do WORKFLOW acoustic_camera
```

The published Hog branch completed `WORKFLOW` and generated a `base.bit` /
`base.hwh` pair with Vivado 2024.2.2. Its local build manifest records routed
WNS `+0.214808 ns`, TNS `0`, WHS `+0.017292 ns`, THS `0`, and zero DRC errors.
It also records a critical warning for the generated HDMI serial clock and
Hog configuration/version mismatches. The overlay has **not** been deployed
or validated on the PYNQ-Z2 board; physical PDoA/TDoA accuracy, continuous
detection, buzzer behavior, and HDMI rendering are not claimed as accepted.
Generated build products and reports remain under `builds/`, separate from the
tracked design sources.

### Functional block design

This diagram summarizes the current connections created by
[`scripts/hog_camera_bd.tcl`](scripts/hog_camera_bd.tcl). The C920 is a PS-side
USB/UVC source; the PL handles four-channel audio capture/tracking and HDMI
pixel composition. The PS runtime connects the camera frames and PL results,
controls the marker/buzzer, and services the display.

```mermaid
flowchart LR
  CAM["C920 camera<br/>USB / UVC"] --> PS["PS7 + Python runtime<br/>capture, control, HDMI"]
  PS -->|"camera frame buffer"| DDR[("DDR")]

  subgraph AUDIO["PL audio path · Pmod B · FCLK3 100 MHz"]
    PDM["4-channel PDM pins"] --> CAP["PDM-to-PCM capture<br/>filter + control"]
    CAP --> TEE["AXI-Stream tee"]
    TEE --> DMA["AXI DMA S2MM / SG"]
    TEE --> TRACK["PDoA / TDoA IQ tracker"]
    BUZCTRL["AXI buzzer control"] --> BUZ["Pulse output<br/>AR2 / U13"]
    BUZ -->|"pulse-start reference"| TRACK
  end

  DMA -->|"HP2 to DDR"| DDR
  TRACK -->|"AXI-Lite results"| PS

  subgraph VIDEO["PL video path · HDMI OUT"]
    VDMA["VDMA MM2S"] --> PIX["pixel_unpack"]
    PIX --> MARK["acoustic video marker"]
    MARK --> HDMI["HDMI TX"]
  end
  DDR -->|"HP0 framebuffer read"| VDMA
  PS -->|"AXI-Lite · FCLK3"| PCMCTRL["PCM control<br/>0x43C80000"]
  PS -->|"AXI-Lite"| DMACTRL["DMA control<br/>0x40400000"]
  PS -->|"AXI-Lite"| BUZCTRL
  PS -->|"AXI-Lite"| TRACKCTRL["Tracker control<br/>0x43CB0000"]
  TRACKCTRL --- TRACK
  PS -->|"AXI GPIO · 0x43C90000"| MARKCTRL["Marker GPIO"]
  MARKCTRL --> MARK
```

The AXI-Lite register map is PCM `0x43C80000`, marker GPIO `0x43C90000`,
buzzer `0x43CA0000`, tracker `0x43CB0000`, and DMA `0x40400000`. PCM DMA
payload and descriptors use HP2; HDMI framebuffer reads use HP0. The tracker
returns PDoA/TDoA results for the PS runtime, while the separate GPIO conveys
marker configuration to the PL video marker.

[`docs/PL_PDOA_TDOA.md`](docs/PL_PDOA_TDOA.md) describes the tracker,
[`docs/HOG_MIGRATION.md`](docs/HOG_MIGRATION.md) documents the Hog flow and
build notes, and [`docs/PHASE11_INTEGRATION.md`](docs/PHASE11_INTEGRATION.md)
records the earlier non-Hog integration and board evidence. The PDF
[`docs/PHASE11_CURRENT_BLOCK_DESIGN.pdf`](docs/PHASE11_CURRENT_BLOCK_DESIGN.pdf)
is an earlier Phase 11 diagram and does not show the current PDoA/TDoA tracker;
the Tcl and functional diagram above describe the current design.

Build outputs, reports and measurement evidence remain in `builds/` and
`evidence/`. Their presence or age alone is not evidence that they can be
removed. The archived XADC/PDM source projects are not inputs to the active
Hog camera flow.

## Archived source projects

[`archive/legacy-hw/README.md`](archive/legacy-hw/README.md) maps the archived
XADC reference, standalone PDM block designs, their legacy constraints and
release tooling. Those files are retained for history and reproducibility;
they are not inputs to the current combined camera flow. The former XADC
overview is preserved in
[`archive/legacy-hw/README_ORIGINAL.md`](archive/legacy-hw/README_ORIGINAL.md).

## License

This project is licensed under the MIT License; see [LICENSE](LICENSE).
