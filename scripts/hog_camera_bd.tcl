# Camera BD operations copied from the Phase 11 integration Tcl.
# Hog sources this inside its own project; the older standalone entry points remain for comparison.
# hw_repo and project_path are set by Top/acoustic_camera/post-creation.tcl.

# Add PCM, DMA, tracker and buzzer to pinned PYNQ Base.
set bd_files [get_files -quiet */base.bd]
if {[llength $bd_files] != 1} {error "Expected one PYNQ Base Block Design; found $bd_files"}
open_bd_design $bd_files
current_bd_design base

foreach cell {ps7_0 ps7_0_axi_periph axi_mem_intercon rst_ps7_0_fclk3} {
    if {[llength [get_bd_cells -quiet /$cell]] != 1} {
        error "PYNQ Base cell missing or ambiguous: $cell"
    }
}
foreach name {acoustic_capture_0 axi_dma_audio axi_smc_pcm_lite} {
    if {[llength [get_bd_cells -quiet /$name]] != 0} {
        error "Refusing to overwrite existing cell: $name"
    }
}

# Pmod B is the physical PCM header. Remove the Base external GPIO port so its
# eight package pins are not driven by the IOP and can be assigned to PDM.
set pmod_b_port [get_bd_intf_ports -quiet pmodb_gpio]
if {[llength $pmod_b_port] != 1} {error "Expected the PYNQ Base Pmod B port"}
delete_bd_objs $pmod_b_port

update_compile_order -fileset sources_1

set ps [get_bd_cells /ps7_0]
if {[get_property CONFIG.PCW_S_AXI_HP2_DATA_WIDTH $ps] != 64 ||
    [get_property CONFIG.PCW_USE_S_AXI_HP2 $ps] != 1} {
    error "PYNQ Base must expose a 64-bit PS HP2 port for PCM"
}

set ps_lite [get_bd_cells /ps7_0_axi_periph]
set_property CONFIG.NUM_MI 9 $ps_lite
set memory_interconnect [get_bd_cells /axi_mem_intercon]
set_property CONFIG.NUM_SI 4 $memory_interconnect

set control [create_bd_cell -type module -reference acoustic_pdm_pcm_continuous_control acoustic_capture_0]
set dma [create_bd_cell -type ip -vlnv xilinx.com:ip:axi_dma:7.1 axi_dma_audio]
set_property -dict [list \
    CONFIG.c_include_sg 1 \
    CONFIG.c_include_mm2s 0 \
    CONFIG.c_include_s2mm 1 \
    CONFIG.c_sg_length_width 23 \
    CONFIG.c_addr_width 32 \
    CONFIG.c_m_axi_s2mm_data_width 32 \
    CONFIG.c_s_axis_s2mm_tdata_width 32 \
    CONFIG.c_s2mm_burst_size 16 \
    CONFIG.c_sg_include_stscntrl_strm 0] $dma
set lite_connect [create_bd_cell -type ip -vlnv xilinx.com:ip:smartconnect:1.0 axi_smc_pcm_lite]
set_property -dict [list CONFIG.NUM_SI 1 CONFIG.NUM_MI 4] $lite_connect
set buzzer [create_bd_cell -type module -reference acoustic_buzzer_pulse acoustic_buzzer_pulse]
set axis_tee [create_bd_cell -type module -reference acoustic_pcm_axis_tee acoustic_pcm_axis_tee]
set iq_tracker [create_bd_cell -type module -reference acoustic_pcm_iq_tracker acoustic_pcm_iq_tracker]
make_bd_pins_external -name buzzer_pulse_o [get_bd_pins $buzzer/buzzer_pulse_o]

make_bd_pins_external -name pdm_clk_o [get_bd_pins $control/pdm_clk_o]
make_bd_pins_external -name pdm_data_i [get_bd_pins $control/pdm_data_i]

connect_bd_intf_net [get_bd_intf_pins /ps7_0_axi_periph/M08_AXI] \
    [get_bd_intf_pins $lite_connect/S00_AXI]
connect_bd_intf_net [get_bd_intf_pins $lite_connect/M00_AXI] \
    [get_bd_intf_pins $control/s_axi]
connect_bd_intf_net [get_bd_intf_pins $lite_connect/M01_AXI] \
    [get_bd_intf_pins $dma/S_AXI_LITE]
connect_bd_intf_net [get_bd_intf_pins $lite_connect/M02_AXI] \
    [get_bd_intf_pins $buzzer/S_AXI]
connect_bd_intf_net [get_bd_intf_pins $lite_connect/M03_AXI] \
    [get_bd_intf_pins $iq_tracker/S_AXI]
connect_bd_intf_net [get_bd_intf_pins $control/m_axis] \
    [get_bd_intf_pins $axis_tee/S_AXIS]
connect_bd_intf_net [get_bd_intf_pins $axis_tee/M_DMA] \
    [get_bd_intf_pins $dma/S_AXIS_S2MM]
connect_bd_intf_net [get_bd_intf_pins $axis_tee/M_IQ] \
    [get_bd_intf_pins $iq_tracker/S_AXIS]
set buzzer_pulse_net [get_bd_nets -of_objects [get_bd_pins $buzzer/buzzer_pulse_o]]
if {[llength $buzzer_pulse_net] != 1} {error "Buzzer pulse output net is missing"}
connect_bd_net -net $buzzer_pulse_net [get_bd_pins $iq_tracker/pulse_start_i]
connect_bd_intf_net [get_bd_intf_pins /axi_mem_intercon/S02_AXI] \
    [get_bd_intf_pins $dma/M_AXI_S2MM]
connect_bd_intf_net [get_bd_intf_pins /axi_mem_intercon/S03_AXI] \
    [get_bd_intf_pins $dma/M_AXI_SG]
connect_bd_net [get_bd_pins $dma/s2mm_prmry_reset_out_n] \
    [get_bd_pins $control/stream_resetn_i]

# Keep the complete PCM control/DMA path on the Base 100 MHz FCLK3 domain;
# HP2 and its existing memory arbiter already use this same clock.
set clk3 [get_bd_pins /ps7_0/FCLK_CLK3]
connect_bd_net $clk3 \
    [get_bd_pins /ps7_0_axi_periph/M08_ACLK] \
    [get_bd_pins $lite_connect/aclk] \
    [get_bd_pins $control/aclk] \
    [get_bd_pins $dma/s_axi_lite_aclk] \
    [get_bd_pins $buzzer/aclk] \
    [get_bd_pins $axis_tee/aclk] \
    [get_bd_pins $iq_tracker/aclk] \
    [get_bd_pins $dma/m_axi_s2mm_aclk] \
    [get_bd_pins $dma/m_axi_sg_aclk] \
    [get_bd_pins /axi_mem_intercon/S02_ACLK] \
    [get_bd_pins /axi_mem_intercon/S03_ACLK]

set reset3 [get_bd_pins /rst_ps7_0_fclk3/peripheral_aresetn]
connect_bd_net $reset3 \
    [get_bd_pins /ps7_0_axi_periph/M08_ARESETN] \
    [get_bd_pins $lite_connect/aresetn] \
    [get_bd_pins $control/aresetn] \
    [get_bd_pins $dma/axi_resetn] \
    [get_bd_pins $buzzer/aresetn] \
    [get_bd_pins $axis_tee/aresetn] \
    [get_bd_pins $iq_tracker/aresetn] \
    [get_bd_pins /axi_mem_intercon/S02_ARESETN] \
    [get_bd_pins /axi_mem_intercon/S03_ARESETN]

set dma_params [list \
    c_include_sg 1 c_include_mm2s 0 c_include_s2mm 1 \
    c_sg_length_width 23 c_m_axi_s2mm_data_width 32 \
    c_s_axis_s2mm_tdata_width 32 c_sg_include_stscntrl_strm 0]
foreach {key expected} $dma_params {
    if {[get_property CONFIG.$key $dma] != $expected} {
        error "Unexpected AXI DMA property $key"
    }
}

set control_reg [get_bd_addr_segs -quiet $control/s_axi/reg0]
if {[llength $control_reg] != 1} {error "PCM control register segment is missing"}
assign_bd_address -offset 0x43C80000 -range 64K $control_reg -force
assign_bd_address -offset 0x40400000 -range 64K \
    [get_bd_addr_segs $dma/S_AXI_LITE/Reg] -force
assign_bd_address -offset 0x43CA0000 -range 64K \
    [get_bd_addr_segs $buzzer/s_axi/reg0] -force
assign_bd_address -offset 0x43CB0000 -range 64K \
    [get_bd_addr_segs $iq_tracker/s_axi/reg0] -force

# PCM uses HP2; video VDMA remains isolated on HP0. Map both the payload and
# descriptor fetch address spaces onto the same PS DDR window behind HP2.
foreach space [list $dma/Data_S2MM $dma/Data_SG] {
    assign_bd_address -offset 0x10000000 -range 0x10000000 \
        -target_address_space [get_bd_addr_spaces $space] \
        [get_bd_addr_segs /ps7_0/S_AXI_HP2/HP2_DDR_LOWOCM] -force
}

validate_bd_design
save_bd_design
write_bd_tcl -force [file join $project_path phase11_base_pcm_replay.tcl]

# Hog lists the accepted pin map and scoped PCM timing/CDC constraints. The
# staged Base XDC contains HDMI TX only, leaving Pmod B for PCM.
set_property USED_IN_SYNTHESIS false \
    [get_files pynq_z2_pcm_continuous_timing.xdc]


# Reduce Base to camera resources and add the video marker.
set bd_files [get_files -quiet */base.bd]
if {[llength $bd_files] != 1} {error "Expected one Base Block Design; found $bd_files"}
open_bd_design $bd_files
current_bd_design base

proc require_cell {path} {
    set cells [get_bd_cells -quiet $path]
    if {[llength $cells] != 1} {error "Expected one Block Design cell $path; found $cells"}
    return [lindex $cells 0]
}
proc delete_cell_if_present {path} {
    set cells [get_bd_cells -quiet $path]
    if {[llength $cells] == 1} {delete_bd_objs [lindex $cells 0]}
    if {[llength $cells] > 1} {error "Ambiguous Block Design cell $path"}
}
proc disconnect_pin_if_connected {pin_path} {
    set pins [get_bd_intf_pins -quiet $pin_path]
    if {[llength $pins] != 1} {error "Expected one interface pin $pin_path"}
    set nets [get_bd_intf_nets -quiet -of_objects $pins]
    if {[llength $nets] == 1} {disconnect_bd_intf_net [lindex $nets 0] $pins}
}
proc disconnect_scalar_pin_if_connected {pin_path} {
    set pins [get_bd_pins -quiet $pin_path]
    if {[llength $pins] != 1} {error "Expected one scalar pin $pin_path"}
    set nets [get_bd_nets -quiet -of_objects $pins]
    if {[llength $nets] == 1} {disconnect_bd_net [lindex $nets 0] $pins}
}
proc delete_port_if_present {path} {
    set ports [get_bd_ports -quiet $path]
    if {[llength $ports] == 1} {delete_bd_objs [lindex $ports 0]}
}
proc delete_intf_port_if_present {path} {
    set ports [get_bd_intf_ports -quiet $path]
    if {[llength $ports] == 1} {delete_bd_objs [lindex $ports 0]}
}

# The Phase 11 software uses HDMI OUT and the four-channel PCM DMA only.
# HDMI IN and its VDMA write channel are not part of this candidate.
set video_vdma [require_cell /video/axi_vdma]
set video_mem [require_cell /video/axi_mem_intercon]
set video_ctl [require_cell /video/axi_interconnect_0]
set_property CONFIG.c_include_s2mm 0 $video_vdma
delete_cell_if_present /video/hdmi_in
delete_cell_if_present /video/proc_sys_reset_pixelclk

# Put the point composition after pixel_unpack, where each 24-bit AXI beat is
# exactly one pixel. UVC frames still come from the PS framebuffer; a
# frame-latched GPIO word carries the most recent AoA projection.
current_bd_instance /video/hdmi_out
set marker [create_bd_cell -type module -reference acoustic_video_marker acoustic_video_marker]
current_bd_instance /
connect_bd_net [get_bd_pins /video/hdmi_out/clk_142M] \
    [get_bd_pins /video/hdmi_out/acoustic_video_marker/aclk]
connect_bd_net [get_bd_pins /video/hdmi_out/periph_resetn_clk142M] \
    [get_bd_pins /video/hdmi_out/acoustic_video_marker/aresetn]
disconnect_pin_if_connected /video/hdmi_out/pixel_unpack/stream_out_24
disconnect_pin_if_connected /video/hdmi_out/axis_register_slice_0/S_AXIS
connect_bd_intf_net [get_bd_intf_pins /video/hdmi_out/pixel_unpack/stream_out_24] \
    [get_bd_intf_pins /video/hdmi_out/acoustic_video_marker/S_AXIS]
connect_bd_intf_net [get_bd_intf_pins /video/hdmi_out/acoustic_video_marker/M_AXIS] \
    [get_bd_intf_pins /video/hdmi_out/axis_register_slice_0/S_AXIS]

# Keep the VDMA MM2S read path to HDMI OUT; drop its unused write-side slot.
disconnect_pin_if_connected /video/axi_mem_intercon/S00_AXI
disconnect_pin_if_connected /video/axi_mem_intercon/S01_AXI
set_property CONFIG.NUM_SI 1 $video_mem
connect_bd_intf_net [get_bd_intf_pins /video/axi_mem_intercon/S00_AXI] \
    [get_bd_intf_pins /video/axi_vdma/M_AXI_MM2S]

# The video AXI-Lite crossbar has one VDMA plus five HDMI OUT targets.
set_property CONFIG.NUM_MI 6 $video_ctl

# Remove the optional Base shell: MicroBlaze IOPs, trace analyzers, shared
# GPIO routing, board GPIO/audio blocks, and their AXI interconnects.
foreach path {
    /trace_analyzer_pi /trace_analyzer_pmodb
    /iop_arduino /iop_pmoda /iop_pmodb /iop_rpi
    /mdm_1 /wire_distribution_network
    /axi_interconnect_0 /address_remap_0 /axi_protocol_convert_0
    /ps7_0_axi_periph1 /ps7_0_axi_periph_1
    /audio_codec_ctrl_0 /btns_gpio /leds_gpio /rgbleds_gpio /switches_gpio
    /clk_wiz_10MHz /slice_pmodb_gpio /iop_interrupts
    /concat_pmodb /concat_rp /constant_8bit_0 /logic_1
    /mb_iop_arduino_intr_ack /mb_iop_arduino_reset
    /mb_iop_pmoda_intr_ack /mb_iop_pmoda_reset
    /mb_iop_pmodb_intr_ack /mb_iop_pmodb_reset
    /mb_iop_rpi_intr_ack /mb_iop_rpi_reset /pmoda_rp_pin_sel
} {delete_cell_if_present $path}

# Repack the surviving PCM DMA paths into the two remaining HP2 slots.
set memory_interconnect [require_cell /axi_mem_intercon]
disconnect_pin_if_connected /axi_mem_intercon/S02_AXI
disconnect_pin_if_connected /axi_mem_intercon/S03_AXI
set_property CONFIG.NUM_SI 2 $memory_interconnect
connect_bd_intf_net [get_bd_intf_pins /axi_mem_intercon/S00_AXI] \
    [get_bd_intf_pins /axi_dma_audio/M_AXI_S2MM]
connect_bd_intf_net [get_bd_intf_pins /axi_mem_intercon/S01_AXI] \
    [get_bd_intf_pins /axi_dma_audio/M_AXI_SG]

# Keep only the interrupt fan-in used by the HDMI/VDMA output hierarchy.
foreach {path count} {
    /concat_interrupts 1
    /xlconcat_0 1
} {
    set cell [get_bd_cells -quiet $path]
    if {[llength $cell] == 1} {set_property CONFIG.NUM_PORTS $count $cell}
}

# Retain the PS->video/interrupt/PCM AXI-Lite endpoints. Move PCM from M08
# to M02 so the primary PS interconnect contains exactly three masters.
set ps_lite [require_cell /ps7_0_axi_periph]
disconnect_pin_if_connected /ps7_0_axi_periph/M08_AXI
set_property CONFIG.NUM_MI 3 $ps_lite
connect_bd_intf_net [get_bd_intf_pins /ps7_0_axi_periph/M02_AXI] \
    [get_bd_intf_pins /axi_smc_pcm_lite/S00_AXI]
disconnect_scalar_pin_if_connected /ps7_0_axi_periph/M02_ACLK
disconnect_scalar_pin_if_connected /ps7_0_axi_periph/M02_ARESETN
connect_bd_net [get_bd_pins /ps7_0/FCLK_CLK3] \
    [get_bd_pins /ps7_0_axi_periph/M02_ACLK]
connect_bd_net [get_bd_pins /rst_ps7_0_fclk3/peripheral_aresetn] \
    [get_bd_pins /ps7_0_axi_periph/M02_ARESETN]

# Disable PS ports that existed only for removed analyzers, IOP access, and
# pin-selection GPIO. Keep the board DDR/MIO preset and HDMI output interface.
set ps [require_cell /ps7_0]
set_property -dict [list \
    CONFIG.PCW_USE_M_AXI_GP1 0 \
    CONFIG.PCW_USE_S_AXI_GP0 0 \
    CONFIG.PCW_GPIO_EMIO_GPIO_ENABLE 0 \
    CONFIG.PCW_I2C1_PERIPHERAL_ENABLE 0] $ps

# Dual-channel GPIO carries one atomic 32-bit PS configuration word per marker.
current_bd_instance /video
set marker_gpio [create_bd_cell -type ip -vlnv xilinx.com:ip:axi_gpio:2.0 acoustic_marker_gpio]
set_property -dict [list \
    CONFIG.C_IS_DUAL 1 \
    CONFIG.C_ALL_OUTPUTS 1 CONFIG.C_GPIO_WIDTH 32 \
    CONFIG.C_ALL_OUTPUTS_2 1 CONFIG.C_GPIO2_WIDTH 32] $marker_gpio
current_bd_instance /
set marker_lite [require_cell /axi_smc_pcm_lite]
set_property CONFIG.NUM_MI 5 $marker_lite
connect_bd_intf_net -boundary_type both \
    [get_bd_intf_pins /axi_smc_pcm_lite/M04_AXI] \
    [get_bd_intf_pins $marker_gpio/S_AXI]
connect_bd_net -boundary_type both \
    [get_bd_pins $marker_gpio/gpio_io_o] \
    [get_bd_pins /video/hdmi_out/acoustic_video_marker/marker_cfg_i]
connect_bd_net -boundary_type both \
    [get_bd_pins $marker_gpio/gpio2_io_o] \
    [get_bd_pins /video/hdmi_out/acoustic_video_marker/marker_cfg2_i]
connect_bd_net [get_bd_pins /ps7_0/FCLK_CLK3] \
    [get_bd_pins $marker_gpio/s_axi_aclk]
connect_bd_net [get_bd_pins /rst_ps7_0_fclk3/peripheral_aresetn] \
    [get_bd_pins $marker_gpio/s_axi_aresetn]
assign_bd_address -offset 0x43C90000 -range 64K \
    [get_bd_addr_segs $marker_gpio/S_AXI/Reg] -force

# Drop HDMI IN hierarchy ports and all unneeded external Base interfaces.
foreach path {/video/TMDS_in /video/DDC} {
    set pins [get_bd_intf_pins -quiet $path]
    if {[llength $pins] == 1} {delete_bd_objs [lindex $pins 0]}
}
foreach path {/video/hdmi_in_hpd /video/hdmi_in_hpd_irq} {
    set pins [get_bd_pins -quiet $path]
    if {[llength $pins] == 1} {delete_bd_objs [lindex $pins 0]}
}
foreach name [get_bd_intf_ports -quiet] {
    if {[get_property NAME $name] ni {DDR FIXED_IO hdmi_out}} {
        delete_bd_objs $name
    }
}
foreach name [get_bd_ports -quiet] {
    set intf_parent [get_bd_intf_ports -quiet -of_objects $name]
    if {[llength $intf_parent] != 0} {continue}
    if {[get_property NAME $name] ni {pdm_clk_o pdm_data_i buzzer_pulse_o hdmi_out_hpd}} {
        delete_bd_objs $name
    }
}

# The returned image requires only output VDMA MM2S; its interrupt is already
# included in the HDMI hierarchy's surviving interrupt fan-in.
validate_bd_design
save_bd_design

set forbidden {/iop_arduino /iop_pmoda /iop_pmodb /iop_rpi \
    /trace_analyzer_pi /trace_analyzer_pmodb /video/hdmi_in /audio_codec_ctrl_0}
foreach path $forbidden {
    if {[llength [get_bd_cells -quiet $path]] != 0} {
        error "Unneeded Base component remains after pruning: $path"
    }
}
foreach required {/ps7_0 /video /video/hdmi_out /video/axi_vdma \
                 /video/hdmi_out/acoustic_video_marker /acoustic_capture_0 \
                 /video/acoustic_marker_gpio /acoustic_buzzer_pulse \
                 /acoustic_pcm_axis_tee /acoustic_pcm_iq_tracker \
                 /axi_dma_audio /axi_mem_intercon} {
    require_cell $required
}
if {[get_property CONFIG.NUM_MI $ps_lite] != 3 ||
    [get_property CONFIG.NUM_MI $marker_lite] != 5 ||
    [get_property CONFIG.NUM_SI $memory_interconnect] != 2 ||
    [get_property CONFIG.NUM_MI $video_ctl] != 6 ||
    [get_property CONFIG.NUM_SI $video_mem] != 1 ||
    [get_property CONFIG.c_include_s2mm $video_vdma] != 0} {
    error "The pruned AXI/video configuration does not match the buzzer-enabled candidate"
}

# The marker GPIO config is sampled through two ASYNC_REG stages in the pixel
# clock domain. Exclude only the asynchronous paths into the first stage.
set marker_cdc_xdc [file normalize [file join [file dirname [info script]] .. src con phase11_marker_cdc.xdc]]
if {![file isfile $marker_cdc_xdc]} {error "Missing marker CDC constraints: $marker_cdc_xdc"}
set marker_cdc_file [get_files -quiet $marker_cdc_xdc]
if {[llength $marker_cdc_file] != 1} {error "Expected one marker CDC constraints file"}
set_property USED_IN_SYNTHESIS false $marker_cdc_file

write_bd_tcl -force [file join $project_path phase11_camera_minimal.tcl]
