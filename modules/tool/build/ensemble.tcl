::namespace eval ::tool::define {}

if {![info exists ::tool::dirty_classes]} {
  set ::tool::dirty_classes {}
}

###
# Monkey patch oometa's rebuild function to
# include a notifier to tool
###
proc ::oo::meta::rebuild args {
  foreach class $args {
    if {$class ni $::oo::meta::dirty_classes} {
      lappend ::oo::meta::dirty_classes $class
    }
    if {$class ni $::tool::dirty_classes} {
      lappend ::tool::dirty_classes $class
    }
  }
}

###
# title: Define an ensemble method for this agent
###
::proc ::tool::define::method {rawmethod args} {
  set tclargs   {}
  set argstyle  {}
  set argspec   {}
  switch [llength $args] {
    0 {
      error "Need at least a body"
    }
    1 {
      # Only a body
      set tclargs args
      set body [lindex $args 0]
    }
    2 {
      lassign $args tclargs body
    }
    3 {
      lassign $args argstyle argspec body
    }
    4 {
      lassign $args tclargs argstyle argspec body
    }
    default {
      error "Usage: Ensemble name ?arglist? ?argstyle argspec? body"
    }
  }
  set class [current_class]
  #if {$::clay::trace>2} {
  #  puts [list $class Ensemble $rawmethod $argspec $body]
  #}
  if {[string first : $rawmethod] > 0} {
    set mlist [split $rawmethod "::"]
    set ensemble [string trim [lindex $mlist 0] :/]
    set method   [string trim [lindex $mlist 2] :/]
  } else {
    set ensemble {}
    set method {}
    lassign $rawmethod ensemble methodlist
    set method [lindex $methodlist 0]
    if {[llength $methodlist]==0} {
      ::oo::define $class method $rawmethod {*}$args
      return
    }
    if {[llength $methodlist] > 1} {
      $class clay set method_ensemble $ensemble $method aliases: [lrange $methodlist 1 end]
    }
  }
  if {[string index $method 0] eq "_"} {
    $class clay set method_ensemble $ensemble $method $body
    return
  }
  set realmethod  [string totitle $ensemble]_${method}
  set realbody {}
  if {$argstyle eq "dictargs"} {
    append realbody "::dictargs::parse \{$argspec\} \$args" \n
  }
  if {[$class clay exists method_ensemble $ensemble _preamble]} {
    append realbody [$class clay get method_ensemble $ensemble _preamble] \n
  }
  append realbody $body
  if {$method eq "default"} {
    $class clay set method_ensemble $ensemble $method: "tailcall my $realmethod \$method {*}\$args"
    if {$argstyle eq "dictargs"} {
      oo::define $class method $realmethod [list method {*}$tclargs [list args $argspec]] $realbody
    } else {
      oo::define $class method $realmethod [list method {*}$tclargs] $realbody
    }
  } else {
    $class clay set method_ensemble $ensemble $method: "tailcall my $realmethod {*}\$args"
    if {$argstyle eq "dictargs"} {
      oo::define $class method $realmethod [list {*}$tclargs [list args $argspec]] $realbody
    } else {
      oo::define $class method $realmethod $tclargs $realbody
    }
  }
  if {$::clay::trace>2} {
    puts [list $class clay set method_ensemble/ $ensemble [string trim $method :/]  ...]
  }
}


###
# topic: 354490e9e9708425a6662239f2058401946e41a1
# description: Creates a method which exports access to an internal dict
###
proc ::tool::define::dictobj args {
  dict_ensemble {*}$args
}
proc ::tool::define::dict_ensemble {methodname varname {cases {}}} {
  set class [current_class]
  set initial [dict getnull $cases initialize]
  ::clay::define::Dict $varname $initial
  set map [list %CLASS% $class %METHOD% $methodname %PRIVATE% [string totitle $methodname]  %VARNAME% $varname %INITIAL% $initial]
  foreach {name body} $cases {
    dict set map %SUBMETHOD% $name
    ::clay::define::Ensemble [list $methodname $name] args [string map $map $body]
  }
  set methoddata [::oo::meta::info $class get method_ensemble $methodname]
  foreach {name arglist body} {
    _preamble {} {
      my variable %VARNAME%
    }
    add args {
      set field [string trimright [lindex $args 0] :]
      set data [dict getnull $%VARNAME% $field]
      foreach item [lrange $args 1 end] {
        if {$item ni $data} {
          lappend data $item
        }
      }
      dict set %VARNAME% $field $data
    }
    remove args {
      set field [string trimright [lindex $args 0] :]
      set data [dict getnull $%VARNAME% $field]
      set result {}
      foreach item $data {
        if {$item in $args} continue
        lappend result $item
      }
      dict set %VARNAME% $field $result
    }
    initial {} {
      return [dict rmerge [my meta branchget %VARNAME%] {%INITIAL%}]
    }
    reset {} {
      set %VARNAME% [dict rmerge [my meta branchget %VARNAME%] {%INITIAL%}]
      return $%VARNAME%
    }
    dump {} {
      return $%VARNAME%
    }
    append args {
      return [dict %SUBMETHOD% %VARNAME% {*}$args]
    }
    incr args {
      return [dict %SUBMETHOD% %VARNAME% {*}$args]
    }
    lappend args {
      return [dict %SUBMETHOD% %VARNAME% {*}$args]
    }
    set args {
      return [dict %SUBMETHOD% %VARNAME% {*}$args]
    }
    unset args {
      return [dict %SUBMETHOD% %VARNAME% {*}$args]
    }
    update args {
      return [dict %SUBMETHOD% %VARNAME% {*}$args]
    }
    branchset args {
      foreach {field value} [lindex $args end] {
        dict set %VARNAME% {*}[lrange $args 0 end-1] [string trimright $field :]: $value
      }
    }
    rmerge args {
      set %VARNAME% [dict rmerge $%VARNAME% {*}$args]
      return $%VARNAME%
    }
    merge args {
      set %VARNAME% [dict rmerge $%VARNAME% {*}$args]
      return $%VARNAME%
    }
    replace args {
      set %VARNAME% [dict rmerge $%VARNAME% {%INITIAL%} {*}$args]
    }
    default args {
      return [::dict $method $%VARNAME% {*}$args]
    }
  } {
    if {[dict exists $methoddata $name]} continue
    dict set map %SUBMETHOD% $name
    ::clay::define::Ensemble [list $methodname $name] $arglist [string map $map $body]
  }
}

proc ::tool::define::arrayobj args {
  array_ensemble {*}$args
}

###
# topic: 354490e9e9708425a6662239f2058401946e41a1
# description: Creates a method which exports access to an internal array
###
proc ::tool::define::array_ensemble {methodname varname {cases {}}} {
  set class [current_class]
  set initial [dict getnull $cases initialize]
  ::clay::define::Array $varname $initial
  set map [list %CLASS% $class %METHOD% $methodname %PRIVATE% [string totitle $methodname]  %VARNAME% $varname %INITIAL% $initial]
  foreach {name body} $cases {
    ::clay::define::Ensemble [list $methodname $name] args [string map $map $body]
  }
  set methoddata [::oo::meta::info $class get method_ensemble $methodname]
  foreach {name arglist body} {
    _preamble {} {
      my variable %VARNAME%
    }
    Get {field} {
      if {[info exists %VARNAME%($field)]} {
        return $%VARNAME%($field)
      }
      return [my clay getnull %VARNAME% $field]
    }
    Exists field {
      return [info exists %VARNAME%($field)]
    }
    reset {} {
      ::array unset %VARNAME% *
      foreach {field value} [my meta getnull %VARNAME%] {
        set %VARNAME%([string trimright $field :]) $value
      }
      ::array set %VARNAME% {%INITIAL%}
      return [array get %VARNAME%]
    }
    ni value {
      set field [string trimright [lindex $args 0] :]
      set data [my %PRIVATE%_Get $field]
      return [expr {$value ni $data}]
    }
    in value {
      set field [string trimright [lindex $args 0] :]
      set data [my %PRIVATE%_Get $field]
      return [expr {$value in $data}]
    }
    add args {
      set field [string trimright [lindex $args 0] :]
      set data [my %PRIVATE%_Get $field]
      foreach item [lrange $args 1 end] {
        if {$item ni $data} {
          lappend data $item
        }
      }
      set %VARNAME%($field) $data
    }
    remove args {
      set field [string trimright [lindex $args 0] :]
      set data [my %PRIVATE%_Get $field]
      set result {}
      foreach item $data {
        if {$item in $args} continue
        lappend result $item
      }
      set %VARNAME%($field) $result
    }
    dump {} {
      set result {}
      foreach {var val} [my meta getnull %VARNAME%] {
        dict set result [string trimright $var :] $val
      }
      foreach {var val} [lsort -dictionary -stride 2 [array get %VARNAME%]] {
        dict set result [string trimright $var :] $val
      }
      return $result
    }
    exists args {
      set field [string trimright [lindex $args 0] :]
      set data [my %PRIVATE%_Exists $field]
    }
    getnull args {
      set field [string trimright [lindex $args 0] :]
      set data [my %PRIVATE%_Get $field]
    }
    get field {
      set field [string trimright $field :]
      set data [my %PRIVATE%_Get $field]
    }
    set args {
      set field [string trimright [lindex $args 0] :]
      ::set %VARNAME%($field) {*}[lrange $args 1 end]
    }
    append args {
      set field [string trimright [lindex $args 0] :]
      set data [my %PRIVATE%_Get $field]
      ::append data {*}[lrange $args 1 end]
      set %VARNAME%($field) $data
    }
    incr args {
      set field [string trimright [lindex $args 0] :]
      ::incr %VARNAME%($field) {*}[lrange $args 1 end]
    }
    lappend args {
      set field [string trimright [lindex $args 0] :]
      set data [my %PRIVATE%_Get $field]
      lappend data {*}[lrange $args 1 end]
      set %VARNAME%($field) $data
    }
    branchset args {
      foreach {field value} [lindex $args end] {
        set %VARNAME%([string trimright $field :]) $value
      }
    }
    rmerge args {
      foreach arg $args {
        my %VARNAME% branchset $arg
      }
    }
    merge args {
      foreach arg $args {
        my %VARNAME% branchset $arg
      }
    }
    default args {
      return [::array $method %VARNAME% {*}$args]
    }
  } {
    if {[dict exists $methoddata $name]} continue
    ::clay::define::Ensemble [list $methodname $name] $arglist [string map $map $body]
  }
}

