###
# The metaclass for all practcl objects
###
::clay::define ::practcl::metaclass {
  superclass ::clay::yggdrasil
  Dict define {}
  method _MorphPatterns {} {
    return {{@name@} {::practcl::@name@} {::practcl::*@name@} {::practcl::*@name@*}}
  }

  Ensemble define::_preamble {} {
    my variable define
    if {![info exists define]} {
      set define {}
    }
  }
  Ensemble define::add {field args} {
    if {![dict exists $define $field]} {
      dict set define $field {}
    }
    foreach arg $args {
      if {$arg ni [dict get $define $field]} {
        dict lappend define $field $arg
      }
    }
    return [dict get $define $field]
  }
  Ensemble define::dump {} {
    return $define
  }
  Ensemble define::exists field {
    return [dict exists $define $field]
  }
  Ensemble {define get} {field {default {}}} {
    if {[dict exists $define $field]} {
      return [dict get $define $field]
    }
    return $default
  }
  Ensemble {define getnull} {field {default {}}} {
    if {[dict exists $define $field]} {
      return [dict get $define $field]
    }
    return $default
  }
  Ensemble {define cget} {field {default {}}} {
    if {[dict exists $define $field]} {
      return [dict get $define $field]
    }
    return $default
  }
  Ensemble define::remove {field args} {
    if {![dict exists $define $field]} {
      return
    }
    set olist [dict get $define $field]
    set nlist {}
    foreach arg $olist {
      if {$arg in $args} continue
      lappend nlist $arg
    }
    dict set define $field $nlist
    return $nlist
  }
  Ensemble define::set {args} {
    if {[llength $args]==1} {
      set arglist [lindex $args 0]
    } else {
      set arglist $args
    }
    dict for {f v} $arglist {
      dict set define $f $v
    }
    if {[dict exists $arglist class]} {
      my select
    }
  }

  method graft args {
    return [my clay delegate {*}$args]
  }

  method initialize {} {}

  method morph classname {
    if {$classname ne {}} {
      set map [list @name@ $classname]
      foreach pattern [string map $map [my _MorphPatterns]] {
        set pattern [string trim $pattern]
        set matches [info commands $pattern]
        if {![llength $matches]} continue
        set class [lindex $matches 0]
        break
      }
      set mixinslot {}
      foreach {slot pattern} {
        distribution ::practcl::distribution*
        product      ::practcl::product*
        toolset      ::practcl::toolset*
      } {
        if {[string match $pattern $class]} {
           set mixinslot $slot
           break
        }
      }
      if {$mixinslot ne {}} {
        my clay mixinmap $mixinslot $class
      } elseif {[info command $class] ne {}} {
        if {[info object class [self]] ne $class} {
          ::oo::objdefine [self] class $class
          ::practcl::debug [self] morph $class
           my define set class $class
        }
      } else {
        error "[self] Could not detect class for $classname"
      }
    }
    set script [my Define_get oodefine]
    if {[string length $script]} {
      ::oo::objdefine [self] $script
    }
  }

  method script script {
    eval $script
  }

  method select {} {
    set class [my Define_get class]
    if {$class ne {}} {
      my morph $class
    } else {
      set script [my Define_get oodefine]
      if {[string length $script]} {
        ::oo::objdefine [self] $script
      }
    }
  }

  method source filename {
    source $filename
  }
}
