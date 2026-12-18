#!/system/bin/sh
# ======================================================================
#
#  Integrity Box
#  Repository: https://github.com/MeowDump/Integrity-Box
#
#  Copyright (C) MeowDump
#  SPDX-License-Identifier: GPL-3.0-or-later
#
#  This file is part of Integrity Box and is licensed under the
#  GNU General Public License v3 or later.
#
#  You are free to use, modify and redistribute this code under the
#  terms of the license.
#
#  When redistributing this code or modified versions, you must
#  preserve applicable copyright and license notices and comply
#  with all GPL requirements.
#
#  This software comes with no warranty. See the license for details.
#
#  Full license: https://www.gnu.org/licenses/gpl-3.0.html
#
# ======================================================================

LOGDIR="/data/adb/Box-Brain/Integrity-Box-Logs"
LOGFILE="$LOGDIR/romhide.log"
mkdir -p "$LOGDIR"

log() {
    if [[ -z "${_LOGFILE_INITIALIZED:-}" ]]; then
        : > "$LOGFILE"
        _LOGFILE_INITIALIZED=1
    fi

    echo "[$(date '+%Y-%m-%d %H:%M:%S')] $1" >> "$LOGFILE"
}

log "••••• ROM Hide Started •••••"
getprop | sed 's/^\[//; s/\]:.*//' | grep -i -E '(lineage|evolution|crdroid|arrow|mistos|axion|infinity|pixelos|rising|lunaris|halcyon|havoc|alphadroid|avium|bliss|calyx|derpfest|graphene|lmodroid|lumine|matrixx|sakura|statix|superior|clover|witaqua|yaap|mica)' | while IFS= read -r prop; do
 [ -z "$prop" ] && continue
 
 log "FOUND: $prop"
 if resetprop -d "$prop" 2>/dev/null; then
     log "DELETED: $prop"
 else
     log "FAILED: $prop"
 fi
done

log "••••• ROM Hide Finished •••••"
