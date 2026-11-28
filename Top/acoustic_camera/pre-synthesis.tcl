# OOC synthesis runs use an in-memory project whose DIRECTORY and NAME point
# at the run working directory ("Project"), not at the Hog project. Resolve
# the parent .xpr to keep module references on the generated Hog project tree.
set parent_project [get_property parent.project_path [current_project]]
if {$parent_project eq ""} {error "Missing parent.project_path for Hog OOC project"}
set parent_project [file normalize $parent_project]
if {![file isfile $parent_project]} {error "Missing parent Hog project: $parent_project"}
set project_dir [file dirname $parent_project]
set project_name [file rootname [file tail $parent_project]]
set mref_dir [file join $project_dir ${project_name}.gen sources_1 bd mref]
if {![file isdirectory $mref_dir]} {error "Missing current-project module-reference tree: $mref_dir"}
set_param ips.modRefOverrideMrefDirPath $mref_dir
