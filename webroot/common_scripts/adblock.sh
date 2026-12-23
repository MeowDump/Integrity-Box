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
APP_ALLOW="$FLAG/adblock_app_exclusions"
CLEAN="/data/local/tmp/.hosts"
CLEAN_MARK="local/tmp/.hosts"
MARK="# Integrity Box ad block"
TMPD="$FLAG/.adblock_tmp"
BASE="$FLAG/adblock_base"
CONTENT="/data/adb/metamodule/mnt/integrity-box"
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
    echo " âœ¦ $1"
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
        echo " âœ— No ad block list selected"
        return 1
    fi

    rm -rf "$TMPD"
    mkdir -p "$TMPD" || return 1
    name="$(list_name "$selected")"
    [ -n "$ADBLOCK_ANNOUNCED" ] || say "Downloading $name hosts, large lists can take a minute..."
    progress_start "$TMPD/list" "$name"
    if dl "$(list_url "$selected")" "$TMPD/list" && [ -s "$TMPD/list" ]; then
        progress_stop
        echo " âœ¦ Downloaded $name hosts ($(size_mb "$TMPD/list"))"
    else
        progress_stop
        echo " âœ— Failed to download $name hosts, keeping previous list"
        log "Download of $name failed"
        rm -f "$PROGRESS"
        rm -rf "$TMPD"
        return 1
    fi
    say "Processing list..."

    tr -d '\r' < "$TMPD/list" | awk -v safe="$SAFE" '
    $1 == "0.0.0.0" || $1 == "127.0.0.1" {
        d = tolower($2)
        if (d ~ /^(localhost|localhost\.localdomain|local|broadcasthost|ip6-.*|0\.0\.0\.0|protectt\.ai|t7\.protectt\.ai)$/) next
        if (d ~ safe) next
        if (d !~ /^[a-z0-9]([a-z0-9._-]*[a-z0-9])?$/ || d !~ /\./) next
        if (!(d in seen)) { seen[d] = 1; print "0.0.0.0 " d }
    }' > "$TMPD/merged"

    lines=$(wc -l < "$TMPD/merged")
    if [ "${lines:-0}" -lt 1000 ]; then
        echo " âœ— Downloaded list looks invalid, keeping previous list"
        log "Rejected $selected list: only $lines domains"
        rm -rf "$TMPD"
        return 1
    fi
    old=0
    [ -s "$CACHE" ] && old=$(wc -l < "$CACHE")
    if [ "${old:-0}" -ge 1000 ] && [ "$lines" -lt $((old / 2)) ]; then
        echo " âœ— New list is much smaller than the current one ($lines vs $old), keeping previous list"
        log "Rejected $selected list: $lines domains vs $old cached"
        rm -rf "$TMPD"
        return 1
    fi
    mv -f "$TMPD/merged" "$CACHE" || { rm -rf "$TMPD"; return 1; }
    rm -rf "$TMPD"
    fetch_stamp "$selected" > "$STAMP"
    rm -f "$PROGRESS"
    echo " âœ¦ Ad block list updated ($lines domains)"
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
        awk '{ for (i = 2; i <= NF; i++) if ($i == "protectt.ai" || $i == "t7.protectt.ai") next; print }' /system/etc/hosts > "$BASE.tmp" && mv -f "$BASE.tmp" "$BASE"
    fi
    if [ -s "$BASE" ]; then
        cat "$BASE"
    else
        printf "127.0.0.1 localhost\n::1 ip6-localhost\n"
    fi
    printf "\n0.0.0.0 protectt.ai\n0.0.0.0 t7.protectt.ai\n"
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
    chmod 644 "$target"
    chcon u:object_r:system_file:s0 "$target" 2>/dev/null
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
    cmp -s "$MEOW/system/etc/hosts" "$copy" && return 0
    mkdir -p "$CONTENT/system/etc" && cat "$MEOW/system/etc/hosts" > "$copy" || return 0
    chmod 644 "$copy"
    chcon u:object_r:system_file:s0 "$copy" 2>/dev/null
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
        echo " âœ¦ Hosts file applied without a reboot"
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

app_packages() {
    [ -f "$APP_ALLOW" ] || return 0
    tr -d '\r' < "$APP_ALLOW" | awk '
    {
        line = $0
        sub(/^[[:space:]]+/, "", line)
        sub(/[[:space:]]+$/, "", line)
        if (line == "" || line ~ /^#/) next
        split(line, f, /[[:space:]]+/)
        p = f[1]
        if (p !~ /^[A-Za-z_][A-Za-z0-9_]*(\.[A-Za-z_][A-Za-z0-9_]*)+$/) next
        if (!(p in seen)) { seen[p] = 1; print p }
    }'
}

app_id_pairs() {
    want=$(app_packages | tr '\n' ' ')
    [ -n "$want" ] || return 0
    cat /data/system/packages.list /data/system/users/*/packages.list 2>/dev/null | awk -v want="$want" '
    BEGIN { n = split(want, a, " "); for (i = 1; i <= n; i++) W[a[i]] = 1 }
    ($1 in W) && $2 ~ /^[0-9]+$/ { print $1 "|" ($2 % 100000) }
    ' | sort -u
}

proc_uid() {
    awk '/^Uid:/{print $2; exit}' "/proc/$1/status" 2>/dev/null
}

proc_app_name() {
    tr '\0' '\n' < "/proc/$1/cmdline" 2>/dev/null | head -n 1
}

proc_matches_app() {
    ma_name=$1
    ma_uid=$2
    ma_appid=$3
    ma_pkg=$4
    case "$ma_name" in
        "$ma_pkg"|"$ma_pkg":*|"$ma_pkg".*) ;;
        *) return 1 ;;
    esac
    case "$ma_uid" in ''|*[!0-9]*) return 1 ;; esac
    ma_uappid=$((ma_uid % 100000))
    [ "$ma_uappid" -eq "$ma_appid" ] && return 0
    if [ "$ma_uappid" -ge 90000 ] && [ "$ma_uappid" -le 99999 ]; then
        case "$ma_name" in "$ma_pkg":*) return 0 ;; esac
    fi
    return 1
}

proc_matches_pairs() {
    mp_name=$1
    mp_uid=$2
    for pair in $3; do
        proc_matches_app "$mp_name" "$mp_uid" "${pair#*\|}" "${pair%%\|*}" && return 0
    done
    return 1
}

ensure_clean_hosts() {
    mkdir -p "$FLAG" "${CLEAN%/*}" 2>/dev/null || return 1
    if [ -f "$CLEAN" ] && [ "$(wc -l < "$CLEAN" 2>/dev/null | tr -d ' ')" = "2" ] && grep -qx '127.0.0.1 localhost' "$CLEAN" 2>/dev/null && grep -qx '::1 ip6-localhost' "$CLEAN" 2>/dev/null; then
        chmod 644 "$CLEAN" 2>/dev/null
        chcon u:object_r:system_file:s0 "$CLEAN" 2>/dev/null
        return 0
    fi
    printf '127.0.0.1 localhost\n::1 ip6-localhost\n' > "$CLEAN" || return 1
    chmod 644 "$CLEAN" 2>/dev/null
    chcon u:object_r:system_file:s0 "$CLEAN" 2>/dev/null
    return 0
}

busybox_bin() {
    for bb_cand in $BB_LIST /system/bin/busybox; do
        [ -x "$bb_cand" ] || continue
        if "$bb_cand" mount --help >/dev/null 2>&1; then
            echo "$bb_cand"
            return 0
        fi
    done
    command -v busybox 2>/dev/null
}

hosts_is_mounted() {
    grep -q " /system/etc/hosts " "/proc/$1/mountinfo" 2>/dev/null
}

hosts_mount_shared() {
    grep -E " /system/etc/hosts " "/proc/$1/mountinfo" 2>/dev/null | grep -Eq " (shared|master):[0-9]+"
}

hosts_clean_mounted() {
    grep " /system/etc/hosts " "/proc/$1/mountinfo" 2>/dev/null | tail -n 1 | grep -q "$CLEAN_MARK"
}

isolate_hosts() {
    hosts_mount_shared "$1" || return 0
    ih_bb=$(busybox_bin)
    if [ -n "$ih_bb" ]; then
        nsenter -t "$1" -m -- "$ih_bb" mount --make-private /system/etc/hosts >/dev/null 2>&1
    fi
    hosts_mount_shared "$1" || return 0
    nsenter -t "$1" -m -- mount -o remount,private /system/etc/hosts >/dev/null 2>&1
    hosts_mount_shared "$1" || return 0
    return 1
}

mount_clean_app() {
    mc_pid=$1
    hosts_clean_mounted "$mc_pid" && return 0
    hosts_is_mounted "$mc_pid" || return 0
    ensure_clean_hosts || return 1
    if ! command -v nsenter >/dev/null 2>&1; then
        log "App exclusion: nsenter is not available"
        return 1
    fi
    if ! isolate_hosts "$mc_pid"; then
        log "App exclusion: could not isolate hosts mount for pid $mc_pid"
        return 1
    fi
    nsenter -t "$mc_pid" -m -- mount --bind "$CLEAN" /system/etc/hosts >/dev/null 2>&1 || {
        log "App exclusion: bind mount failed for pid $mc_pid"
        return 1
    }
    if hosts_clean_mounted "$mc_pid"; then
        log "App exclusion: bypass enabled for pid $mc_pid ($(proc_app_name "$mc_pid"))"
        return 0
    fi
    nsenter -t "$mc_pid" -m -- umount /system/etc/hosts >/dev/null 2>&1
    log "App exclusion: verification failed for pid $mc_pid"
    return 1
}

unmount_clean_app() {
    uc_pid=$1
    [ -d "/proc/$uc_pid" ] || return 0
    uc_n=0
    while hosts_clean_mounted "$uc_pid" && [ "$uc_n" -lt 4 ]; do
        nsenter -t "$uc_pid" -m -- umount /system/etc/hosts >/dev/null 2>&1 || break
        uc_n=$((uc_n + 1))
    done
    if [ "$uc_n" -gt 0 ]; then
        log "App exclusion: blocking restored for pid $uc_pid"
        return 0
    fi
    return 1
}

apps_active() {
    [ ! -f "$MEOW/disable" ] && [ ! -f "$MEOW/remove" ] && [ -f "$FLAG/adblock" ] && ours "$MEOW/system/etc/hosts" && ! other_module >/dev/null 2>&1
}

apps_clean_pids() {
    grep -l "$CLEAN_MARK" /proc/[0-9]*/mountinfo 2>/dev/null | sed 's#^/proc/##; s#/mountinfo$##' | tr '\n' ' '
}

apps_mounted_count() {
    grep -l "$CLEAN_MARK" /proc/[0-9]*/mountinfo 2>/dev/null | wc -l | tr -d ' '
}

apps_sync() {
    as_active=0
    apps_active && as_active=1
    as_pairs=""
    [ "$as_active" -eq 1 ] && as_pairs=$(app_id_pairs)
    as_clean=" $(apps_clean_pids)"
    if [ -z "$as_pairs" ]; then
        for as_pid in $as_clean; do
            unmount_clean_app "$as_pid"
        done
        return 0
    fi
    for as_d in /proc/[0-9]*; do
        [ -d "$as_d" ] || continue
        as_pid=${as_d#/proc/}
        as_has=0
        case "$as_clean" in *" $as_pid "*) as_has=1 ;; esac
        as_uid=""
        while IFS= read -r as_line; do
            case "$as_line" in
                Uid:*)
                    as_rest=${as_line#Uid:}
                    as_rest=${as_rest#"${as_rest%%[![:space:]]*}"}
                    as_uid=${as_rest%%[!0-9]*}
                    break
                    ;;
            esac
        done < "$as_d/status" 2>/dev/null
        case "$as_uid" in ''|*[!0-9]*) continue ;; esac
        as_uappid=$((as_uid % 100000))
        as_cand=0
        for as_pair in $as_pairs; do
            as_aid=${as_pair#*\|}
            if [ "$as_aid" -eq "$as_uappid" ]; then
                as_cand=1
                break
            fi
        done
        if [ "$as_cand" -eq 0 ] && [ "$as_uappid" -ge 90000 ] && [ "$as_uappid" -le 99999 ]; then
            as_cand=1
        fi
        if [ "$as_cand" -eq 0 ] && [ "$as_has" -eq 0 ]; then
            continue
        fi
        as_name=$(proc_app_name "$as_pid")
        if [ "$as_cand" -eq 1 ] && proc_matches_pairs "$as_name" "$as_uid" "$as_pairs"; then
            if [ "$as_active" -eq 1 ]; then
                mount_clean_app "$as_pid" || true
            elif [ "$as_has" -eq 1 ]; then
                unmount_clean_app "$as_pid"
            fi
        elif [ "$as_has" -eq 1 ]; then
            unmount_clean_app "$as_pid"
        fi
    done
    return 0
}

app_fix_pid() {
    af_pid=$1
    af_try=0
    while [ "$af_try" -lt 12 ]; do
        [ -d "/proc/$af_pid" ] || return 0
        apps_active || return 0
        hosts_clean_mounted "$af_pid" && return 0
        af_pairs=$(app_id_pairs)
        [ -n "$af_pairs" ] || return 0
        af_uid=$(proc_uid "$af_pid")
        af_name=$(proc_app_name "$af_pid")
        if [ -n "$af_uid" ] && [ -n "$af_name" ] && proc_matches_pairs "$af_name" "$af_uid" "$af_pairs"; then
            if hosts_is_mounted "$af_pid"; then
                mount_clean_app "$af_pid" && return 0
            fi
        fi
        af_try=$((af_try + 1))
        sleep 0.25
    done
    return 0
}

app_watcher_alive() {
    aw_pid=$(cat "$FLAG/.adblock_apps.pid" 2>/dev/null)
    case "$aw_pid" in ''|*[!0-9]*) return 1 ;; esac
    kill -0 "$aw_pid" 2>/dev/null || return 1
    aw_cmd=$(tr '\0' ' ' < "/proc/$aw_pid/cmdline" 2>/dev/null)
    case "$aw_cmd" in *adblock.sh*apps-watch*) return 0 ;; *) return 1 ;; esac
}

apps_start() {
    apps_active || return 0
    app_packages | grep -q . || return 0
    app_watcher_alive && return 0
    rm -f "$FLAG/.adblock_apps.pid" 2>/dev/null
    case "$0" in
        /*) ast_self="$0" ;;
        *) ast_self="$PWD/$0" ;;
    esac
    if command -v setsid >/dev/null 2>&1; then
        setsid sh "$ast_self" apps-watch </dev/null >/dev/null 2>&1 &
    else
        sh "$ast_self" apps-watch </dev/null >/dev/null 2>&1 &
    fi
    return 0
}

apps_stop() {
    app_watcher_alive || { rm -f "$FLAG/.adblock_apps.pid" 2>/dev/null; return 0; }
    asp_pid=$(cat "$FLAG/.adblock_apps.pid" 2>/dev/null)
    kill -TERM -- "-$asp_pid" 2>/dev/null || kill -TERM "$asp_pid" 2>/dev/null
    asp_n=0
    while kill -0 "$asp_pid" 2>/dev/null && [ "$asp_n" -lt 10 ]; do
        sleep 0.2
        asp_n=$((asp_n + 1))
    done
    kill -KILL -- "-$asp_pid" 2>/dev/null
    rm -f "$FLAG/.adblock_apps.pid" 2>/dev/null
    log "App exclusion watcher stopped (pid $asp_pid)"
    return 0
}

apps_refresh() {
    apps_stop
    apps_sync
    if apps_active && app_packages | grep -q .; then
        apps_start
    fi
    return 0
}

app_watch_events() {
    trap - 0 2>/dev/null
    while IFS= read -r aw_line; do
        case "$aw_line" in \[*\]) ;; *) continue ;; esac
        aw_body=${aw_line#\[}
        aw_rest=${aw_body#*,}
        aw_pid=${aw_rest%%,*}
        case "$aw_pid" in ''|*[!0-9]*) continue ;; esac
        aw_rest=${aw_rest#*,}
        aw_uid=${aw_rest%%,*}
        aw_rest=${aw_rest#*,}
        aw_pname=${aw_rest%%,*}
        [ -n "$aw_pname" ] || continue
        proc_matches_pairs "$aw_pname" "$aw_uid" "$aw_pairs" || continue
        [ -d "/proc/$aw_pid" ] || continue
        ( app_fix_pid "$aw_pid" ) </dev/null >/dev/null 2>&1 &
    done
}

apps_watch() {
    aw_file="$FLAG/.adblock_apps.pid"
    mkdir -p "$FLAG" 2>/dev/null
    if app_watcher_alive && [ "$(cat "$aw_file" 2>/dev/null)" != "$$" ]; then
        exit 0
    fi
    echo $$ > "$aw_file"
    trap 'rm -f "$FLAG/.adblock_apps.pid"' 0
    trap 'exit 0' 1 2 15
    log "App exclusion watcher started (pid $$)"
    apps_sync
    aw_to=$(command -v timeout 2>/dev/null)
    while :; do
        echo $$ > "$aw_file" 2>/dev/null
        if ! apps_active; then
            apps_sync
            if [ ! -d "$MEOW" ] || [ -f "$MEOW/disable" ] || [ -f "$MEOW/remove" ]; then
                log "App exclusion watcher exiting (module disabled or removed)"
                exit 0
            fi
            sleep 5
            continue
        fi
        aw_pairs=$(app_id_pairs)
        if [ -z "$aw_pairs" ]; then
            apps_sync
            sleep 5
            continue
        fi
        if [ -n "$aw_to" ]; then
            timeout 30 logcat -b events -v raw -s am_proc_start 2>/dev/null | app_watch_events
        else
            logcat -b events -v raw -s am_proc_start 2>/dev/null | app_watch_events
        fi
        sleep 1
    done
}

apps_status() {
    printf 'excluded=%s\n' "$(app_packages | grep -c .)"
    printf 'mounted=%s\n' "$(apps_mounted_count)"
    if app_watcher_alive; then echo "watcher=1"; else echo "watcher=0"; fi
}

apps_list() {
    al_flag="-3"
    [ "$1" = "system" ] && al_flag="-s"
    al_raw=$(pm list packages "$al_flag" -U --user 0 2>/dev/null)
    if ! printf '%s\n' "$al_raw" | grep -q ' uid:'; then
        al_raw=$(pm list packages "$al_flag" 2>/dev/null | while IFS= read -r al_line; do
            al_pkg=${al_line#package:}
            al_uid=$(stat -c %u "/data/data/$al_pkg" 2>/dev/null)
            [ -n "$al_uid" ] && echo "package:$al_pkg uid:$al_uid"
        done)
    fi
    printf '%s\n' "$al_raw" | awk '
    {
        pkg = $1
        sub(/^package:/, "", pkg)
        uid = ""
        for (i = 1; i <= NF; i++) {
            if ($i ~ /^uid:/) { uid = substr($i, 5); sub(/,.*/, "", uid) }
        }
        if (pkg == "" || uid !~ /^[0-9]+$/) next
        print pkg "|" uid
    }' | sort
}

apply() {
    other=0
    other_module >/dev/null && other=1

    if [ -f "$FLAG/adblock" ] && [ -s "$CACHE" ] && [ "$other" -eq 0 ]; then
        if up_to_date; then
            log "Hosts file is up to date, not rebuilt ($MEOW)"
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
    echo " âœ— Another hosts module is active: $conflict"
    echo "RESULT|conflict|$conflict"
    return 1
}

update() {
    check_conflict || return 1
    if ! fetch; then
        if [ -s "$CACHE" ]; then
            echo " âœ¦ Using the previously downloaded list"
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
            echo " âœ¦ Ad block list already downloaded this boot"
            log "Refresh skipped: list already downloaded this boot"
            regenerate
            return $?
        fi
        if [ "$age" -ge 0 ] && [ "$age" -lt "$REFRESH_AGE" ]; then
            echo " âœ¦ Ad block list is less than a day old, not downloading again"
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
        echo " âœ— Could not write the hosts file"
        echo "RESULT|write"
        return 1
    fi
    count=$(blocked_count "$MEOW/system/etc/hosts")
    if [ "${count:-0}" -lt 1000 ]; then
        echo " âœ— Generated hosts file looks invalid"
        echo "RESULT|invalid"
        return 1
    fi
    mounted || bind_live
    apps_refresh
    if mounted; then
        echo " âœ¦ Ad blocking is active ($count domains blocked)"
        echo "RESULT|active|$count"
    else
        echo " âœ¦ Hosts file generated ($count domains), reboot to activate"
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
    apps_refresh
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
    printf 'apps_excluded=%s\n' "$(app_packages | grep -c .)"
    printf 'apps_mounted=%s\n' "$(apps_mounted_count)"
    if app_watcher_alive; then echo "apps_watcher=1"; else echo "apps_watcher=0"; fi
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
    apps-apply)
        apps_refresh
        printf 'RESULT|apps|%s|%s\n' "$(app_packages | grep -c .)" "$(apps_mounted_count)"
        ;;
    apps-sync) apps_sync ;;
    apps-status) apps_status ;;
    apps-list) apps_list "$2" ;;
    apps-watch) apps_watch ;;
    *) echo "usage: $0 fetch|apply|update|refresh|regenerate|enable|disable|status|sync|bind|apps-apply|apps-sync|apps-status|apps-list" >&2; exit 1 ;;
esac
