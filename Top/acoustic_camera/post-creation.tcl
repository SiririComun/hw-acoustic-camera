# Hog owns the Vivado project. PYNQ Base creates only its block design inside it.
set hw_repo [file normalize [file join [file dirname [info script]] ../..]]
set project_path [file normalize [get_property DIRECTORY [current_project]]]
set base_dir [file join $project_path pynq boards Pynq-Z2 base]

exec python3 [file join $hw_repo scripts prepare_hog_pynq.py] $hw_repo $project_path
set old_dir [pwd]
cd $base_dir
if {[catch {source [file join $base_dir base.tcl]} result options]} {
    cd $old_dir
    return -options $options $result
}
cd $old_dir
set_property ip_repo_paths [file join $project_path pynq boards ip] [current_project]
update_ip_catalog

source [file join $hw_repo scripts hog_camera_bd.tcl]

set hdmi_xdc [file join $base_dir hdmi_tx.xdc]
add_files -fileset constrs_1 -norecurse $hdmi_xdc
set_property USED_IN_SYNTHESIS false [get_files pynq_z2_pcm_continuous_timing.xdc]
set_property USED_IN_SYNTHESIS false [get_files phase11_marker_cdc.xdc]

set bd_file [get_files -quiet */base.bd]
if {[llength $bd_file] != 1} {error "Expected one final acoustic camera Base design"}
generate_target all $bd_file
set mref_dir [file join $project_path [get_property NAME [current_project]].gen sources_1 bd mref]
if {![file isdirectory $mref_dir]} {error "Missing current-project module-reference tree: $mref_dir"}
set_param ips.modRefOverrideMrefDirPath $mref_dir
set wrapper [file normalize [lindex [make_wrapper -files $bd_file -top] 0]]
if {![file isfile $wrapper]} {error "Missing generated Base wrapper: $wrapper"}
add_files -norecurse $wrapper
set_property top base_wrapper [current_fileset]
update_compile_order -fileset sources_1

set_property strategy Performance_Auto_1 [get_runs impl_1]
set_property STEPS.ROUTE_DESIGN.ARGS.DIRECTIVE RuntimeOptimized [get_runs impl_1]
