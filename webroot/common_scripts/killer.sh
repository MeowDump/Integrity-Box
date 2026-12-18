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

LOG="/data/adb/Box-Brain/TrickyBox/stop.log"
TRICKYBOX_PID="/data/adb/Box-Brain/TrickyBox/.service.lock/pid"
PROCESS_NAME="TrickyStoreOSS"

mkdir -p "${LOG%/*}"

log() {
    echo "[$(date '+%Y-%m-%d %H:%M:%S')] $*" >> "$LOG"
}

kill_process() {
    PID_FILE="$1"

    # Kill using PID file
    if [ -f "$PID_FILE" ]; then
        PID=$(tr -d '[:space:]' < "$PID_FILE")

        case "$PID" in
            ''|*[!0-9]*)
                log "[ERROR] Invalid PID in $PID_FILE"
                ;;
            *)
                if kill -0 "$PID" 2>/dev/null; then
                    log "[INFO] Attempting to kill $PROCESS_NAME using PID file (PID: $PID)."

                    if kill -9 "$PID" 2>/dev/null; then
                        sleep 1

                        if kill -0 "$PID" 2>/dev/null; then
                            log "[WARNING] Process $PID is still running."
                        else
                            log "[SUCCESS] Process $PID killed successfully."
                        fi
                    else
                        log "[ERROR] Failed to kill process $PID."
                    fi
                else
                    log "[INFO] PID $PID is no longer running."
                fi
                ;;
        esac
    else
        log "[INFO] PID file not found: $PID_FILE"
    fi

    # Search for remaining processes
    log "[INFO] Searching for $PROCESS_NAME."

    FOUND_PIDS=$(ps -A 2>/dev/null | grep "$PROCESS_NAME" | grep -v grep | awk '{print $2}')

    if [ -z "$FOUND_PIDS" ]; then
        log "[INFO] No matching processes found."
    else
        log "[INFO] Found process PID(s): $FOUND_PIDS"

        for P in $FOUND_PIDS; do
            case "$P" in
                ''|*[!0-9]*) continue ;;
            esac

            if kill -0 "$P" 2>/dev/null; then
                log "[INFO] Attempting to kill $PROCESS_NAME (PID: $P)."

                if kill -9 "$P" 2>/dev/null; then
                    sleep 1

                    if kill -0 "$P" 2>/dev/null; then
                        log "[WARNING] Process $P is still running."
                    else
                        log "[SUCCESS] Process $P killed successfully."
                    fi
                else
                    log "[ERROR] Failed to kill process $P."
                fi
            fi
        done
    fi
}

log "•••••••••••••••• killer started ••••••••••••••••"
log "[INFO] Managing $PROCESS_NAME."

kill_process "$TRICKYBOX_PID"
[ -d "/sdcard/Reset" ] && rm -rf "/sdcard/Reset"

log "•••••••••••••••• killer finished ••••••••••••••••"
log " "