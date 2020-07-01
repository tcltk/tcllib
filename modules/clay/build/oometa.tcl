namespace eval ::clay {}
namespace eval ::clay::Info {
  namespace import ::clay::ancestors
}

proc ::clay::Info::branch {class args} {
  Variable $class clay
  set path [::clay::tree::storage $args]
  if {[::info exists clay] && [dict exists $clay {*}$path .]} {
    # Branch annotation exists
    return
  }
  dict set clay {*}$path . {}
}

proc ::clay::Info::exists {class args} {
  Variable $class clay
  if {![info exists clay]} {
    return 0
  }
  set path [::clay::tree::storage $args]
  if {[dict exists $clay {*}$path]} {
    return 1
  }
  if {[dict exists $clay {*}[lrange $path 0 end-1] [lindex $path end]:]} {
    return 1
  }
  return 0
}

proc ::clay::Info::dump {class args} {
  Variable $class clay
  if {![::info exist clay]} {
    return {}
  }
  return $clay
}

proc ::clay::Info::dget {class args} {
  Variable $class clay
  if {![info exists clay]} {
    return {}
  }
  set path [::clay::tree::storage $args]
  if {[dict exists $clay {*}$path]} {
    return [dict get $clay {*}$path]
  }
  if {[dict exists $clay {*}[lrange $path 0 end-1] [lindex $path end]:]} {
    return [dict get $clay {*}[lrange $path 0 end-1] [lindex $path end]:]
  }
  return {}
}

proc ::clay::Info::is_branch {class args} {
  Variable $class clay
  if {![info exists clay]} {
    return 0
  }
  set path [::clay::tree::storage $args]
  return [dict exists $clay {*}$path .]
}

proc ::clay::Info::get {class args} {
  Variable $class clay
  if {![info exists clay]} {
    return {}
  }
  set path [::clay::tree::storage $args]
  if {[llength $path]==0} {
    return $clay
  }
  if {[dict exists $clay {*}$path .]} {
    return [::clay::tree::sanitize [dict get $clay {*}$path]]
  }
  if {[dict exists $clay {*}$path]} {
    return [dict get $clay {*}$path]
  }
  if {[dict exists $clay {*}[lrange $path 0 end-1] [lindex $path end]:]} {
    return [dict get $clay {*}[lrange $path 0 end-1] [lindex $path end]:]
  }
  return {}
}
proc ::clay::Info::find {class args} {
  Variable $class clay
  set path [::clay::tree::storage $args]
  if {![info exists clay]} {
    set clay {}
  }
  set clayorder [::clay::ancestors $class]
  set found 0
  if {[llength $path]==0} {
    set result [dict create . {}]
    foreach class $clayorder {
      ::clay::tree::dictmerge result [::oo::meta::localdata $class]
    }
    return [::clay::tree::sanitize $result]
  }
  foreach class $clayorder {
    if {[exists $class {*}$path .]} {
      # Found a branch break
      set found 1
      break
    }
    if {[exists $class {*}$path]} {
      # Found a leaf. Return that value immediately
      return [get $class {*}$path]
    }
    if {[dict exists $clay {*}[lrange $path 0 end-1] [lindex $path end]:]} {
      return [dict get $clay {*}[lrange $path 0 end-1] [lindex $path end]:]
    }
  }
  if {!$found} {
    return {}
  }
  set result {}
  # Leaf searches return one data field at a time
  # Search in our local dict
  # Search in the in our list of classes for an answer
  foreach aclass [lreverse $clayorder] {
    ::clay::tree::dictmerge result [dget $aclass {*}$path]
  }
  return [::clay::tree::sanitize $result]
}
proc ::clay::Info::merge {class args} {
  Variable $class clay
  if {![info exists clay]} {
    set clay {}
  }
  foreach arg $args {
    ::clay::tree::dictmerge clay {*}$args
  }
}
# Do nothing
proc ::clay::Info::noop {args} {
}
proc ::clay::Info::search {class args} {
  foreach aclass [::clay::ancestors $class] {
    if {[exists $aclass {*}$args]} {
      return [get $aclass {*}$args]
    }
  }
}
proc ::clay::Info::Set {class args} {
  ::clay::tree::dictset ::clay::local_property($class) {*}$args
}
proc ::clay::Info::Unset {class args} {
  Variable $class clay
  dict unset clay {*}$args
}

proc ::clay::Info::Variable {class varname} {
  set varn ::clay::local_property($class)
  uplevel 1 [list upvar #0 $varn $varname]
}

namespace eval ::clay::Info {
  foreach command [info command ::clay::Info::*] {
    dict set map [string tolower [namespace tail $command]] $command
  }
  dict set map getnull ::clay::Info::get
  namespace ensemble create -map $map -parameters class -command ::clay::Info
  unset map
}

