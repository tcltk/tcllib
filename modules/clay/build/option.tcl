###
# Modify the fundamental clay::object class to add Tk-like Option handling
###
clay::define ::clay::object {

  ###
  # A public method to expose the private Config_ methods. These
  # methods access and alter an internal dictionary named config.
  ###
  method config {method args} {
    tailcall my Config_${method} {*}$args
  }

  ###
  # Adds a value to an entry in the config dict
  ###
  method Config_add {field args} {
    my variable config
    set value [dict getnull $config $field]
    foreach item $args {
      if {$item ni $value} {
        lappend value $item
      }
    }
    dict set config $field $value
  }

  ###
  # Returns the default value for field as specified in the default
  # attribute for field's definition. If default-command was specified
  # that script is evaluated instead.
  ###
  method Config_Default field {
    set info [my clay get option]
    set getcmd [dict getnull $info default-command]
    if {$getcmd ne {}} {
      return [{*}[string map [list %field% $field %self% [namespace which my]] $getcmd]]
    } else {
      return [dict getnull $info default]
    }
  }

  ###
  # Returns the entire contents of the config dictionary
  ###
  method Config_dump {} {
    my variable config
    return $config
  }

  ###
  # Returns true if field exists in the internal config dictionary.
  ###
  method Config_exists field {
    my variable config
    return [dict exists $config $field]
  }

  ###
  # Returns a value. If the value exists in the internal config
  # dictionary, that value is returned. If that value does not exist,
  # an alias for that field is sought out. If that value still does not
  # exist, the internal option system is consulted for a default value.
  # If that does not exist, the option section of clay is consulted
  ###
  method Config_get {field args} {
    my variable config option_canonical option_getcmd css
    set field [string trimleft $field -]
    if {[info exists option_canonical($field)]} {
      set field $option_canonical($field)
    }
    if {[info exists option_getcmd($field)]} {
      return [eval $option_getcmd($field)]
    }
    if {[dict exists $config $field]} {
      return [dict get $config $field]
    }
    if {[llength $args]} {
      return [lindex $args 0]
    }
    return [my clay get option $field default]
  }

  ###
  # Return the ID of this node. If no id was set, a new id is randomly generated
  # as a shortened GUUID.
  ###
  method Config_id args {
    my variable config
    if {[llength $args]} {
      my Config_set id [lindex $args 0]
      my Config_label [lindex $args 0]
    }
    if {![dict exists $config id] || [dict get $config id] eq {}} {
      dict set config id [::clay::uuid::short]
    }
    return [dict get $config id]
  }

  ###
  # Trigger special behaviors to key/value fields in the initial
  # configuration of a node.
  ###
  method Config_initialize args {
    set mixinmap {}
    dict for {opt optinfo} [my clay get option] {
      if {[dict getnull $optinfo class] != "mixin"} continue
      dict set mixinmap $opt [my Config_Mixin $opt [dict get $optinfo default]]
    }

    if {[dict size $mixinmap]} {
      my clay mixinmap {*}$mixinmap
    }
  }

  ###
  # Set or access the label field in the config dictionary
  ###
  method Config_label args {
    my variable config
    if {[llength $args]} {
      set flags [dict getnull $config label]
      lappend flags {*}$args
      dict set config label [lsort -dictionary -unique $flags]
    }
    return [dict getnull $config label]
  }

  ###
  # Merge the contents of dictargs with the internal config dictionary
  ###
  method Config_merge dictargs {
    my variable config option_canonical
    set rawlist $dictargs
    set dictargs {}
    set mixinmap {}
    foreach {field val} $rawlist {
      set field [string trim $field -:/]
      if {[info exists option_canonical($field)]} {
        set field $option_canonical($field)
      }
      if {$field eq "mixinmap"} {
        my clay mixinmap {*}$val
      } elseif {$field eq "delegate"} {
        my clay delegate {*}$val
      } else {
        dict set dictargs $field $val
      }
    }
    foreach {field val} $dictargs {
      if {[my clay get option $field class] eq "mixin"} {
        my clay mixinmap $field [my Config_Mixin $field $val]
      }
    }
    #if {[dict size $mixinmap]} {
    #  my clay mixinmap {*}$mixinmap
    #}
    ###
    # Validate all inputs
    ###
    foreach {field val} $dictargs {
      set script [my clay get option $field validate-command]
      if {$script ne {}} {
        dict set dictargs $field [eval [string map [list %field% [list $field] %value% [list $val] %self% [namespace which my]] $script]]
      }
    }
    ###
    # Apply all inputs with special rules
    ###
    foreach {field val} $dictargs {
      set script [my clay get option $field set-command]
      dict set config $field $val
      if {$script ne {}} {
        {*}[string map [list %field% [list $field] %value% [list $val] %self% [namespace which my]] $script]
      }
    }
    return $dictargs
  }

  ###
  # Calculate an class mixin name from a field/value pair
  ###
  method Config_Mixin {field value} {
    set pattern [my clay get option $field pattern]
    set default [my clay get option $field default]
    if {$value eq {}} {
      return "${pattern}.${default}"
    }
    if {[string index $value 0] eq ":" && [info commands $value] ne {}} {
      return $value
    }
    foreach trial {
      {${pattern}.$value}
      {${pattern}::$value}
      {${pattern}::${field}.$value}
      {${pattern}::${field}.${default}.$value}
      {::clay::tk::${field}.$value}
      {::clay::tk::$value}
    } {
      set str [subst $trial]
      if {[info commands $str] ne {}} {
        return $str
      }
    }
    return "${pattern}.${default}"
  }

  ###
  # Remove an element from a config dictionary value
  ###
  method Config_remove {field args} {
    my variable config
    if {![dict exists $config field]} return
    set olist [dict get $config $field]
    set nlist {}
    foreach arg $olist {
      if {$arg in $args} continue
      lappend nlist $arg
    }
    dict set config $field $nlist
    return $nlist
  }

  ###
  # Set a value in the internal config dictionary, and
  # trigger any behaviors that are scripted to occur as
  # a result of that value being modified
  ###
  method Config_set args {
    set dictargs [::clay::args_to_options {*}$args]
    set dat [my Config_merge $dictargs]
    my Config_triggers $dat
  }

  ###
  # React to changes in config dictionary
  ###
  method Config_triggers dictargs {
    foreach {field val} $dictargs {
      set script [my clay get option $field post-command]
      if {$script ne {}} {
        {*}[string map [list %field% [list $field] %value% [list $val] %self% [namespace which my]] $script]
      }
    }
  }
}
