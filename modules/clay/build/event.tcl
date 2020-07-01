
###
# Process the queue of objects to be destroyed
###
proc ::clay::cleanup {} {
  set count 0
  if {![info exists ::clay::idle_destroy]} return
  set objlist $::clay::idle_destroy
  set ::clay::idle_destroy {}
  foreach obj $objlist {
    if {![catch {$obj destroy}]} {
      incr count
    }
    set dat [array get ::clay::processTable]
    foreach {process info} $dat {
      if {[dict exists $info object] && [dict get $info object] eq $obj} {
        unset -nocomplain ::clay::processTable($process)
      }
    }
  }
  return $count
}

proc ::clay::object_create {objname {class {}}} {
  #if {$::clay::trace>0} {
  #  puts [list $objname CREATE]
  #}
}


proc ::clay::object_coroutine {objname coroutine {info {}}} {
  if {$::clay::event::trace > 1} {
    puts [list ::clay::object_coroutine $objname $coroutine $info]
  }
  ::clay::event::task set $coroutine \
    {*}$info \
    object $objname \
    coroutine $coroutine

  return $coroutine
}

proc ::clay::object_rename {object newname} {
  if {$::clay::trace>0} {
    puts [list $object RENAME -> $newname]
  }
}

###
# Mark an objects for destruction on the next cleanup
###
proc ::clay::object_destroy args {
  if {![info exists ::clay::idle_destroy]} {
    set ::clay::idle_destroy {}
  }
  foreach objname $args {
    if {$::clay::trace>0} {
      puts [list $objname DESTROY]
    }
    ::clay::event::object_destroy $objname
    if {$objname in $::clay::idle_destroy} continue
    lappend ::clay::idle_destroy $objname
  }

}


proc ::clay::event::at args {
  if {$::clay::event::trace > 1} {
    puts [list ::clay::event::at $args]
  }
  switch [llength $args] {
    2 {
      variable processuid
      set process event#[incr processuid]
      lassign $args timecode command
    }
    3 {
      lassign $args process timecode command
    }
    default {
      error "Usage: ?process? timecode command"
    }
  }
  variable processTable
  if {[string is integer -strict $timecode]} {
    set scheduled [expr {$timecode*1000}]
  } else {
    set scheduled [expr {[clock scan $timecode]*1000}]
  }
  ::clay::event::task set $process \
    frequency -1 \
    command $command \
    scheduled $scheduled \
    coroutine {}

  if {$::clay::event::trace > 1} {
    puts [list ::clay::event::task info $process - > [::clay::event::task info $process]]
  }
  ::clay::event::wake NEW
  return $process
}

###
# description: Cancel a scheduled event
###
proc ::clay::event::cancel {process {task *}} {
  variable timer_event
  variable timer_script
  if {$::clay::event::trace > 1} {
    puts [list ::clay::event::cancel $process]
  }
  ::clay::event::task delete $process
  foreach {id event} [array get timer_event $process:$task] {
    ::after cancel $event
    set timer_event($id) {}
    set timer_script($id) {}
  }
}

proc ::clay::event::Clock {method args} {
  switch $method {
    delay {
      set offset 0
      set delay  0
      switch [llength $args] {
        1 {
          set delay [lindex $args 0]
        }
        2 {
          lassign $args delay offset
        }
        default {
          error "Usage: Clock sleep sec ?msec?"
        }
      }
      set now [current_time]
      set pending [expr {$delay+$now}]
      set then [expr {$pending-($pending%1000)}]
      return [expr {$then-$now+$offset}]
    }
    sleep {
      set sec 1
      set offset 0
      switch [llength $args] {
        1 {
          set sec [lindex $args 0]
        }
        2 {
          lassign $args sec offset
        }
        default {
          error "Usage: Clock sleep sec ?msec?"
        }
      }
      set now [current_time]
      set delay [Clock delay [expr {$sec*1000}] $offset]
      ::clay::event::sleep $delay
    }
    set {
      ::clay::dynamic_arguments ::clay::event::Clock set newtime $args
      variable time
      for {} {$time < $newtime} {incr time 100} {
        uplevel #0 {::clay::event::do_one_event CLOCK_ADVANCE}
      }
      set time $newtime
      uplevel #0 {::clay::event::do_one_event CLOCK_ADVANCE}
    }
    step {
      ::clay::dynamic_arguments ::clay::event::Clock step timecode $args
      return [expr {$timecode-($timecode%1000)}]
    }
    default {
      error "Valid methods: delay set sleep step"
    }
  }
}

proc ::clay::event::current_time {} {
  if {$::clay::event::time < 0} {
    return [::clock milliseconds]
  }
  return $::clay::event::time
}

proc ::clay::event::do_one_event {{who ???}} {
  if {$::clay::event::trace} {
    puts "::clay::event::do_one_event $who"
  }
  after cancel $::clay::event::next_event
  set now [current_time]
  set ::clay::event::busy 1
  while {$::clay::event::busy} {
    if {[info command ::clay::event::COROUTINE] eq {}} {
      ::coroutine ::clay::event::COROUTINE ::clay::event::runTasksCoro
    }
    set ::clay::event_delay [::clay::event::COROUTINE]
    if {$::clay::event_delay==0} {
      if {[incr loops]>10} {
        if {$::clay::event::trace} {
          puts "Breaking out of 10 recursive loops"
        }
        set ::clay::event::wake_time 1000
        break
      }
      set ::clay::event::wake_time 0
      incr ::clay::event::loops(active)
    } else {
      set ::clay::event::busy 0
      incr ::clay::event::loops(idle)
    }
  }
  ###
  # Try to get the event to fire off on the border of the
  # nearest second
  ###
  if {$clay::event_delay < 10} {
    set clay::event_delay 250
  }
  set ctime [current_time]
  set next [expr {$ctime+$clay::event_delay}]
  set ::clay::event::wake_time [expr {$next/1000}]
  if {$::clay::event::trace} {
    puts [list EVENT LOOP WILL WAKE IN $clay::event_delay ms next: [::clock format $::clay::event::wake_time -format "%H:%M:%S"] active: $::clay::event::loops(active) idle: $::clay::event::loops(idle) woken_by: $who]
  }
  set ::clay::event::next_event [after $clay::event_delay {::clay::event::do_one_event TIMER}]
}

proc ::clay::event::every {process frequency command} {
  if {$::clay::event::trace > 1} {
    puts [list ::clay::event::every $process $frequency $command]
  }
  variable processTable
  set mnow [::clay::event::Clock step [current_time]]
  set frequency [expr {$frequency*1000}]
  ::::clay::event::task set $process \
    frequency $frequency \
    command $command \
    scheduled [expr {$mnow + $frequency}]
  ::clay::event::wake NEW
}

###
# description:
#    Generate an event
#    Adds a subscription mechanism for objects
#    to see who has recieved this event and prevent
#    spamming or infinite recursion
###
proc ::clay::event::generate {self event args} {
  set wholist [Notification_list $self $event]
  if {$wholist eq {}} return
  set dictargs [::clay::args_to_options {*}$args]
  set info $dictargs
  set strict 0
  set debug 0
  set sender $self
  dict with dictargs {}
  dict set info id     [::clay::event::nextid]
  dict set info origin $self
  dict set info sender $sender
  dict set info rcpt   {}
  foreach who $wholist {
    catch {::clay::event::notify $who $self $event $info}
  }
}

proc ::clay::event::idle args {
  if {$::clay::event::trace > 1} {
    puts [list ::clay::event::idle $args]
  }
  switch [llength $args] {
    2 {
      variable processuid
      set process event#[incr processuid]
      lassign $args command
    }
    3 {
      lassign $args process command
    }
    default {
      error "Usage: ?process? timecode command"
    }
  }
  ::clay::event::task set $process \
    scheduled 0 \
    frequency 0 \
    command $command
  ::clay::event::wake NEW
  return $process
}

proc ::clay::event::in args {
  if {$::clay::event::trace > 1} {
    puts [list ::clay::event::in $args]
  }
  switch [llength $args] {
    2 {
      variable processuid
      set process event#[incr processuid]
      lassign $args timecode command
    }
    3 {
      lassign $args process timecode command
    }
    default {
      error "Usage: ?process? timecode command"
    }
  }
  set now [Clock step [current_time]]
  set scheduled [expr {$timecode*1000+$now}]
  ::clay::event::task set $process \
    frequency -1 \
    command $command \
    scheduled $scheduled
  ::clay::event::wake NEW
  return $process
}

###
# title: Return a unique event handle
###
proc ::clay::event::nextid {} {
  return "event#[format %0.8x [incr ::clay::event_count]]"
}

###
# description:
#    Called recursively to produce a list of
#    who recieves notifications
###
proc ::clay::event::Notification_list {self event {stackvar {}}} {
  set notify_list {}
  foreach {obj patternlist} [array get ::clay::object_subscribe] {
    if {$obj eq $self} continue
    if {$obj in $notify_list} continue
    set match 0
    foreach {objpat eventlist} $patternlist {
      if {![string match $objpat $self]} continue
      foreach eventpat $eventlist {
        if {![string match $eventpat $event]} continue
        set match 1
        break
      }
      if {$match} {
        break
      }
    }
    if {$match} {
      lappend notify_list $obj
    }
  }
  return $notify_list
}

###
# Final delivery to intended recipient object
###
proc ::clay::event::notify {rcpt sender event eventinfo} {
  if {[info commands $rcpt] eq {}} return
  if {$::clay::trace} {
    puts [list event notify rcpt $rcpt sender $sender event $event info $eventinfo]
  }
  $rcpt notify $event $sender $eventinfo
}

proc ::clay::event::once_in_a_while body {
  set script {set _eventid_ $::clay::event::current_event}
  append script $body
  # Add a safety to allow this while to only execute once per call
  append script {if {$_eventid_==$::clay::event::current_event} yield}
  uplevel 1 [list while 1 $body]
}

###
# Evaluate an event script in the global namespace
###
proc ::clay::event::process {self handle script} {
  variable timer_event
  variable timer_script

  array unset timer_event $self:$handle
  array unset timer_script $self:$handle

  set err [catch {uplevel #0 $script} result errdat]
  if $err {
    puts "BGError: $self $handle $script
ERR: $result
[dict get $errdat -errorinfo]
***"
  }
}


###
# topic: 97015814408714af539f35856f85bce6
###
proc ::clay::event::run process {
  variable processTable
  set mnow [::clay::event::Clock step [current_time]]
  if {[dict exists processTable($process) scheduled] && [dict exists processTable($process) scheduled]>0} {
    dict set processTable($process) scheduled [expr {$mnow-1000}]
  } else {
    dict set processTable($process) lastrun 0
  }
  ::clay::event::wake PROCESS
}


proc ::clay::event::task {command args} {
  if {$::clay::event::trace > 1} {
    puts [list ::clay::event::task $command $args]
  }
  variable processTable
  switch $command {
    TEMPLATE {
      return [list object {} lastevent 0 lastrun 0 err 0 result {} \
        running 0 coroutine {} scheduled 0 frequency 0 command {}]
    }
    delete {
      unset -nocomplain ::clay::event::processTable([lindex $args 0])
    }
    exists {
      return [::info exists ::clay::event::processTable([lindex $args 0])]
    }
    info {
      set process [lindex $args 0]
      if {![::info exists ::clay::event::processTable($process)]} {
        error "Process $process does not exist"
      }
      return $::clay::event::processTable($process)
    }
    frequency {
      set process [lindex $args 0]
      set time [lindex $args 1]
      if {![info exists ::clay::event::processTable($process)]} return
      dict with ::clay::event::processTable($process) {
        set now [clock_step [current_time]]
        set frequency [expr {0+$time}]
        if {$scheduled>($now+$time)} {
          dict set ::clay::event::processTable($process) scheduled [expr {$now+$time}]
        }
      }
    }
    sleep {
      set process [lindex $args 0]
      set time [lindex $args 1]
      if {![info exists ::clay::event::processTable($process)]} return
      dict with ::clay::event::processTable($process) {
        set now [clock_step [current_time]]
        set frequency 0
        set scheduled [expr {$now+$time}]
      }
    }
    create -
    set {
      set process [lindex $args 0]
      if {![::info exists ::clay::event::processTable($process)]} {
        set ::clay::event::processTable($process) [task TEMPLATE]
      }
      if {[llength $args]==2} {
        foreach {field value} [lindex $args 1] {
          dict set ::clay::event::processTable($process) $field $value
        }
      } else {
        foreach {field value} [lrange $args 1 end] {
          dict set ::clay::event::processTable($process) $field $value
        }
      }
    }
  }
}

###
# topic: 21de7bb8db019f3a2fd5a6ae9b38fd55
# description:
#    Called once per second, and timed to ensure
#    we run in roughly realtime
###
proc ::clay::event::runTasksCoro {} {
  ###
  # Do this forever
  ###
  variable processTable
  variable processing
  variable all_coroutines
  variable coroutine_object
  variable coroutine_busy
  variable nextevent
  variable current_event

  while 1 {
    incr current_event
    set lastevent 0
    set now [current_time]
    # Wake me up in 5 minute intervals, just out of principle
    set nextevent [expr {$now-($now % 300000) + 300000}]
    set next_idle_event [expr {$now+250}]
    if {$::clay::event::trace > 1} {
      puts [list clay::event TASK RUNNER nextevent $nextevent]
    }
    ###
    # Determine what tasks to run this timestep
    ###
    set tasks {}
    set cancellist {}
    set nexttask {}

    foreach {process} [lsort -dictionary [array names processTable]] {
      dict with processTable($process) {
        if {$::clay::event::trace > 1} {
          puts [list clay::event TASK RUNNER process $process frequency: $frequency scheduled: $scheduled]
        }
        if {$scheduled==0 && $frequency==0} {
          set lastrun $now
          set lastevent $now
          lappend tasks $process
        } else {
          if { $scheduled <= $now } {
            lappend tasks $process
            if { $frequency < 0 } {
              lappend cancellist $process
            } elseif {$frequency==0} {
              set scheduled 0
              if {$::clay::event::trace > 1} {
                puts [list clay::event TASK RUNNER process $process demoted to idle]
              }
            } else {
              set scheduled [::clay::event::Clock step [expr {$frequency+$lastrun}]]
              if { $scheduled <= $now } {
                set scheduled [::clay::event::Clock step [expr {$frequency+$now}]]
              }
              if {$::clay::event::trace > 1} {
                puts [list clay::event TASK RUNNER process $process rescheduled to $scheduled]
              }
            }
            set lastrun $now
          }
          set lastevent $now
        }
      }
    }
    foreach task $tasks {
      dict set processTable($task) lastrun $now
      if {[dict exists processTable($task) foreground] && [dict set processTable($task) foreground]} continue
      if {[dict exists processTable($task) running] && [dict set processTable($task) running]} continue
      if {$::clay::event::trace > 2} {
        puts [list RUNNING $task [task info $task]]
      }
      set coro [dict getnull $processTable($task) coroutine]
      dict set processTable($task) running 1
      set command [dict getnull $processTable($task) command]
      if {$command eq {} && $coro eq {}} {
        # Task has nothing to do. Slot it for destruction
        lappend cancellist $task
      } elseif {$coro ne {}} {
        if {[info command $coro] eq {}} {
          set object [dict get $processTable($task) object]
          # Trigger coroutine again if a command was given
          # If this coroutine is associated with an object, ensure
          # the object still exists before invoking its method
          if {$command eq {} || ($object ne {} && [info command $object] eq {})} {
            lappend cancellist $task
            dict set processTable($task) running 0
            continue
          }
          if {$::clay::event::trace} {
            puts [list RESTARTING $task - coroutine $coro - with $command]
          }
          ::coroutine $coro {*}$command
        }
        try $coro on return {} {
          # Terminate the coroutine
          lappend cancellist $task
        } on break {} {
          # Terminate the coroutine
          lappend cancellist $task
        } on error {errtxt errdat} {
          # Coroutine encountered an error
          lappend cancellist $task
          puts "ERROR $coro"
          set errorinfo [dict get $errdat -errorinfo]
          if {[info exists coroutine_object($coro)] && $coroutine_object($coro) ne {}} {
            catch {
            puts "OBJECT: $coroutine_object($coro)"
            puts "CLASS: [info object class $coroutine_object($coro)]"
            }
          }
          puts "$errtxt"
          puts ***
          puts $errorinfo
        } on continue {result opts} {
          # Ignore continue
          if { $result eq "done" } {
            lappend cancellist $task
          }
        } on ok {result opts} {
          if { $result eq "done" } {
            lappend cancellist $task
          }
        }
      } else {
        dict with processTable($task) {
          set err [catch {uplevel #0 $command} result errdat]
          if $err {
            puts "clay::event TASK FAILURE:"
            puts "PROCESS: $task"
            puts $result
            puts ***
            puts [dict get $errdat -errorinfo]
          }
        }
        yield 0
      }
      dict set processTable($task) running 0
    }
    foreach {task} $cancellist {
      unset -nocomplain processTable($task)
    }
    foreach {process} [lsort -dictionary [array names processTable]] {
      set scheduled 0
      set frequency 0
      dict with processTable($process) {
        if {$scheduled==0 && $frequency==0} {
          if {$next_idle_event < $nextevent} {
            set nexttask $task
            set nextevent $next_idle_event
          }
        } elseif {$scheduled < $nextevent} {
          set nexttask $process
          set nextevent $scheduled
        }
        set lastevent $now
      }
    }
    foreach {eventid msec} [array get ::clay::event::coro_sleep] {
      if {$msec < 0} continue
      if {$msec<$nextevent} {
        set nexttask "CORO $eventid"
        set nextevent $scheduled
      }
    }
    set delay [expr {$nextevent-$now}]
    if {$delay <= 0} {
      yield 0
    } else {
      if {$::clay::event::trace > 1} {
        puts "NEXT EVENT $delay - NEXT TASK $nexttask"
      }
      yield $delay
    }
  }
}

###
# description: Schedule an event to occur later
###
proc ::clay::event::schedule {self handle interval script} {
  variable timer_event
  variable timer_script
  if {$::clay::trace} {
    puts [list $self schedule $handle $interval]
  }
  if {[info exists timer_event($self:$handle)]} {
    if {$script eq $timer_script($self:$handle)} {
      return
    }
    ::after cancel $timer_event($self:$handle)
  }
  set timer_script($self:$handle) $script
  set timer_event($self:$handle) [::after $interval [list ::clay::event::process $self $handle $script]]
}


proc ::clay::event::sleep ms {
  if {$::clay::event::trace > 1} {
    puts [list ::clay::event::sleep $ms [info coroutine]]
  }

  set coro [info coroutine]
  # When the clock is being externally
  # controlled, advance the clock when
  # a sleep is called
  variable time
  if {$time >= 0 && $coro eq {}} {
    ::clay::event::Clock set [expr {$time+$ms}]
    return
  }
  if {$coro ne {}} {
    set mnow [current_time]
    set start $mnow
    set end [expr {$start+$ms}]
    set eventid $coro
    if {$::clay::event::trace} {
      puts "::clay::event::sleep $ms $coro"
    }
    # Mark as running
    task set $eventid scheduled $end coroutine $coro running 1
    ::clay::event::wake WAKE_IN_CORO
    yield 2
    while {$end >= $mnow} {
      if {$::clay::event::trace} {
        puts "::clay::event::sleep $ms $coro (loop)"
      }
      set mnow [current_time]
      yield 2
    }
    # Mark as not running to resume idle computation
    task set $eventid running 0
    if {$::clay::event::trace} {
      puts "/::clay::event::sleep $ms $coro"
    }
  } else {
    set eventid [incr ::clay::event::eventcount]
    set var ::clay::event::event_#$eventid
    set $var 0
    if {$::clay::event::trace} {
      puts "::clay::event::sleep $ms $eventid waiting for $var"
      ::after $ms "set $var 1 ; puts \"::clay::event::sleep - $eventid - FIRED\""
    } else {
      ::after $ms "set $var 1"
    }
    ::vwait $var
    if {$::clay::event::trace} {
      puts "/::clay::event::sleep $ms $eventid"
    }
    unset $var
  }
}


###
# Subscribe an object to an event pattern
###
proc ::clay::event::subscribe {self who event} {
  upvar #0 ::clay::object_subscribe($self) subscriptions
  if {![info exists subscriptions]} {
    set subscriptions {}
  }
  set match 0
  foreach {objpat eventlist} $subscriptions {
    if {![string match $objpat $who]} continue
    foreach eventpat $eventlist {
      if {[string match $eventpat $event]} {
        # This rule already exists
        return
      }
    }
  }
  dict lappend subscriptions $who $event
}

###
# Unsubscribe an object from an event pattern
###
proc ::clay::event::unsubscribe {self args} {
  upvar #0 ::clay::object_subscribe($self) subscriptions
  if {![info exists subscriptions]} {
    return
  }
  switch [llength $args] {
    1 {
      set event [lindex $args 0]
      if {$event eq "*"} {
        # Shortcut, if the
        set subscriptions {}
      } else {
        set newlist {}
        foreach {objpat eventlist} $subscriptions {
          foreach eventpat $eventlist {
            if {[string match $event $eventpat]} continue
            dict lappend newlist $objpat $eventpat
          }
        }
        set subscriptions $newlist
      }
    }
    2 {
      set who [lindex $args 0]
      set event [lindex $args 1]
      if {$who eq "*" && $event eq "*"} {
        set subscriptions {}
      } else {
        set newlist {}
        foreach {objpat eventlist} $subscriptions {
          if {[string match $who $objpat]} {
            foreach eventpat $eventlist {
              if {[string match $event $eventpat]} continue
              dict lappend newlist $objpat $eventpat
            }
          }
        }
        set subscriptions $newlist
      }
    }
  }
}

proc ::clay::event::wake {{who ???}} {
  ##
  # Only triggered by clay::event jobs kicking off other clay::event jobs within
  # the script body
  ##
  if {$::clay::event::trace} {
    puts "::clay::event::wake $who"
  }
  if {$::clay::event::busy} {
    return
  }
  after cancel $::clay::event::next_event
  set ::clay::event::next_event [after idle [list ::clay::event::do_one_event $who]]
}

proc ::clay::event::main {} {
  # Never launch from a coroutine
  if {[info coroutine] ne {}} {
    return
  }
  set ::clay::event::forever 1
  while {$::clay::event::forever} {
    ::after 120000 {set ::clay::event::forever 1}
    # Call an update just to give the rest of the event loop a chance
    incr ::clay::event::loops(main)
    ::after cancel $::clay::event::next_event
    set ::clay::event::next_event [::after idle {::clay::event::wake MAIN}]
    set ::clay::event::forever 1
    set ::clay::event::busy 0
    ::vwait ::clay::event::forever
    if {$::clay::event::trace} {
      puts "MAIN LOOP CYCLE $::clay::event::loops(main)"
    }
  }
}

###
# topic: 4a891d0caabc6e25fbec9514ea8104dd
# description:
#    This file implements a process table
#    Instead of having individual components try to maintain their own timers
#    we centrally manage how often tasks should be kicked off here.
###
namespace eval ::clay::event {
  variable lastcall 0
  variable processTable
  variable busy 0
  variable next_event {}
  variable trace 0
  variable current_event
  variable time -1
  if {![info exists current_event]} {
    set current_event 0
  }
  if {![info exists ::clay::event::loops]} {
    array set ::clay::event::loops {
      active 0
      main 0
      idle 0
      wake 0
    }
  }
}

