proc ::tool::define::coroutine {name corobody} {
  set class [current_class]
  set map [list %coroname% $name %ensemble% [string totitle $name] %coroutine% {$coroname}]

  ::clay::define::Ensemble [list ${name} _preamble] {} [string map $map {
    my variable coro_queue coro_lock
    set coro %coroname%
    set ensemble %ensemble%
    set coroname [info object namespace [self]]::%coroname%
  }]
  ::clay::define::Ensemble [list ${name} coroutine] {} {
    return $coroname
  }
  ::clay::define::Ensemble [list ${name} restart] {} {
    # Don't allow a coroutine to kill itself
    if {[info coroutine] eq $coroname} return
    if {[info commands $coroname] ne {}} {
      rename $coroname {}
    }
    set coro_lock($coroname) 0
    ::coroutine $coroname {*}[namespace code [list my $coro main]]
    ::cron::object_coroutine [self] $coroname
  }
  ::clay::define::Ensemble [list ${name} kill] {} {
    # Don't allow a coroutine to kill itself
    if {[info coroutine] eq $coroname} return
    if {[info commands $coroname] ne {}} {
      rename $coroname {}
    }
  }

  ::clay::define::Ensemble ${name}::main {} $corobody

  ::clay::define::Ensemble ${name}::clear {} {
    set coro_queue($coroname) {}
  }
  ::clay::define::Ensemble ${name}::next {eventvar} {
    upvar 1 $eventvar event
    if {![info exists coro_queue($coroname)]} {
      return 1
    }
    if {[llength $coro_queue($coroname)] == 0} {
      return 1
    }
    set event [lindex $coro_queue($coroname) 0]
    set coro_queue($coroname) [lrange $coro_queue($coroname) 1 end]
    return 0
  }

  ::clay::define::Ensemble ${name}::peek {eventvar} {
    upvar 1 $eventvar event
    if {![info exists coro_queue($coroname)]} {
      return 1
    }
    if {[llength $coro_queue($coroname)] == 0} {
      return 1
    }
    set event [lindex $coro_queue($coroname) 0]
    return 0
  }

  ::clay::define::Ensemble ${name}::running {} {
    if {[info commands $coroname] eq {}} {
      return 0
    }
    if {[::cron::task exists $coroname]} {
      set info [::cron::task info $coroname]
      if {[dict exists $info running]} {
        return [dict get $info running]
      }
    }
    return 0
  }

  ::clay::define::Ensemble ${name}::send args {
    lappend coro_queue($coroname) $args
    if {[info coroutine] eq $coroname} {
      return
    }
    if {[info commands $coroname] eq {}} {
      ::coroutine $coroname {*}[namespace code [list my $coro main]]
      ::cron::object_coroutine [self] $coroname
    }
    if {[info coroutine] eq {}} {
      ::cron::do_one_event $coroname
    } else {
      yield
    }
  }
  ::clay::define::Ensemble ${name}::default args {my ${ensemble}_send $method {*}$args}

}
