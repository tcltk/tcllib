# crc32c.tcl -- Copyright (C) 2002 Pat Thoyts <patthoyts@users.sourceforge.net>
#
# CRC32 Cyclic Redundancy Check. 
# (for algorithm see http://www.rad.com/networks/1994/err_con/crc.htm)
#
# From http://mini.net/tcl/2259.tcl
# Written by Wayland Augur and Pat Thoyts.
#
# -------------------------------------------------------------------------
# See the file "license.terms" for information on usage and redistribution
# of this file, and for a DISCLAIMER OF ALL WARRANTIES.
# -------------------------------------------------------------------------
# This provides a critcl C implementation of CRC
#
# INSTALLATION
# ------------
# This package uses critcl (https://wiki.tcl-lang.org/critcl). To build do:
#  critcl -libdir <your-tcl-lib-dir> -pkg crcc crc32c.tcl sumc.tcl
#
# To build this for tcllib use sak.tcl:
#  tclsh sak.tcl critcl
# generates a tcllibc module.

package require critcl
# @sak notprovided crcc
package provide crcc 1.3.5

# -------------------------------------------------------------------------

# crc::Crc32_c --
#
#	A C version of the CRC-32 code using the same table. This is
#	designed to be compiled using critcl.
#

namespace eval ::crc {
    critcl::ccode {
        #include <stdint.h>
    }

    critcl::ccommand Crc32_c {dummy interp objc objv} {
        /*
         * CRC-32 is 32 bits by definition. The seed must be in the range
         * -2^31 .. 2^32-1, so that both the unsigned and the signed 32-bit
         * form of a value are accepted, and it is reduced to unsigned 32
         * bits (-1 is 0xFFFFFFFF). Anything wider is rejected. All
         * arithmetic is done in uint32_t, and the result is returned as
         * an unsigned 32-bit value, on every platform. This matches
         * ::crc::Crc32_tcl.
         *
         * Do not use C longs here: they are only 32 bits on Windows.
         */
        int r = TCL_OK;
        uint32_t t = 0xFFFFFFFFU;
        Tcl_WideInt w;

        if (objc < 2 || objc > 3) {
            Tcl_WrongNumArgs(interp, 1, objv, "data ?seed?"); /* OK tcl9 */
            return TCL_ERROR;
        }
        if (objc == 3) {
            double d;

            r = Tcl_GetWideIntFromObj(interp, objv[2], &w);
            /*
             * Tcl 8.6 wraps values up to 2^64-1 into a Tcl_WideInt
             * (0xFFFFFFFFFFFFFFFF becomes -1), so check the range on
             * the value as a double as well. Every integer near the
             * limits is exact as a double.
             */
            if (r == TCL_OK
                && (w < -(Tcl_WideInt) 0x80000000 || w > (Tcl_WideInt) 0xFFFFFFFF
                    || Tcl_GetDoubleFromObj(NULL, objv[2], &d) != TCL_OK
                    || d < -2147483648.0 || d > 4294967295.0)) {
                const char *msg = "integer value too large to represent";
                Tcl_SetObjResult(interp, Tcl_NewStringObj(msg, -1)); /* OK tcl9 */
                Tcl_SetErrorCode(interp, "ARITH", "IOVERFLOW", msg, (char *) NULL);
                return TCL_ERROR;
            }
            if (r == TCL_OK) {
                t = (uint32_t) (w & 0xFFFFFFFF);
            }
        }
        if (r == TCL_OK) {
            Tcl_Size cn, size, ndx;
            unsigned char *data;
            uint32_t lkp;
            Tcl_Obj *tblPtr, *lkpPtr;

            tblPtr = Tcl_GetVar2Ex(interp, "::crc::crc32_tbl", NULL,
                                   TCL_LEAVE_ERR_MSG );
            if (tblPtr == NULL) {
                r = TCL_ERROR;
            }
            if (r == TCL_OK) {
                data = Tcl_GetBytesFromObj(interp, objv[1], &size); /* OK tcl9 */
                if (data == NULL) return TCL_ERROR;
            }
            for (cn = 0; r == TCL_OK && cn < size; cn++) {
                ndx = (t ^ data[cn]) & 0xFF;
                r = Tcl_ListObjIndex(interp, tblPtr, ndx, &lkpPtr); /* OK tcl9 */
                if (r == TCL_OK) {
                    r = Tcl_GetWideIntFromObj(interp, lkpPtr, &w);
                }
                if (r == TCL_OK) {
                    lkp = (uint32_t) (w & 0xFFFFFFFF);
                    t = lkp ^ (t >> 8);
                }
            }
        }

        if (r == TCL_OK) {
            Tcl_SetObjResult(interp,
                             Tcl_NewWideIntObj((Tcl_WideInt) (t ^ 0xFFFFFFFFU)));
        }
        return r;
    }
}

# -------------------------------------------------------------------------
#
# Local variables:
#   mode: tcl
#   indent-tabs-mode: nil
# End:
