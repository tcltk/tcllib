###
# Author: Sean Woods, yoda@etoyoc.com
##
# TclOO routines to implement property tracking by class and object
###
package require Tcl 8.6 ;# tailcall
package require clay 0.10
package provide oo::meta 0.8

namespace eval ::oo::clay {
  namespace export *
}

namespace eval ::oo::meta {
  set dirty_classes {}
  namespace import ::clay::ancestors ::clay::args_to_dict ::clay::args_to_options
}

proc ::oo::meta::Branchget {class args} {
  set class [::oo::meta::normalize $class]
  set info [metadata $class]
  set result {}
  foreach {field value} [dict getnull $info {*}$args] {
    dict set result [string trimright $field :] $value
  }
  return $result
}
proc ::oo::meta::Branchset {class args} {
  set class [::oo::meta::normalize $class]
  ::oo::meta::rebuild $class
  ::clay::Info::Variable $class meta
  foreach {field value} [lindex $args end] {
    ::dict set meta {*}[lrange $args 0 end-1] [string trimright $field :]: $value
  }
}
proc ::oo::meta::Get {class args} {
  set class [::oo::meta::normalize $class]
  set info [metadata $class]
  set path [::clay::tree::storage $args]
  if {![dict exists $info {*}$path]} {
    return {}
  }
  return [dict get $info {*}$path]
}

proc ::oo::meta::Is {class args} {
  set class [::oo::meta::normalize $class]
  set info [metadata $class]
  return [string is [lindex $args 0] -strict [dict getnull $info {*}[lrange $args 1 end]]]
}

proc ::oo::meta::For {class args} {
  set class [::oo::meta::normalize $class]
  set info [metadata $class]
  uplevel 1 [list ::dict for [lindex $args 0] [dict get $info {*}[lrange $args 1 end-1]] [lindex $args end]]
}
proc ::oo::meta::leaf_add {class args} {
  set class [::oo::meta::normalize $class]
  set path [::clay::tree::storage [lindex $args 0]]
  if {[::info exists ::clay::local_property($class)]} {
    set result [dict getnull $::clay::local_property($class) {*}$path]
  }
  ladd result {*}[lrange $args 1 end]
  dict set ::clay::local_property($class) {*}$path $result
}
proc ::oo::meta::leaf_remove {class args} {
  set class [::oo::meta::normalize $class]
  if {![::info exists ::clay::local_property($class)]} return
  set path [::clay::tree::storage [lindex $args 0]]
  set result {}
  forearch element [dict getnull $::clay::local_property($class) {*}$path] {
    if { $element in [lrange $args 1 end]} continue
    lappend result $element
  }
  dict set ::clay::local_property($class) {*}$path $result
}
proc ::oo::meta::Merge {class args} {
  set class [::oo::meta::normalize $class]
  ::clay::tree::dictmerge ::clay::local_property($class) {*}$args
}
proc ::oo::meta::Map {class args} {
  set class [::oo::meta::normalize $class]
  set info [metadata $class]
  uplevel 1 [list ::dict map [lindex $args 0] [dict get $info {*}[lrange $args 1 end-1]] [lindex $args end]]
}
proc ::oo::meta::normalize class {
  set class ::[string trimleft $class :]
}
proc ::oo::meta::Set {class args} {
  set class [::oo::meta::normalize $class]
  ::oo::meta::rebuild $class
  ::clay::Info::Set $class {*}$args
}
proc ::oo::meta::With {class args} {
  set class [::oo::meta::normalize $class]
  set info [metadata $class]
  return [uplevel 1 [list ::dict with TEMPVAR {*}$args]]
}


proc ::oo::meta::localdata {class args} {
  if {![::info exists ::clay::local_property($class)]} {
    return {}
  }
  if {[::llength $args]==0} {
    return $::clay::local_property($class)
  }
  return [::dict getnull $::clay::local_property($class) {*}$args]
}

proc ::oo::meta::metadata {class {force 0}} {
  set class [::oo::meta::normalize $class]
  ###
  # Destroy the cache of all derivitive classes
  ###
  if {$force} {
    unset -nocomplain ::oo::meta::cached_property
    unset -nocomplain ::oo::meta::cached_hierarchy
  } else {
    variable dirty_classes
    foreach dclass $dirty_classes {
      foreach {cclass cancestors} [array get ::oo::meta::cached_hierarchy] {
        if {$dclass in $cancestors} {
          unset -nocomplain ::oo::meta::cached_property($cclass)
          unset -nocomplain ::oo::meta::cached_hierarchy($cclass)
        }
      }
      if {![::info exists ::clay::local_property($dclass)]} continue
      if {[dict getnull $::clay::local_property($dclass) classinfo type:] eq "core"} {
        if {$dclass ni $::clay::dialect::core_classes} {
          lappend ::clay::dialect::core_classes $dclass
        }
      }
    }
    set dirty_classes {}
  }

  ###
  # If the cache is available, use it
  ###
  variable cached_property
  if {![::info exists cached_property($class)]} {
    ###
    # Build a cache of the hierarchy and the
    # aggregate metadata for this class and store
    # them for future use
    ###
    variable cached_hierarchy
    set metadata {}
    set stack {}
    variable local_property
    set cached_hierarchy($class) [::oo::meta::ancestors $class]
    foreach aclass $cached_hierarchy($class) {
      set metadata [::clay::tree::dictmerge metadata [localdata $aclass]]
    }
    set metadata [::clay::tree::dictmerge metadata {classinfo {type: {}}} [localdata $class]]
    set cached_property($class) [clay::tree::sanitize $metadata]
  }
  return $cached_property($class)
}

proc ::oo::meta::rebuild args {
  foreach class $args {
    if {$class ni $::oo::meta::dirty_classes} {
      lappend ::oo::meta::dirty_classes $class
    }
  }
}

proc ::oo::meta::search args {
  variable local_property

  set path [::clay::tree::storage [lrange $args 0 end-1]]
  set value [lindex $args end]

  set result {}
  foreach {class info} [array get local_property] {
    if {[dict exists $info {*}$path:]} {
      if {[string match [dict get $info {*}$path:] $value]} {
        lappend result $class
      }
      continue
    }
    if {[dict exists $info {*}$path]} {
      if {[string match [dict get $info {*}$path] $value]} {
        lappend result $class
      }
    }
  }
  return $result
}


proc ::oo::define::meta {args} {
  set class [lindex [::info level -1] 1]
  if {[lindex $args 0] in "cget set branchset"} {
    ::oo::meta::info $class {*}$args
  } else {
    ::oo::meta::info $class set {*}$args
  }
}

oo::define oo::class {
  method meta {submethod args} {
    tailcall ::oo::meta::info [self] $submethod {*}$args
  }
}

oo::define oo::object {
  ###
  # title: Provide access to meta data
  # format: markdown
  # description:
  # The *meta* method allows an object access
  # to a combination of its own meta data as
  # well as to that of its class
  ###
  method meta {submethod args} {
    my variable clay claycache clayorder config option_canonical
    if {![info exists clay]} {set clay {}}
    if {![info exists claycache]} {set claycache {}}
    if {![info exists config]} {set config {}}
    if {![info exists clayorder] || [llength $clayorder]==0} {
      set clayorder {}
      if {[dict exists $clay cascade]} {
        dict for {f v} [dict get $clay cascade] {
          if {$f eq "."} continue
          if {[info commands $v] ne {}} {
            lappend clayorder $v
          }
        }
      }
      lappend clayorder {*}[::clay::ancestors [info object class [self]] {*}[lreverse [info object mixins [self]]]]
    }
    switch $submethod {
      cget {
        ###
        # submethod: cget
        # arguments: ?*path* ...? *field*
        # format: markdown
        # description:
        # Retrieve a value from the local objects **meta** dict
        # or from the class' meta data. Values are searched in the
        # following order:
        # 0. (If path length==1) From the _config array
        # 1. From the local dict as **path** **field:**
        # 2. From the local dict as **path** **field**
        # 3. From class meta data as const **path** **field:**
        # 4. From class meta data as const **path** **field**
        # 5. From class meta data as **path** **field:**
        # 6. From class meta data as **path** **field**
        ###
        set path [::clay::tree::storage [lrange $args 0 end-1]]
        set field [string trim [lindex $args end] :]
        if {[dict exists $clay {*}$path $field:]} {
          return [dict get $clay {*}$path $field:]
        }
        if {[dict exists $clay {*}$path $field]} {
          return [dict get $clay {*}$path $field]
        }
        foreach mclass $clayorder {
          set class_metadata [::oo::meta::localdata $mclass]
          if {[dict exists $class_metadata const {*}$path $field:]} {
            return [dict get $class_metadata const {*}$path $field:]
          }
          if {[dict exists $class_metadata const {*}$path $field]} {
            return [dict get $class_metadata const {*}$path $field]
          }
          if {[dict exists $class_metadata const {*}$path $field]} {
            return [dict get $class_metadata const {*}$path $field]
          }
          if {[dict exists $class_metadata {*}$path $field:]} {
            return [dict get $class_metadata {*}$path $field:]
          }
          if {[dict exists $class_metadata {*}$path $field]} {
            return [dict get $class_metadata {*}$path $field]
          }
        }
        return {}
      }
      is {
        set value [my meta cget {*}[lrange $args 1 end]]
        return [string is [lindex $args 0] -strict $value]
      }
      for -
      map {
        set info {}
        foreach mclass [lreverse $clayorder] {
          ::clay::tree::dictmerge info [::oo::meta::metadata $mclass]
        }
        ::clay::tree::dictmerge info $clay
        set path [::clay::tree::storage [lrange $args 1 end]]
        uplevel 1 [list ::dict $submethod [lindex $args 0] [dict get $info {*}$path]]
      }
      with {
        upvar 1 TEMPVAR info
        foreach mclass [lreverse $clayorder] {
          ::clay::tree::dictmerge info [::oo::meta::metadata $mclass]
        }
        ::clay::tree::dictmerge info $clay
        return [uplevel 1 [list dict with TEMPVAR {*}$args]]
      }
      dump {
        foreach mclass [lreverse $clayorder] {
          ::clay::tree::dictmerge info [::oo::meta::metadata $mclass]
        }
        ::clay::tree::dictmerge info $clay
        return $info
      }
      set {
        set path [::clay::tree::storage [lrange $args 0 end]]
        dict set clay {*}$path [lindex $args end]
      }
      append -
      incr -
      lappend -
      set -
      unset -
      update {
        return [dict $submethod clay {*}$args]
      }
      branchset {
        foreach {field value} [lindex $args end] {
          dict set clay {*}[::clay::tree::storage [lrange $args 0 end-1]] [string trimright $field :]: $value
        }
      }
      rmerge -
      merge {
        ::clay::tree::dictmerge clay {*}$args
        return $clay
      }
      exists {
        set path [::clay::tree::storage $args]
        foreach mclass [lreverse $clayorder] {
          if {[dict exists [::oo::meta::localdata $mclass] {*}$path]} {
            return 1
          }
        }
        if {[dict exists $clay {*}path]} {
          puts [list [self] mata exists FOUND (CLAY)]
          return 1
        }
        return 0
      }
      get -
      getnull {
        set path [::clay::tree::storage $args]
        if {[llength $path]==0} {
          # Do a full dump of clay data
          set result {}
          # Search in the in our list of classes for an answer
          foreach class $clayorder {
            ::clay::tree::dictmerge result [::oo::meta::localdata $class]
          }
          ::clay::tree::dictmerge result $clay
          return [::clay::tree::sanitize $result]
        }
        if {[dict exists $clay {*}$path] && ![dict exists $clay {*}$path .]} {
          # Path is a leaf
          return [dict get $clay {*}$path]
        }
        # Search in our local cache
        if {[my meta search $path value isleaf]} {
          if {!$isleaf} {
            return [clay::tree::sanitize $value]
          } else {
            return $value
          }
        }
        set found 0
        set branch [dict exists $clay {*}$path .]
        foreach class $clayorder {
          if {[::clay::Info::exists $class {*}$path .]} {
            set found 1
            break
          }
          if {!$branch && [::clay::Info::exists $class {*}$path]} {
            set result [::clay::Info::dget $class {*}$path]
            my meta cache $path $result
            return $result
          }
        }
        # Path is a branch
        set result [dict getnull $clay {*}$path]
        foreach class $clayorder {
          if {![::clay::Info::exists $class {*}$path .]} continue
          ::clay::tree::dictmerge result [::clay::Info::dget $class {*}$path]
        }
        my meta cache $path $result
        return [clay::tree::sanitize $result]
      }
      branchget {
        set result {}
        set path [::clay::tree::storage $args]
        foreach mclass $clayorder {
          foreach {field value} [dict getnull [::oo::meta::localdata $mclass] {*}$path] {
            dict set result [string trimright $field :] $value
          }
        }
        foreach {field value} [dict getnull $clay {*}$path] {
          dict set result [string trimright $field :] $value
        }
        return $result
      }
      flush {
        set claycache {}
        set clayorder [::clay::ancestors [info object class [self]] {*}[lreverse [info object mixins [self]]]]
      }
      mixin {
        ###
        # Mix in the class
        ###
        my meta flush
        set prior  [info object mixins [self]]
        set newmixin {}
        foreach item $args {
          lappend newmixin ::[string trimleft $item :]
        }
        set newmap $args
        foreach class $prior {
          if {$class ni $newmixin} {
            set script [::clay::Info::search $class mixin/ unmap-script]
            if {[string length $script]} {
              if {[catch $script err errdat]} {
                puts stderr "[self] MIXIN ERROR POPPING $class:\n[dict get $errdat -errorinfo]"
              }
            }
          }
        }
        ::oo::objdefine [self] mixin {*}$args
        set clayorder {}
        ###
        # Build a compsite map of all ensembles defined by the object's current
        # class as well as all of the classes being mixed in
        ###
        my InitializePublic
        foreach class $newmixin {
          if {$class ni $prior} {
            set script [::clay::Info::search $class mixin/ map-script]
            if {[string length $script]} {
              if {[catch $script err errdat]} {
                puts stderr "[self] MIXIN ERROR PUSHING $class:\n[dict get $errdat -errorinfo]"
              }
            }
          }
        }
        foreach class $newmixin {
          set script [::clay::Info::search $class mixin/ react-script]
          if {[string length $script]} {
            if {[catch $script err errdat]} {
              puts stderr "[self] MIXIN ERROR PEEKING $class:\n[dict get $errdat -errorinfo]"
            }
            break
          }
        }
      }
      mixinmap {
        if {![dict exists $clay .mixin]} {
          dict set clay .mixin {}
        }
        if {[llength $args]==0} {
          return [dict get $clay .mixin]
        } elseif {[llength $args]==1} {
          return [dict getnull $clay .mixin [lindex $args 0]]
        } else {
          dict for {slot classes} $args {
            dict set clay .mixin $slot $classes
          }
          set classlist {}
          dict for {item class} [dict get $clay .mixin] {
            if {$class ne {}} {
              lappend classlist $class
            }
          }
          my meta mixin {*}[lreverse $classlist]
        }
        return [dict get $clay .mixin]
      }
      cache {
        set path [lindex $args 0]
        set value [lindex $args 1]
        dict set claycache $path $value
      }
      search {
        set path [lindex $args 0]
        upvar 1 [lindex $args 1] value [lindex $args 2] isleaf
        set isleaf [expr {![dict exists $claycache $path .]}]
        if {[dict exists $claycache $path]} {
          set value [dict get $claycache $path]
          return 1
        }
        return 0
      }
      default {
        set mdata {}
        foreach mclass $clayorder {
          ::clay::tree::dictmerge mdata [::oo::meta::localdata $mclass]
        }
        ::clay::tree::dictmerge mdata $clay
        return [dict $submethod $mdata {*}$args]
      }
    }
  }

}

###
# Build the ::oo::meta::info ensemble
###
::apply {{} {
set map {}
dict set map branchget ::oo::meta::Branchget
dict set map branchset ::oo::meta::Branchset
dict set map cget ::clay::Info::cget
dict set map dump ::oo::meta::metadata
dict set map exists ::clay::Info::exists
dict set map for ::oo::meta::For
dict set map get ::oo::meta::Get
dict set map getnull ::oo::meta::Get
dict set map is ::oo::meta::Is
dict set map leaf_add ::oo::meta::leaf_add
dict set map leaf_remove ::oo::meta::leaf_remove

dict set map map ::oo::meta::Map
dict set map merge ::oo::meta::Merge
dict set map rebuild ::oo::meta::rebuild
dict set map set ::oo::meta::Set
dict set map with ::oo::meta::With

foreach {procname} {append incr update} {
  set method [string tolower $procname]
  dict set map $method ::oo::meta::${procname}
  proc ::oo::meta::${procname} {class args} [string map [list %method% $method] {
    set class [::oo::meta::normalize $class]
    ::oo::meta::rebuild $class
    ::dict %method% ::clay::local_property($class) {*}[::clay::tree::storage [lrange $args 0 end-1]] [lindex $args end]
  }]
}

foreach {procname} {exists filter info keys remove replace size values} {
  set method [string tolower $procname]
  dict set map $method ::oo::meta::${procname}
  proc ::oo::meta::${procname} {class args} [string map [list %method% $method] {
    set class [::oo::meta::normalize $class]
    ::dict %method% [metadata $class] {*}$args
  }]
}
  namespace eval ::oo::meta [list namespace ensemble create -command ::oo::meta::info -map $map -parameters class]
}
}
