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

LOG="/data/adb/Box-Brain/AutoPilot/kill.log"
AUTOPILOT_PID="/data/adb/Box-Brain/AutoPilot/emergency-monitor.lock/pid"

mkdir -p "${LOG%/*}"

log() {
    echo "[$(date '+%Y-%m-%d %H:%M:%S')] $*" >> "$LOG"
}

kill_process() {
    PID_FILE="$1"

    if [ ! -f "$PID_FILE" ]; then
        log "[INFO] AutoPilot PID file not found: $PID_FILE"
        return 1
    fi

    PID=$(tr -d '[:space:]' < "$PID_FILE")

    case "$PID" in
        ''|*[!0-9]*)
            log "[ERROR] Invalid PID in $PID_FILE"
            return 1
            ;;
    esac

    if ! kill -0 "$PID" 2>/dev/null; then
        log "[INFO] AutoPilot process $PID is not running."
        return 1
    fi

    log "[INFO] Attempting to kill AutoPilot process $PID."

    if kill -9 "$PID" 2>/dev/null; then
        sleep 1

        if kill -0 "$PID" 2>/dev/null; then
            log "[WARNING] AutoPilot process $PID is still running."
        else
            log "[SUCCESS] AutoPilot process $PID killed successfully."
        fi
    else
        log "[ERROR] Failed to kill AutoPilot process $PID."
        return 1
    fi
}

log "•••••••••••••••• PID.sh started ••••••••••••••••"
log "[INFO] Managing AutoPilot."

kill_process "$AUTOPILOT_PID"

log "•••••••••••••••• PID.sh finished ••••••••••••••••"
log " "