
# PlanAhead Launch Script for Post-Synthesis pin planning, created by Project Navigator

create_project -name Controller -dir "D:/xilinxlse/Controller/planAhead_run_1" -part xc3s1200efg320-4
set_property design_mode GateLvl [get_property srcset [current_run -impl]]
set_property edif_top_file "D:/xilinxlse/Controller/controller.ngc" [ get_property srcset [ current_run ] ]
add_files -norecurse { {D:/xilinxlse/Controller} }
set_param project.pinAheadLayout  yes
set_property target_constrs_file "controller.ucf" [current_fileset -constrset]
add_files [list {controller.ucf}] -fileset [get_property constrset [current_run]]
link_design
