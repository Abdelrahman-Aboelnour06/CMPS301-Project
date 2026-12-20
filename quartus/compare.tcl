# =============================================================================
# compare.tcl -- compiles the original and the optimised processor with
# identical Quartus settings and tabulates the Fitter results.
#
#   quartus_sh -t quartus/compare.tcl                  four builds
#   quartus_sh -t quartus/compare.tcl sweep            plus structural variants
#   quartus_sh -t quartus/compare.tcl static dynamic   only the named builds
#
# Run from the repository root; git must be on the PATH (the original design is
# read from commit 73bff10). Each build gets its own folder in build_quartus.
# All builds: 5CSEMA5F31C6, the 72-pin wrapper quartus/top72.vhd, the same .mif,
# default compiler settings. Only "sdc50" adds a timing constraint.
# Results: build_quartus/results.csv, build_quartus/<build>.entities.txt
# =============================================================================
set baseline 73bff10
set mif      programs/program.mif
set old_rtl {cpu_pkg pc pc_mux data_mem if_d regfile control alu ccr addr_adder
             sp_unit branch_check forward_unit hazard_unit reset_fsm intr_fsm
             d_x1 x1_x2 x2_m m_w top}
set new_rtl {cpu_pkg control imm_gen forward_unit hazard_unit pc data_mem regfile
             operand_mux rotator alu ccr sp_unit branch_check branch_predictor top}

# name  {generic map}  {cpu_pkg constants}  description
set main_builds {
  baseline {} {} {original design, main at 73bff10}
  oldisa   {} {} {optimised, static, before the new instruction format (6521eee)}
  static   {} {} {optimised, static prediction, LUT rotator (ranked build)}
  dsp      {USE_DSP_SHIFT => true} {} {optimised, static prediction, DSP rotator}
  dynamic  {DYNAMIC_PREDICTION => true} {} {optimised, dynamic prediction (bonus)}
}
set sweep_builds {
  mux3     {} {READ_MUX4 false} {static, 3:1 register read muxes}
  nokeep   {} {KEEP_LEVELS false} {static, no keep attributes}
  nokeep3  {} {KEEP_LEVELS false READ_MUX4 false} {static, 3:1 read muxes, no keep}
  rising   {RF_FALLING_WRITE => false} {} {static, register file on rising edge}
  sdc50    {} {} {static, with a 50 MHz clock constraint}
}

proc slurp {f} { set h [open $f r]; set t [read $h]; close $h; return $t }
proc spit {f t} { set h [open $f w]; fconfigure $h -translation lf; puts -nonewline $h $t; close $h }
proc field {text label} {
  if {[regexp "${label}\[^:\\n\]*:\\s*(\[0-9,\]+)" $text -> v]} { return [string map {, ""} $v] }
  return "?"
}

if {![file exists quartus/top72.vhd]} { puts "Run this from the repository root."; exit 1 }
set args {}
foreach a $argv { foreach x [split $a ,] { if {$x ne ""} { lappend args $x } } }
set builds [concat $main_builds $sweep_builds]
if {[llength $args] == 0} { set args {baseline static dsp dynamic} }
if {$args eq "sweep"} { set args {}; foreach {n - - -} $builds { lappend args $n } }
foreach a $args {
  if {[lsearch -exact $builds $a] % 4 != 0} { puts "Unknown build: $a"; exit 1 }
}

# the compiler that runs this script, or quartus_sh from the PATH
set qsh quartus_sh
if {[info exists quartus(binpath)]} { set qsh [file join $quartus(binpath) quartus_sh] }

set root [pwd]
file mkdir build_quartus
set rows {}
foreach {name generics consts note} $builds {
  if {[lsearch -exact $args $name] < 0} continue
  set dir [file join $root build_quartus $name]
  file delete -force $dir
  file mkdir [file join $dir rtl]

  # ---- sources
  if {$name eq "baseline"} {
    set order $old_rtl
    foreach f $order { exec git show $baseline:rtl/$f.vhd > [file join $dir rtl $f.vhd] }
  } else {
    set order $new_rtl
    if {$name eq "oldisa"} {
      foreach f $order { exec git show 6521eee:rtl/$f.vhd > [file join $dir rtl $f.vhd] }
    } else {
    foreach f $order { file copy rtl/$f.vhd [file join $dir rtl] }
    }
  }
  foreach {k v} $consts {
    set p [file join $dir rtl cpu_pkg.vhd]
    if {![regsub "(constant\\s+$k\\s*:\\s*boolean\\s*:=\\s*)\\w+" [slurp $p] "\\1$v" t]} { puts "constant $k not found"; exit 1 }
    spit $p $t
  }
  set w [slurp quartus/top72.vhd]
  if {$generics ne ""} { set w [string map [list "--@GENERICS@" "generic map ($generics)"] $w] }
  spit [file join $dir top72.vhd] $w
  file copy $mif [file join $dir program.mif]

  # ---- project
  set q "set_global_assignment -name FAMILY \"Cyclone V\"\n"
  append q "set_global_assignment -name DEVICE 5CSEMA5F31C6\n"
  append q "set_global_assignment -name TOP_LEVEL_ENTITY top72\n"
  append q "set_global_assignment -name PROJECT_OUTPUT_DIRECTORY output_files\n"
  foreach f $order { append q "set_global_assignment -name VHDL_FILE rtl/$f.vhd\n" }
  append q "set_global_assignment -name VHDL_FILE top72.vhd\n"
  append q "set_global_assignment -name MIF_FILE program.mif\n"
  if {$name eq "sdc50"} {
    spit [file join $dir top72.sdc] "create_clock -name clk -period 20.0 \[get_ports clk\]\nderive_clock_uncertainty\n"
    append q "set_global_assignment -name SDC_FILE top72.sdc\n"
  }
  spit [file join $dir top72.qsf] $q
  spit [file join $dir top72.qpf] "PROJECT_REVISION = \"top72\"\n"

  # ---- compile
  puts "[clock format [clock seconds] -format %H:%M:%S]  $name: $note"
  flush stdout
  cd $dir
  set failed [catch {exec $qsh --flow compile top72 > compile.log 2>@1}]
  cd $root
  set sum [file join $dir output_files top72.fit.summary]
  if {$failed || ![file exists $sum]} {
    puts "    FAILED, see build_quartus/$name/compile.log"
    foreach l [lrange [regexp -all -inline -line {^\s*Error.*$} [slurp [file join $dir compile.log]]] 0 4] { puts "    $l" }
    lappend rows [list $name FAILED "" "" "" "" "" "" $note]
    continue
  }
  set t [slurp $sum]
  set fmax "?"
  set sta [file join $dir output_files top72.sta.rpt]
  if {[file exists $sta]} { regexp -line {^;\s*[0-9.]+ MHz\s*;\s*([0-9.]+) MHz\s*;\s*clk} [slurp $sta] -> fmax }
  set fit [file join $dir output_files top72.fit.rpt]
  if {[file exists $fit]} {
    # the table itself, not its entry in the report's table of contents
    set r [slurp $fit]
    if {[regexp -indices {\n; Fitter Resource Utilization by Entity[^\n]*;\n} $r at]} {
      set e [string first "\n\n" $r [lindex $at 1]]
      if {$e < 0} { set e end }
      spit build_quartus/$name.entities.txt [string range $r [lindex $at 0] $e]
    }
  }
  lappend rows [list $name [field $t {Logic utilization}] [field $t {Total registers}] \
    [field $t {Total pins}] [field $t {Total block memory bits}] [field $t {Total RAM Blocks}] \
    [field $t {Total DSP Blocks}] $fmax $note]
}

set head {Build ALMs Registers Pins RAM_bits RAM_blocks DSP Fmax_MHz Note}
set fmt "%-9s %7s %9s %5s %9s %10s %4s %9s  %s"
puts "\n[format $fmt {*}$head]"
set csv [join $head ,]\n
foreach r $rows {
  puts [format $fmt {*}$r]
  append csv [join [lrange $r 0 7] ,],\"[lindex $r 8]\"\n
}
spit build_quartus/results.csv $csv
puts "\nSaved build_quartus/results.csv and build_quartus/<build>.entities.txt"
