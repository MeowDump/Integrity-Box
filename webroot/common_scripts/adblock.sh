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

FLAG="/data/adb/Box-Brain"
MEOW="${ADBLOCK_MODDIR:-/data/adb/modules/integrity-box}"
LIVE="/data/adb/modules/integrity-box"
ADDON="/data/adb/modules/hosts/system/etc/hosts"
CACHE="$FLAG/adblock_hosts"
ALLOW="$FLAG/adblock_exclusions"
MARK="# Integrity Box ad block"
TMPD="$FLAG/.adblock_tmp"
BASE="$FLAG/adblock_base"
CONTENT="/data/adb/metamodule/mnt/integrity-box"
DETECT="protectt.ai t7.protectt.ai mobile.protectt.ai t3.protectt.ai t4.protectt.ai vpbank.zimperium.com zapac-rfd.zimperium.com cdn.zimperium.com edge.zimperium.com stest.zimperium.com zapac.zimperium.com s3.brimo.nsgt.bri.co.id"
LOGF="$FLAG/Integrity-Box-Logs/adblock.log"
UMOUNT_MARK="$FLAG/.adblock_umount"

log() {
    mkdir -p "${LOGF%/*}" 2>/dev/null
    echo "[$(date '+%Y-%m-%d %H:%M:%S')] $1" >> "$LOGF" 2>/dev/null
}

trim_log() {
    [ -f "$LOGF" ] || return 0
    [ "$(wc -l < "$LOGF")" -gt 1000 ] || return 0
    tail -n 500 "$LOGF" > "$LOGF.tmp" && mv -f "$LOGF.tmp" "$LOGF"
}

SAFE='^(play\.google\.com|play\.googleapis\.com|playintegrity\.googleapis\.com|android\.googleapis\.com|androidcheck\.googleapis\.com|android\.clients\.google\.com|www\.googleapis\.com|oauth2\.googleapis\.com|accounts\.google\.com|www\.google\.com|clients[0-9]\.google\.com|mtalk\.google\.com|fcm\.googleapis\.com|firebaseinstallations\.googleapis\.com|connectivitycheck\.gstatic\.com|connectivitycheck\.android\.com|www\.gstatic\.com|ssl\.gstatic\.com|time\.android\.com|github\.com|api\.github\.com|raw\.githubusercontent\.com|codeload\.github\.com|objects\.githubusercontent\.com)$'

list_name() {
    case "$1" in
        adaway) echo "AdAway" ;;
        stevenblack) echo "StevenBlack" ;;
        1hosts) echo "1Hosts Lite" ;;
        goodbyeads) echo "GoodbyeAds" ;;
        *) echo "$1" ;;
    esac
}

list_url() {
    case "$1" in
        adaway) echo "https://raw.githubusercontent.com/AdAway/adaway.github.io/master/hosts.txt" ;;
        stevenblack) echo "https://raw.githubusercontent.com/StevenBlack/hosts/master/hosts" ;;
        1hosts) echo "https://raw.githubusercontent.com/badmojr/1Hosts/master/Lite/hosts.txt" ;;
        goodbyeads) echo "https://raw.githubusercontent.com/jerryn70/GoodbyeAds/master/Hosts/GoodbyeAds.txt" ;;
    esac
}

BB_LIST="/data/adb/magisk/busybox /data/adb/ksu/bin/busybox /data/adb/ap/bin/busybox"
DL_LIMIT=300
PROGRESS="$FLAG/.adblock_progress"
IPS="185.199.108.133 185.199.109.133 185.199.110.133 185.199.111.133"

expired() {
    [ -n "$DL_END" ] && [ "$(date +%s)" -ge "$DL_END" ]
}

capped() {
    if command -v timeout >/dev/null 2>&1; then
        timeout 600 "$@"
    else
        "$@"
    fi
}

try_tool() {
    rm -f "$3"
    case "$1" in
        bb)
            for b in $BB_LIST; do
                [ -x "$b" ] || continue
                capped "$b" wget -q $WOPT -T 20 -t 1 -O "$3" "$2" 2>/dev/null && [ -s "$3" ] && return 0
                rm -f "$3"
            done
            return 1
            ;;
        wget)
            command -v wget >/dev/null 2>&1 || return 1
            capped wget -q $WOPT -T 20 -t 1 -O "$3" "$2" 2>/dev/null
            ;;
        toybox)
            toybox wget --help >/dev/null 2>&1 || return 1
            capped toybox wget -O "$3" "$2" >/dev/null 2>&1
            ;;
        curl)
            command -v curl >/dev/null 2>&1 || return 1
            capped curl -fsSL --connect-timeout 15 --speed-limit 1024 --speed-time 20 --max-time 600 $COPT "$2" -o "$3" 2>/dev/null
            ;;
        ip)
            command -v curl >/dev/null 2>&1 || return 1
            host="${2#https://}"
            host="${host%%/*}"
            capped curl -fsSL --connect-timeout 10 --speed-limit 1024 --speed-time 20 --max-time 600 $COPT --resolve "$host:443:$4" "$2" -o "$3" 2>/dev/null
            ;;
        *) return 1 ;;
    esac
    [ -s "$3" ]
}

try_all() {
    for t in curl wget bb toybox; do
        expired && return 1
        if try_tool "$t" "$1" "$2" && [ -s "$2" ]; then
            log "Downloaded with $t (${COPT:-verified TLS})"
            return 0
        fi
    done
    return 1
}

say() {
    echo " ✦ $1"
    log "$1"
    echo "$1" > "$PROGRESS" 2>/dev/null
}

size_mb() {
    stat -c %s "$1" 2>/dev/null | awk '{ printf "%.1f MB", $1 / 1048576 }'
}

progress_start() {
    progress_stop
    (
        last=""
        while :; do
            sleep 3
            now=$(size_mb "$1")
            [ -n "$now" ] && [ "$now" != "$last" ] || continue
            say "Downloading $2: $now so far"
            last="$now"
        done
    ) &
    TICK=$!
}

progress_stop() {
    [ -n "$TICK" ] && kill "$TICK" 2>/dev/null
    TICK=""
}

set_tls() {
    if [ "$1" = strict ]; then
        WOPT=""
        COPT=""
    else
        WOPT="--no-check-certificate"
        COPT="--insecure"
    fi
}

dl() {
    DL_END=$(( $(date +%s) + DL_LIMIT ))
    set_tls strict
    try=1
    while [ "$try" -le 3 ]; do
        say "Connecting ($try/3)..."
        try_all "$1" "$2" && return 0
        if [ "$try" -eq 1 ]; then
            say "Certificate check unavailable, retrying without it"
            set_tls loose
        fi
        expired && break
        [ "$try" -lt 3 ] && sleep "$try"
        try=$((try + 1))
    done

    say "Trying with public DNS..."
    old1=$(getprop net.dns1 2>/dev/null)
    old2=$(getprop net.dns2 2>/dev/null)
    setprop net.dns1 8.8.8.8 2>/dev/null
    setprop net.dns2 1.1.1.1 2>/dev/null
    sleep 1
    ok=1
    expired || { try_all "$1" "$2" && ok=0; }
    [ -n "$old1" ] && setprop net.dns1 "$old1" 2>/dev/null
    [ -n "$old2" ] && setprop net.dns2 "$old2" 2>/dev/null
    [ "$ok" -eq 0 ] && return 0

    say "Trying direct GitHub IPs..."
    for ip in $IPS; do
        expired && break
        if try_tool ip "$1" "$2" "$ip"; then
            log "Downloaded through GitHub IP $ip"
            return 0
        fi
    done
    rm -f "$2"
    return 1
}

STAMP="$FLAG/.adblock_fetched"

selected_list() {
    for id in adaway stevenblack 1hosts goodbyeads; do
        if [ -f "$FLAG/adblock_$id" ]; then
            echo "$id"
            return 0
        fi
    done
    return 1
}

REFRESH_AGE=86400

boot_id() {
    cat /proc/sys/kernel/random/boot_id 2>/dev/null
}

fetch_stamp() {
    echo "$(boot_id) $1 $(date +%s)"
}

fetch() {
    selected="$(selected_list)"
    if [ -z "$selected" ]; then
        echo " ✗ No ad block list selected"
        return 1
    fi

    rm -rf "$TMPD"
    mkdir -p "$TMPD" || return 1
    name="$(list_name "$selected")"
    [ -n "$ADBLOCK_ANNOUNCED" ] || say "Downloading $name hosts, large lists can take a minute..."
    progress_start "$TMPD/list" "$name"
    if dl "$(list_url "$selected")" "$TMPD/list" && [ -s "$TMPD/list" ]; then
        progress_stop
        echo " ✦ Downloaded $name hosts ($(size_mb "$TMPD/list"))"
    else
        progress_stop
        echo " ✗ Failed to download $name hosts, keeping previous list"
        log "Download of $name failed"
        rm -f "$PROGRESS"
        rm -rf "$TMPD"
        return 1
    fi
    say "Processing list..."

    tr -d '\r' < "$TMPD/list" | awk -v safe="$SAFE" -v detect="$DETECT" '
    BEGIN { n = split(detect, b, " "); for (i = 1; i <= n; i++) deny[b[i]] = 1 }
    $1 == "0.0.0.0" || $1 == "127.0.0.1" {
        d = tolower($2)
        if (d ~ /^(localhost|localhost\.localdomain|local|broadcasthost|ip6-.*|0\.0\.0\.0)$/) next
        if (d in deny) next
        if (d ~ safe) next
        if (d !~ /^[a-z0-9]([a-z0-9._-]*[a-z0-9])?$/ || d !~ /\./) next
        if (!(d in seen)) { seen[d] = 1; print "0.0.0.0 " d }
    }' > "$TMPD/merged"

    lines=$(wc -l < "$TMPD/merged")
    if [ "${lines:-0}" -lt 1000 ]; then
        echo " ✗ Downloaded list looks invalid, keeping previous list"
        log "Rejected $selected list: only $lines domains"
        rm -rf "$TMPD"
        return 1
    fi
    old=0
    [ -s "$CACHE" ] && old=$(wc -l < "$CACHE")
    if [ "${old:-0}" -ge 1000 ] && [ "$lines" -lt $((old / 2)) ]; then
        echo " ✗ New list is much smaller than the current one ($lines vs $old), keeping previous list"
        log "Rejected $selected list: $lines domains vs $old cached"
        rm -rf "$TMPD"
        return 1
    fi
    mv -f "$TMPD/merged" "$CACHE" || { rm -rf "$TMPD"; return 1; }
    rm -rf "$TMPD"
    fetch_stamp "$selected" > "$STAMP"
    rm -f "$PROGRESS"
    echo " ✦ Ad block list updated ($lines domains)"
    log "List $selected updated ($lines domains)"
    return 0
}

ours() {
    [ -f "$1" ] && [ "$(head -n 1 "$1" 2>/dev/null)" = "$MARK" ]
}

live_hosts() {
    if head -n 1 /proc/1/root/system/etc/hosts >/dev/null 2>&1; then
        echo /proc/1/root/system/etc/hosts
    else
        echo /system/etc/hosts
    fi
}

base_hosts() {
    if [ -f /system/etc/hosts ] && ! ours /system/etc/hosts && [ "$(blocked_count /system/etc/hosts)" -lt 100 ]; then
        awk -v block="$DETECT" 'BEGIN { n = split(block, b, " "); for (i = 1; i <= n; i++) deny[b[i]] = 1 }
        { for (i = 2; i <= NF; i++) if (tolower($i) in deny) next; print }' /system/etc/hosts > "$BASE.tmp" && mv -f "$BASE.tmp" "$BASE"
    fi
    if [ -s "$BASE" ]; then
        cat "$BASE"
    else
        printf "127.0.0.1 localhost\n::1 ip6-localhost\n"
    fi
    printf "\n"
    for d in $DETECT; do printf "0.0.0.0 %s\n" "$d"; done
}

set_system_ctx() {
    local base="$1"
    for dir in "$base/system" "$base/system/etc"; do
        [ -d "$dir" ] || continue
        chmod 755 "$dir" 2>/dev/null || true
        chcon u:object_r:system_file:s0 "$dir" 2>/dev/null || true
    done
    if [ -f "$base/system/etc/hosts" ]; then
        chmod 644 "$base/system/etc/hosts" 2>/dev/null || true
        chcon u:object_r:system_file:s0 "$base/system/etc/hosts" 2>/dev/null || true
    fi
}

write_hosts() {
    target="$MEOW/system/etc/hosts"
    tmp="$target.tmp"
    mkdir -p "$MEOW/system/etc" || return 1
    "$@" > "$tmp" || { rm -f "$tmp"; return 1; }
    if [ -f "$target" ] && cmp -s "$tmp" "$target"; then
        rm -f "$tmp"
        touch "$target"
    elif [ -f "$target" ]; then
        cat "$tmp" > "$target" || { rm -f "$tmp"; return 1; }
        rm -f "$tmp"
    else
        mv -f "$tmp" "$target" || { rm -f "$tmp"; return 1; }
    fi
    set_system_ctx "$MEOW"
    mirror_hosts
    return 0
}

mirror_hosts() {
    [ "$MEOW" = "$LIVE" ] && [ -d "$CONTENT" ] || return 0
    copy="$CONTENT/system/etc/hosts"
    if [ ! -f "$MEOW/system/etc/hosts" ]; then
        rm -f "$copy"
        return 0
    fi
    if cmp -s "$MEOW/system/etc/hosts" "$copy"; then
        set_system_ctx "$CONTENT"
        return 0
    fi
    mkdir -p "$CONTENT/system/etc" && cat "$MEOW/system/etc/hosts" > "$copy" || return 0
    set_system_ctx "$CONTENT"
    return 0
}

list_hosts() {
    awk -v allow="$ALLOW" -v safe="$SAFE" '
    BEGIN {
        while ((getline line < allow) > 0) {
            gsub(/\r/, "", line)
            split(line, f, /[[:space:]]+/)
            d = tolower(f[1] == "" ? f[2] : f[1])
            if (d == "" || d ~ /^#/) continue
            if (d ~ /^\*\./) wild[substr(d, 3)] = 1
            else exact[d] = 1
        }
        close(allow)
    }
    {
        d = $2
        if (d ~ safe) next
        if (d in exact) next
        p = d
        while ((i = index(p, ".")) > 0) {
            p = substr(p, i + 1)
            if (p in wild) next
        }
        print
    }' "$CACHE"
}

dedupe() {
    awk '
    /^[[:space:]]*(#|$)/ { print; next }
    {
        fam = ($1 ~ /:/) ? "6" : "4"
        out = $1
        n = 0
        for (i = 2; i <= NF; i++) {
            if ($i ~ /^#/) break
            k = fam " " tolower($i)
            if (k in seen) continue
            seen[k] = 1
            out = out " " $i
            n++
        }
        if (n > 0) print out
    }'
}

blocked_hosts() {
    echo "$MARK"
    { base_hosts && list_hosts; } | dedupe
}

other_module() {
    for f in /data/adb/modules/*/system/etc/hosts; do
        [ -f "$f" ] || continue
        [ "$f" = "$MEOW/system/etc/hosts" ] && continue
        [ "$f" = "$LIVE/system/etc/hosts" ] && continue
        if [ "$f" = "$ADDON" ]; then
            ours "$f" && continue
            [ "$(grep -cv '^[[:space:]]*\(#\|$\)' "$f" 2>/dev/null)" -ge 100 ] || continue
        fi
        m="${f%/system/etc/hosts}"
        [ -f "$m/disable" ] || [ -f "$m/remove" ] && continue
        echo "${m##*/}"
        return 0
    done
    return 1
}

blocked_count() {
    n=$(grep -c '^0\.0\.0\.0 ' "$1" 2>/dev/null)
    echo "${n:-0}"
}

mounted() {
    cmp -s "$(live_hosts)" "$MEOW/system/etc/hosts"
}

in_init() {
    nsenter --mount=/proc/1/ns/mnt -- "$@" 2>/dev/null
}

hide_bind() {
    [ -x /data/adb/ksud ] || return 0
    if /data/adb/ksud kernel umount add /system/etc/hosts --flags 2 >/dev/null 2>&1; then
        boot_id > "$UMOUNT_MARK"
        log "Added /system/etc/hosts to the KernelSU umount list"
    fi
}
unhide_bind() {
    [ -f "$UMOUNT_MARK" ] || return 0
    if [ "$(cat "$UMOUNT_MARK")" = "$(boot_id)" ]; then
        /data/adb/ksud kernel umount del /system/etc/hosts >/dev/null 2>&1
    fi
    rm -f "$UMOUNT_MARK"
}
bind_live() {
    [ "$MEOW" = "$LIVE" ] || return 0
    [ -f "$FLAG/adblock" ] && ours "$MEOW/system/etc/hosts" || return 0
    other_module >/dev/null && return 0
    # Never stack a bind mount on top of a hosts file that is already ours
    # (meta module mount): it only adds a visible mount for detectors.
    ours "$(live_hosts)" && return 0
    command -v nsenter >/dev/null 2>&1 || return 1
    in_init mount --bind "$MEOW/system/etc/hosts" /system/etc/hosts
    if mounted; then
        hide_bind
        echo " ✦ Hosts file applied without a reboot"
        log "Bind mounted hosts file over /system/etc/hosts"
        return 0
    fi
    log "Bind mount failed, the hosts file applies after a reboot"
    return 1
}

bound() {
    awk '$5 == "/system/etc/hosts" && $4 ~ /integrity-box/ { f = 1 } END { exit !f }' /proc/1/mountinfo 2>/dev/null
}
unbind_live() {
    bound || return 0
    command -v nsenter >/dev/null 2>&1 || return 1
    n=0
    while [ "$n" -lt 5 ] && bound; do
        in_init umount /system/etc/hosts || break
        n=$((n + 1))
    done
    unhide_bind
    log "Unmounted live hosts file ($n)"
}

mtime() {
    stat -c %Y "$1" 2>/dev/null || echo 0
}

# The hosts file only needs rebuilding when the downloaded list or the
# exclusions changed after it was written.
up_to_date() {
    ours "$MEOW/system/etc/hosts" || return 1
    built=$(mtime "$MEOW/system/etc/hosts")
    [ "$built" -ge "$(mtime "$CACHE")" ] || return 1
    [ ! -f "$ALLOW" ] || [ "$built" -ge "$(mtime "$ALLOW")" ] || return 1
    return 0
}

current() {
    [ -f "$FLAG/adblock" ] && [ -s "$CACHE" ] || return 1
    other_module >/dev/null && return 1
    up_to_date
}

sync_addon() {
    [ -f "$ADDON" ] && [ -f "$MEOW/system/etc/hosts" ] || return 0
    cmp -s "$MEOW/system/etc/hosts" "$ADDON" && return 0
    cp -f "$MEOW/system/etc/hosts" "$ADDON" && chmod 644 "$ADDON"
}

apply() {
    other=0
    other_module >/dev/null && other=1

    if [ -f "$FLAG/adblock" ] && [ -s "$CACHE" ] && [ "$other" -eq 0 ]; then
        if up_to_date; then
            log "Hosts file is up to date, not rebuilt ($MEOW)"
            set_system_ctx "$MEOW"
            mirror_hosts
            sync_addon
            return 0
        fi
        log "Rebuilding hosts file ($MEOW)"
        write_hosts blocked_hosts || { log "Could not write hosts file"; return 1; }
        sync_addon
        return 0
    fi

    # Ad block is on but the downloaded list is gone (for example after an
    # update): keep the hosts file the user already has, the next refresh
    # downloads the list again.
    if [ -f "$FLAG/adblock" ] && [ "$other" -eq 0 ]; then
        log "No downloaded list, keeping the current hosts file"
        mirror_hosts
        sync_addon
        return 0
    fi

    # Ad block is off (or another hosts module is active): remove our hosts
    # file so nothing overlays the system one after a reboot. Rewrite it with
    # the plain hosts first, so a mount that still points at it stops
    # blocking right away instead of only after the reboot.
    if [ -f "$MEOW/system/etc/hosts" ]; then
        if ours "$MEOW/system/etc/hosts" && [ "$other" -eq 0 ]; then
            write_hosts base_hosts
        fi
        rm -f "$MEOW/system/etc/hosts"
        rmdir "$MEOW/system/etc" "$MEOW/system" 2>/dev/null
        mirror_hosts
        log "Removed module hosts file (ad block off or another hosts module active)"
    fi
    ours "$ADDON" && : > "$ADDON"
    return 0
}

check_conflict() {
    conflict=$(other_module) || return 0
    log "Another hosts module is active: $conflict"
    echo " ✗ Another hosts module is active: $conflict"
    echo "RESULT|conflict|$conflict"
    return 1
}

update() {
    check_conflict || return 1
    if ! fetch; then
        if [ -s "$CACHE" ]; then
            echo " ✦ Using the previously downloaded list"
        else
            echo "RESULT|download"
            return 1
        fi
    fi
    regenerate
}

refresh() {
    sel="$(selected_list)"
    if [ -n "$sel" ] && [ -s "$CACHE" ] && read -r s_boot s_list s_time < "$STAMP" 2>/dev/null && [ "$s_list" = "$sel" ]; then
        age=$(( $(date +%s) - ${s_time:-0} ))
        if [ "$s_boot" = "$(boot_id)" ]; then
            echo " ✦ Ad block list already downloaded this boot"
            log "Refresh skipped: list already downloaded this boot"
            regenerate
            return $?
        fi
        if [ "$age" -ge 0 ] && [ "$age" -lt "$REFRESH_AGE" ]; then
            echo " ✦ Ad block list is less than a day old, not downloading again"
            log "Refresh skipped: list is $((age / 3600))h old"
            regenerate
            return $?
        fi
    fi
    update
}
regenerate() {
    check_conflict || return 1
    if [ ! -s "$CACHE" ]; then
        log "No downloaded list, downloading it before rebuilding"
        fetch || { echo "RESULT|download"; return 1; }
    fi
    say "Building hosts file..."
    if ! apply || ! ours "$MEOW/system/etc/hosts"; then
        echo " ✗ Could not write the hosts file"
        echo "RESULT|write"
        return 1
    fi
    count=$(blocked_count "$MEOW/system/etc/hosts")
    if [ "${count:-0}" -lt 1000 ]; then
        echo " ✗ Generated hosts file looks invalid"
        echo "RESULT|invalid"
        return 1
    fi
    mounted || bind_live
    if mounted; then
        echo " ✦ Ad blocking is active ($count domains blocked)"
        echo "RESULT|active|$count"
    else
        echo " ✦ Hosts file generated ($count domains), reboot to activate"
        echo "RESULT|reboot|$count"
    fi
    return 0
}

enable_adblock() {
    mkdir -p "$FLAG" || { echo "RESULT|write"; return 1; }
    had=0
    [ -f "$FLAG/adblock" ] && had=1
    touch "$FLAG/adblock" || { echo "RESULT|write"; return 1; }
    log "Ad block enabled"
    for id in adaway stevenblack 1hosts goodbyeads; do
        [ -f "$FLAG/adblock_$id" ] && break
        [ "$id" = goodbyeads ] && touch "$FLAG/adblock_adaway"
    done
    update && return 0
    [ "$had" -eq 1 ] || rm -f "$FLAG/adblock"
    return 1
}

disable_adblock() {
    log "Ad block disabled"
    rm -f "$FLAG/adblock"
    apply || { echo "RESULT|write"; return 1; }
    unbind_live
    if ours "$(live_hosts)"; then
        echo "RESULT|disabled|reboot"
    else
        echo "RESULT|disabled|live"
    fi
    return 0
}

status() {
    [ -f "$FLAG/adblock" ] && echo "enabled=1" || echo "enabled=0"
    printf 'conflict=%s\n' "$(other_module)"
    if ours "$MEOW/system/etc/hosts"; then
        printf 'generated=%s\n' "$(blocked_count "$MEOW/system/etc/hosts")"
    else
        echo "generated=0"
    fi
    live=$(live_hosts)
    if ours "$live"; then
        printf 'active=%s\n' "$(blocked_count "$live")"
    else
        echo "active=0"
    fi
    mounted && echo "current=1" || echo "current=0"
}

trim_log

case "$1" in
    fetch|update|refresh|regenerate|enable) trap 'progress_stop; rm -f "$PROGRESS"' EXIT ;;
esac

case "$1" in
    fetch) fetch ;;
    apply) apply ;;
    update) update ;;
    refresh) refresh ;;
    regenerate) regenerate ;;
    enable) enable_adblock ;;
    disable) disable_adblock ;;
    status) status ;;
    sync) mirror_hosts ;;
    bind) bind_live ;;
    current) current ;;
    other) other_module ;;
    name) list_name "$(selected_list)" ;;
    *) echo "usage: $0 fetch|apply|update|refresh|regenerate|enable|disable|status|sync|bind" >&2; exit 1 ;;
esac
