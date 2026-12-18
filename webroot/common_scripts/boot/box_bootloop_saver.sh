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

RUN="/dev/.integrity_box_bootloop_saver"
ENABLED="/data/adb/Box-Brain/bootloop_saver"
LOG="/data/adb/Box-Brain/Integrity-Box-Logs/BootloopSaver.log"
MODULES="/data/adb/modules"
WINDOW=1500
MAX_WAIT=600

booted() {
    [ "$(getprop sys.boot_completed)" = "1" ]
}

log() {
    mkdir -p "${LOG%/*}" 2>/dev/null
    echo "[$(date '+%Y-%m-%d %H:%M:%S')] $1" >> "$LOG"
}

vibrate() {
    if [ -w /sys/class/timed_output/vibrator/enable ]; then
        echo "$1" > /sys/class/timed_output/vibrator/enable
    elif [ -w /sys/class/leds/vibrator/duration ] && [ -w /sys/class/leds/vibrator/activate ]; then
        echo "$1" > /sys/class/leds/vibrator/duration
        echo 1 > /sys/class/leds/vibrator/activate
    elif command -v timeout >/dev/null 2>&1; then
        timeout 3 cmd vibrator_manager synced oneshot "$1" >/dev/null 2>&1
    fi
}

disable_modules() {
    [ -f "$ENABLED" ] || return 0
    log "Trigger: ${1:-unknown} key, disabling all modules"
    for dir in "$MODULES"/*; do
        [ -d "$dir" ] || continue
        if [ -f "$dir/disable" ]; then
            log "Already disabled: ${dir##*/}"
        elif touch "$dir/disable" 2>/dev/null; then
            log "Disabled: ${dir##*/}"
        else
            log "Failed to disable: ${dir##*/}"
        fi
    done
    sync
    vibrate 600
    sleep 2
    log "Rebooting"
    reboot || setprop sys.powerctl reboot
}

to_ms() {
    ts="${1#*[}"
    ts="${ts%%]*}"
    sec="${ts%.*}"
    sec="${sec##* }"
    frac="${ts#*.}000"
    frac="${frac%"${frac#???}"}"
    while :; do
        case "$frac" in
            0?*) frac="${frac#0}" ;;
            *) break ;;
        esac
    done
    echo $((sec * 1000 + frac))
}

# Volume keys need 2 presses of the same key.
# Power, assistant and camera keys are pressed by accident far more often,
# so they need 3 quick presses of the same key.
watch_keys() {
    last_key=""
    last_ms=0
    count=0
    while IFS= read -r line; do
        case "$line" in
            *EV_KEY*KEY_VOLUMEUP*DOWN*) key="volume-up"; need=2 ;;
            *EV_KEY*KEY_VOLUMEDOWN*DOWN*) key="volume-down"; need=2 ;;
            *EV_KEY*KEY_POWER*DOWN*) key="power"; need=3 ;;
            *EV_KEY*KEY_ASSISTANT*DOWN*) key="assistant"; need=3 ;;
            *EV_KEY*KEY_VOICECOMMAND*DOWN*) key="assistant"; need=3 ;;
            *EV_KEY*KEY_CAMERA*DOWN*) key="camera"; need=3 ;;
            *) continue ;;
        esac
        ms=$(to_ms "$line")
        gap=$((ms - last_ms))
        if [ "$key" = "$last_key" ] && [ "$gap" -le 80 ]; then
            continue
        fi
        if [ "$key" = "$last_key" ] && [ "$gap" -le "$WINDOW" ]; then
            count=$((count + 1))
        else
            count=1
        fi
        last_key="$key"
        last_ms="$ms"
        if [ "$count" -ge "$need" ]; then
            echo "$key"
            return 0
        fi
    done
}

stop_listener() {
    [ -n "$gpid" ] && kill "$gpid" 2>/dev/null
    [ -n "$kpid" ] && kill "$kpid" 2>/dev/null
    rm -f "$RUN/events"
}

listen() {
    trap 'stop_listener; exit 0' TERM INT
    rm -f "$RUN/events" "$RUN/trigger"
    mkfifo "$RUN/events" 2>/dev/null || exit 0

    getevent -qlt > "$RUN/events" 2>/dev/null &
    gpid=$!
    watch_keys < "$RUN/events" > "$RUN/trigger" &
    kpid=$!

    waited=0
    while [ "$waited" -lt "$MAX_WAIT" ] && ! booted && [ -f "$ENABLED" ]; do
        if [ -s "$RUN/trigger" ]; then
            key=$(cat "$RUN/trigger")
            stop_listener
            disable_modules "$key"
            exit 0
        fi
        sleep 1
        waited=$((waited + 1))
    done
    stop_listener
    rm -f "$RUN/trigger"
}

if [ "$1" = "--listen" ]; then
    echo "$$" > "$RUN/pid"
    listen
    exit 0
fi

[ -f "$ENABLED" ] || exit 0
booted && exit 0
command -v getevent >/dev/null 2>&1 || exit 0
command -v mkfifo >/dev/null 2>&1 || exit 0

if ! mkdir "$RUN" 2>/dev/null; then
    pid=$(cat "$RUN/pid" 2>/dev/null)
    [ -n "$pid" ] && kill -0 "$pid" 2>/dev/null && exit 0
    rm -rf "$RUN"
    mkdir "$RUN" 2>/dev/null || exit 0
fi

if command -v setsid >/dev/null 2>&1; then
    setsid sh "$0" --listen < /dev/null > /dev/null 2>&1 &
else
    nohup sh "$0" --listen < /dev/null > /dev/null 2>&1 &
fi
exit 0
