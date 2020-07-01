clay::define ::clay::yggdrasil {
  Dict css  {}
  clay branch css
  Dict links {}

  Ensemble child::_preamble {} {
    my variable links
    if {![info exists links]} {
      set links {}
    }
    if {![dict exists $links child]} {
      set children {}
    } else {
      set children [dict get $links child]
    }
  }

  Ensemble child::add {object} {
    if {$object ni $children} {
      lappend children $object
    }
    dict for {type obj} [my child delegate] {
      $object link add $type $obj
    }
    dict set links child $children
    return $object
  }

  ###
  # Destroy all children
  ###
  Ensemble child::clear_all {} {
    foreach child $children {
      catch {
        $child child clear_all
        $child clay refcount_decr
      }
    }
    dict set links child {}
    set children {}
  }

  ###
  # Return a count of the number of child objects
  ###
  Ensemble child::count {} {
    return [llength $children]
  }

  ###
  # Parameters to confer to newly formed children.
  # Should be in the form of a key/value list
  ###
  Ensemble child::config {} {
    return {}
  }

  ###
  # Delegates to confer to children. Should be in the
  # form of STUB object
  ####
  Ensemble child::delegate {} {
    return [list parent [self]]
  }

  ###
  # Remove a child object from indexing
  ###
  Ensemble child::remove {args} {
    set newlist {}
    foreach item $children {
      if {$item in $args} continue
      if {[info commands $item] eq {}} continue
      lappend newlist $item
    }
    dict set links child $newlist
  }

  ###
  # Return the child at index specified. If multiple argments
  # are specified the call is projected to calls to the children
  # returned by the higher argument. In the example FOO looks up
  # its 0th child, and asks it for its 1st child, who then asks
  # its 1st child for its own 2nd child, and the result of that
  # us returned.
  # example:
  #  FOO child_index 0 1 2
  ###
  Ensemble child::index {childidx args} {
    set rowobj [lindex $children $childidx]
    if {[llength $args] == 0} {
      return $rowobj
    }
    return [$rowobj child index {*}$args]
  }

  ###
  # Return the last child in the internal list of children
  ###
  Ensemble child::last {} {
    return [lindex $children end]
  }

  ###
  # Return the internal list of children
  ###
  Ensemble child::list {} {
    return $children
  }

  ###
  # Set the CSS class of the node
  ###
  Ensemble css::class args {
    if {[llength $args]} {
      my Config_set class [lindex $args 0]
    }
    return [my Config_get class]
  }

  ###
  # Dump the contents of the css settings for this node
  ###
  Ensemble css::dump {} {
    my variable css
    if {![info exists css]}  {
      return {}
    }
    return $css
  }

  ###
  # Dump the contents of the css settings for this node
  ###
  Ensemble css::exists field {
    my variable css
    return [dict exists $css $field]
  }

  ###
  # Retrieve a single value from the CSS configuration of this node
  ###
  Ensemble css::get field {
    my variable css
    if {[dict exists $css $field]} {
      return [dict get $css $field]
    }
    return [my clay get css $field]
  }

  ###
  # Set a single value in the CSS configuration of this node
  ###
  Ensemble css::set args {
    my variable css
    dict for {f v} $args {
      dict set css $f $v
    }
  }

  ###
  # Evaluate a tcl expression in within the namespace of an object
  ###
  method eval args {
    eval {*}$args
  }

  Ensemble link::_preamble {} {
    my variable links
    if {![info exists links]} {
      set links {}
    }
  }


  ###
  # Add a link to an object. Links are indexed by type, and objects can
  # have multiple relationships across multiple types. But object can have
  # only one relationship to another object across on type.
  ###
  Ensemble link::add {linktype object} {
    if {[dict exists links $linktype] && $object in [dict get $links $linktype]} {
      return
    }
    if {![dict exists $links $linktype]} {
      set olist {}
    } else {
      set olist [dict get $links $linktype]
    }
    if {$object ni $olist} {
      lappend olist $object
      dict set links $linktype $olist
    }
  }

  ###
  # Return the contents of the internal link array
  ###
  Ensemble link::dump {} {
    return $links
  }

  ###
  # Assumed link types this object would share with any object
  # who invokes Link_object
  ###
  Ensemble link::object_type  {} {
    return {}
  }

  ###
  # Returns a list of links of the given type.  If no list given,
  # the result is the same as Link_dump
  ###
  Ensemble link::list {{linktype *}} {
    if {$linktype eq "*"} {
      return $links
    }
    if {![dict exists $links $linktype]} {
      return {}
    }
    return [dict get $links $linktype]
  }

  ###
  #
  Ensemble link::object args {
    foreach obj $args {
      foreach linktype [$obj link object_type] {
        my Link_add $linktype $obj
      }
    }
  }

  ###
  # Remove a link to an object. If linktype is not specified,
  # or is *, all links are severed.
  ###
  Ensemble link::remove {object {linktype *}} {
    dict for {ltype elements} $old {
      if {![string match $linktype $ltype] || $object ni $elements} {
        continue
      }
      set nlist {}
      foreach e $elements {
        if { $object ne $e } { lappend nlist $e }
      }
      dict set links $ltype $nlist
    }
  }

  ###
  # Return a list of what types of links this object possesses
  ###
  Ensemble link::types {} {
    if {![info exist links]} {
      return {}
    }
    return [dict keys $links]
  }

  ###
  # Evaluate a script in a text file in the namespace of the object
  ###
  method source args {
    source {*}$args
  }

  ###
  # Return the global ID of the object
  ###
  method uuid {} {
    tailcall my Config_id
  }
}
