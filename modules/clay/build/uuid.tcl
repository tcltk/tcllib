###
# Adapted from tcllib module
#
# uuid.tcl - Copyright (C) 2004 Pat Thoyts <patthoyts@users.sourceforge.net>
#
# UUIDs are 128 bit values that attempt to be unique in time and space.
#
# Reference:
#   http://www.opengroup.org/dce/info/draft-leach-uuids-guids-01.txt
#
# uuid: scheme:
# http://www.globecom.net/ietf/draft/draft-kindel-uuid-uri-00.html
#
# Usage: clay::uuid generate
#        clay::uuid equal $idA $idB
namespace eval ::clay::uuid {
    namespace export uuid
}

# Generate a hex hash from arbitrary strings. Not guaranteed to be
# unique, but it should be fairly random
proc ::clay::hash {args} {
  set MachInfo [clock clicks]$::clay::uuid::machine_info
  set aresult     0x811c9dc5
  set fnv_prime  0x01000193
  foreach string $args {
    foreach char [split $string {}] {
      scan $char "%d" ch
      set aresult [expr {($aresult * $fnv_prime)^$ch}]
    }
  }
  return [format %2.2x $aresult]
}

###
# Optimization
# Caches machine info after the first pass
###

proc ::clay::uuid::generate_tcl_machinfo {} {
  variable machinfo
  if {[info exists machinfo]} {
    return $machinfo
  }
  lappend machinfo [clock seconds]; # timestamp
  lappend machinfo [clock clicks];  # system incrementing counter
  lappend machinfo [info hostname]; # spatial unique id (poor)
  lappend machinfo [pid];           # additional entropy
  lappend machinfo [array get ::tcl_platform]

  ###
  # If we have /dev/urandom just stream 128 bits from that
  ###
  if {[file exists /dev/urandom]} {
    set fin [open /dev/urandom r]
    binary scan [read $fin 128] H* machinfo
    close $fin
  } elseif {![catch {package require clay-os}]} {
    ###
    # If the clay-os package works on this platform
    # use the stream of hardware ids from it
    ###
    lappend machinfo {*}[::clay::os::hwid_list]
  } elseif {![catch {package require nettool}]} {
    ###
    # If the nettool package works on this platform
    # use the stream of hardware ids from it
    ###
    lappend machinfo {*}[::nettool::hwid_list]
  } else {
    # Get our random info from wherever we can find if
    # More spatial information -- better than hostname.
    # bug 1150714: opening a server socket may raise a warning messagebox
    #   with WinXP firewall, using ipconfig will return all IP addresses
    #   including ipv6 ones if available. ipconfig is OK on win98+
    if {[string equal $::tcl_platform(platform) "windows"]} {
      catch {exec ipconfig} config
      lappend machinfo $config
    } else {
      catch {
          set s [socket -server void -myaddr [info hostname] 0]
          ::clay::K [fconfigure $s -sockname] [close $s]
      } r
      lappend machinfo $r
    }

    if {[package provide Tk] != {}} {
      lappend machinfo [winfo pointerxy .]
      lappend machinfo [winfo id .]
    }
  }
  return $machinfo
}

if {![info exists  ::clay::uuid::machine_info]} {
  set  ::clay::uuid::machine_info [set ::tcl_platform(user)][info hostname][set ::tcl_platform(machine)][set ::tcl_platform(os)]
}
# Adapted from https://wiki.tcl-lang.org/page/uuid.
# Generate a plausible looking UUID from a combination of hashing factors in the
# local environment, the clock time, and an incrementing counter,
# This string is intended for internal use, and is not to be considered a true GUUID
proc ::clay::uuid::generate {{type {}}} {
  set MachInfo [clock clicks]$::clay::uuid::machine_info
  set aresult     0x811c9dc5
  set fnv_prime  0x01000193
  foreach char [split $MachInfo {}] {
    scan $char "%d" ch
    set aresult [expr {($aresult * $fnv_prime)^$ch}]
  }

  # String together the Seed and Machine Info along with a random number for a end base.
  set TypeInfo $type[incr ::clay::uuid::seed($type)]
  set bresult     $aresult
  set fnv_prime  0x01000193
  foreach char [split $TypeInfo {}] {
    scan $char "%d" ch
    set bresult [expr {($bresult * $fnv_prime)^$ch}]
  }
  set aguuid [format %2.2x $aresult]
  set bguuid [format %2.2x $bresult]
  return [string range $aguuid 0 7]-[string range $aguuid 8 11]-[string range $aguuid 12 15]-[string range $bguuid 0 3]-[string range $bguuid 4 end]
}
# Adapted from https://wiki.tcl-lang.org/page/Hash
# Generate the FNV hash
# Generate a plausible looking UUID from a combination of hashing factors in the
# local environment, the clock time, and an incrementing counter,
# This string is intended for internal use, and is not to be considered a true GUUID.
# This function is a modified form of ::clay::uuid::generate which produces a 16 character
# hash with no delimiters.
proc ::clay::uuid::short {{type {}}} {
  set MachInfo [expr {rand()}][incr ::clay::uuid::seed($type)]$::clay::uuid::machine_info
  set result     0x811c9dc5
  set fnv_prime  0x01000193
  foreach char [split $MachInfo {}] {
    scan $char "%d" ch
    set result [expr {($result * $fnv_prime)^$ch}]
  }
  return "[format %2.2x $result]"
}

proc ::clay::uuid::tostring {uuid} {
    binary scan $uuid H* s
    foreach {a b} {0 7 8 11 12 15 16 19 20 31} {
        append r [string range $s $a $b] -
    }
    return [string tolower [string trimright $r -]]
}
# Convert a string representation of a uuid into its binary format.
#
proc ::clay::uuid::fromstring {uuid} {
    return [binary format H* [string map {- {}} $uuid]]
}

# Compare two uuids for equality.
#
proc ::clay::uuid::equal {left right} {
    set l [fromstring $left]
    set r [fromstring $right]
    return [string equal $l $r]
}

# uuid generate -> string rep of a new uuid
# uuid equal uuid1 uuid2
#
proc ::clay::uuid {cmd args} {
    switch -exact -- $cmd {
        generate {
           return [::clay::uuid::generate {*}$args]
        }
        short {
          set uuid [::clay::uuid::short {*}$args]
        }
        equal {
            tailcall ::clay::uuid::equal {*}$args
        }
        default {
            return -code error "bad option \"$cmd\":\
                must be generate or equal"
        }
    }
}
