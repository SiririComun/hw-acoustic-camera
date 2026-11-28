# Keep module references on this Hog project's generated tree across Vivado runs.
set project_dir [file normalize [get_property DIRECTORY [current_project]]]
set project_name [get_property NAME [current_project]]
set mref_dir [file join $project_dir ${project_name}.gen sources_1 bd mref]
if {![file isdirectory $mref_dir]} {error "Missing current-project module-reference tree: $mref_dir"}
set_param ips.modRefOverrideMrefDirPath $mref_dir
