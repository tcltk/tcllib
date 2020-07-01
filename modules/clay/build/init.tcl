if {![info exists ::clay::idle_destroy]} {
  set ::clay::idle_destroy {}
}

::clay::event::wake STARTUP
