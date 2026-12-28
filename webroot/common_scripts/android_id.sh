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

BOX="/data/adb/Box-Brain"
SSAID="/data/system/users/0/settings_ssaid.xml"
ORIG="$BOX/ssaid_original.xml"
PENDING="$BOX/ssaid_pending.xml"
TARGET="$BOX/android_id"
RESTORE="$BOX/ssaid_restore"
CHANGED="$BOX/ssaid_changed"
RESULT="$BOX/ssaid_result"
EXPECTED="$BOX/.ssaid_expected"
LOG="$BOX/Integrity-Box-Logs/AndroidID.log"
LOCK="/dev/.integrity_box_ssaid"
WORK="$BOX/.ssaid"

is_abx() {
    [ "$(head -c 3 "$1" 2>/dev/null)" = "ABX" ]
}

settings_count() {
    tr '>' '\n' < "$1" | grep -c '<setting '
}

log() {
    mkdir -p "${LOG%/*}" 2>/dev/null
    echo "[$(date '+%Y-%m-%d %H:%M:%S')] $1" >> "$LOG"
}

fail() {
    rm -rf "$WORK"
    echo "ERROR|$1"
    exit 1
}

decode() {
    if is_abx "$1"; then
        command -v abx2xml >/dev/null 2>&1 || return 1
        abx2xml "$1" "$2.raw" >/dev/null 2>&1 || return 1
    else
        cp -f "$1" "$2.raw" || return 1
    fi
    sed 's/>[[:space:]]*</>\n</g' "$2.raw" > "$2" || return 1
    rm -f "$2.raw"
}

values() {
    awk '/<setting / && / name="/ && / value="/ {
        n = $0; sub(/.* name="/, "", n); sub(/".*/, "", n)
        v = $0; sub(/.* value="/, "", v); sub(/".*/, "", v)
        print n, v
    }' "$1"
}

value_of() {
    values "$1" | awk -v u="$2" '$1 == u { print $2; exit }'
}

prepare() {
    [ -f "$SSAID" ] || fail "Android ID storage not found"
    rm -rf "$WORK"
    mkdir -p "$WORK" || fail "Could not prepare working directory"
    if [ ! -f "$ORIG" ]; then
        cp -f "$SSAID" "$ORIG" || fail "Could not back up the original Android IDs"
    fi
    SRC="$SSAID"
    [ -s "$PENDING" ] && SRC="$PENDING"
    decode "$SRC" "$WORK/in.xml" || fail "Could not read Android ID storage"
    BEFORE=$(settings_count "$WORK/in.xml")
    [ "${BEFORE:-0}" -gt 0 ] || fail "No Android ID entries found"
}

save() {
    after=$(settings_count "$WORK/out.xml")
    [ "$after" -ge 1 ] && [ "$after" -ge $((BEFORE - 1)) ] && [ "$after" -le $((BEFORE + 1)) ] || fail "Android ID storage validation failed"
    grep -q 'name="userkey"' "$WORK/out.xml" || fail "Android ID storage validation failed"
    if is_abx "$SRC" && command -v xml2abx >/dev/null 2>&1 && xml2abx "$WORK/out.xml" "$WORK/out.abx" >/dev/null 2>&1 && is_abx "$WORK/out.abx"; then
        cp -f "$WORK/out.abx" "$PENDING.tmp" || fail "Could not save Android ID"
    else
        cp -f "$WORK/out.xml" "$PENDING.tmp" || fail "Could not save Android ID"
    fi
    mv -f "$PENDING.tmp" "$PENDING" || fail "Could not save Android ID"
    rm -f "$RESTORE" "$RESULT"
    rm -rf "$WORK"
}

check_id() {
    ID=$(printf '%s' "$1" | tr 'A-F' 'a-f')
    printf '%s' "$ID" | grep -Eq '^[0-9a-f]{16}$' || fail "Android ID must be 16 hexadecimal characters"
    [ "$ID" = "0000000000000000" ] && fail "Android ID cannot be all zeros"
}

app_uid() {
    case "$1" in
        *[!A-Za-z0-9._]*|"") return 1 ;;
    esac
    uid=$(pm list packages -U --user 0 2>/dev/null | awk -v p="package:$1" '$1 == p { for (i = 2; i <= NF; i++) if ($i ~ /^uid:/) { u = substr($i, 5); sub(/,.*/, "", u); print u; exit } }')
    [ -n "$uid" ] || uid=$(stat -c %u "/data/data/$1" 2>/dev/null)
    case "$uid" in
        ""|*[!0-9]*) return 1 ;;
    esac
    [ "$uid" -ge 10000 ] || return 1
    echo "$uid"
}

status() {
    printf 'target=%s\n' "$(cat "$TARGET" 2>/dev/null | tr -d '\r\n')"
    sdk=$(getprop ro.build.version.sdk)
    if [ -f "$SSAID" ] && [ "${sdk:-0}" -ge 26 ]; then
        echo "supported=1"
    else
        echo "supported=0"
    fi
    [ -s "$PENDING" ] && echo "pending=1" || echo "pending=0"
    [ -f "$ORIG" ] && echo "backup=1" || echo "backup=0"
    command -v stop >/dev/null 2>&1 && command -v start >/dev/null 2>&1 && echo "live=1" || echo "live=0"
    [ -d "$LOCK" ] && echo "running=1" || echo "running=0"
    [ -f "$RESULT" ] && sed 's/^/result_/' "$RESULT"
    mkdir -p "$WORK" 2>/dev/null
    if [ -f "$SSAID" ] && decode "$SSAID" "$WORK/status.xml"; then
        values "$WORK/status.xml" | awk '$1 != "userkey" { n++; if (!(($2) in s)) { s[$2] = 1; u++; last = $2 } }
            END { printf "apps=%d\n", n; if (u == 1) printf "current=%s\n", last; else if (u > 1) print "current=mixed" }'
    fi
    rm -rf "$WORK"
}

apps() {
    flag="-3"
    [ "$1" = "system" ] && flag="-s"
    [ -f "$SSAID" ] || fail "Android ID storage not found"
    rm -rf "$WORK"
    mkdir -p "$WORK" || fail "Could not prepare working directory"
    src="$SSAID"
    [ -s "$PENDING" ] && src="$PENDING"
    decode "$src" "$WORK/cur.xml" || fail "Could not read Android ID storage"
    values "$WORK/cur.xml" > "$WORK/cur"
    : > "$WORK/orig"
    if [ -f "$ORIG" ] && decode "$ORIG" "$WORK/orig.xml"; then
        values "$WORK/orig.xml" > "$WORK/orig"
    fi
    touch "$CHANGED" 2>/dev/null
    # Prefer the uid-aware listing. Some devices don't support "--user 0"
    # here and return nothing, so fall back to the plain -U listing, then to
    # resolving the uid from the app's data directory.
    pm list packages "$flag" -U --user 0 2>/dev/null > "$WORK/pkgs"
    grep -q ' uid:[0-9]' "$WORK/pkgs" || pm list packages "$flag" -U 2>/dev/null > "$WORK/pkgs"
    if ! grep -q ' uid:[0-9]' "$WORK/pkgs"; then
        pm list packages "$flag" 2>/dev/null | while IFS= read -r line; do
            p="${line#package:}"
            [ -n "$p" ] || continue
            u="$(stat -c %u "/data/data/$p" 2>/dev/null)"
            [ -n "$u" ] || u="$(stat -c %u "/data/user/0/$p" 2>/dev/null)"
            [ -n "$u" ] || u="$(stat -c %u "/data/user_de/0/$p" 2>/dev/null)"
            echo "package:$p uid:${u:-0}"
        done > "$WORK/pkgs"
    fi
    awk -v cur="$WORK/cur" -v orig="$WORK/orig" -v changed="$CHANGED" '
    BEGIN {
        while ((getline l < cur) > 0) { split(l, f, " "); C[f[1]] = f[2] }
        while ((getline l < orig) > 0) { split(l, f, " "); O[f[1]] = f[2] }
        while ((getline l < changed) > 0) T[l] = 1
    }
    {
        pkg = $1; sub(/^package:/, "", pkg); uid = ""
        for (i = 2; i <= NF; i++) if ($i ~ /^uid:/) { uid = substr($i, 5); sub(/,.*/, "", uid) }
        if (pkg == "" || uid !~ /^[0-9]+$/ || uid < 10000) next
        v = (uid in C) ? C[uid] : ""
        ch = ((uid in T) || ((uid in O) && v != "" && O[uid] != v)) ? 1 : 0
        print pkg "|" uid "|" v "|" ch
    }' "$WORK/pkgs" | sort
    rm -rf "$WORK"
}

set_global() {
    check_id "$1"
    prepare
    sed '/<setting /{
/name="userkey"/!{
s/ value="[0-9a-fA-F]*"/ value="'"$ID"'"/
s/ defaultValue="[0-9a-fA-F]*"/ defaultValue="'"$ID"'"/
}
}' "$WORK/in.xml" > "$WORK/out.xml" || fail "Could not update Android ID storage"
    grep -q "value=\"$ID\"" "$WORK/out.xml" || fail "No app entries were updated"
    save
    printf '%s\n' "$ID" > "$TARGET"
    log "Global Android ID set to $ID"
    echo "OK|$ID"
}

set_app() {
    uid=$(app_uid "$1") || fail "App not found"
    check_id "$2"
    prepare
    if grep -q "<setting [^>]* name=\"$uid\"" "$WORK/in.xml"; then
        sed "/<setting [^>]* name=\"$uid\"/{
s/ value=\"[0-9a-fA-F]*\"/ value=\"$ID\"/
s/ defaultValue=\"[0-9a-fA-F]*\"/ defaultValue=\"$ID\"/
}" "$WORK/in.xml" > "$WORK/out.xml" || fail "Could not update Android ID storage"
    else
        awk -v uid="$uid" -v id="$ID" -v pkg="$1" '
        /<setting / && / id="/ { n = $0; sub(/.* id="/, "", n); sub(/".*/, "", n); if (n + 0 > max) max = n + 0 }
        { lines[++c] = $0 }
        END {
            for (i = 1; i <= c; i++) {
                if (!done && lines[i] ~ /<\/settings>/) {
                    printf "<setting id=\"%d\" name=\"%s\" value=\"%s\" package=\"%s\" defaultValue=\"%s\" defaultSysSet=\"true\" tag=\"null\" />\n", max + 1, uid, id, pkg, id
                    done = 1
                }
                print lines[i]
            }
        }' "$WORK/in.xml" > "$WORK/out.xml" || fail "Could not update Android ID storage"
    fi
    [ "$(value_of "$WORK/out.xml" "$uid")" = "$ID" ] || fail "Could not update Android ID storage"
    save
    grep -qx "$uid" "$CHANGED" 2>/dev/null || echo "$uid" >> "$CHANGED"
    log "Android ID for $1 ($uid) set to $ID"
    echo "OK|$1|$ID"
}

restore_app() {
    uid=$(app_uid "$1") || fail "App not found"
    [ -f "$ORIG" ] || fail "No original Android ID saved for this app"
    prepare
    decode "$ORIG" "$WORK/orig.xml" || fail "Could not read the backup"
    orig=$(value_of "$WORK/orig.xml" "$uid")
    if [ -n "$orig" ]; then
        sed "/<setting [^>]* name=\"$uid\"/{
s/ value=\"[0-9a-fA-F]*\"/ value=\"$orig\"/
s/ defaultValue=\"[0-9a-fA-F]*\"/ defaultValue=\"$orig\"/
}" "$WORK/in.xml" > "$WORK/out.xml" || fail "Could not update Android ID storage"
    else
        grep -v "<setting [^>]* name=\"$uid\"" "$WORK/in.xml" > "$WORK/out.xml" || fail "Could not update Android ID storage"
    fi
    save
    if [ -f "$CHANGED" ]; then
        grep -vx "$uid" "$CHANGED" > "$CHANGED.tmp"
        mv -f "$CHANGED.tmp" "$CHANGED"
    fi
    log "Android ID for $1 ($uid) restored"
    echo "OK|$1|restore"
}

restore() {
    [ -f "$ORIG" ] || fail "No backup found"
    cp -f "$ORIG" "$PENDING.tmp" || fail "Could not restore Android ID"
    mv -f "$PENDING.tmp" "$PENDING" || fail "Could not restore Android ID"
    rm -f "$TARGET" "$CHANGED" "$RESULT"
    touch "$RESTORE"
    log "Original Android IDs queued for restore"
    echo "OK|restore"
}

apply() {
    [ -s "$PENDING" ] && [ -f "$SSAID" ] || return 0
    cp -f "$SSAID" "$BOX/ssaid_previous.xml" 2>/dev/null
    if cat "$PENDING" > "$SSAID" && cmp -s "$PENDING" "$SSAID"; then
        rm -f "$SSAID.bak" "$PENDING"
        if [ -f "$RESTORE" ]; then
            rm -f "$RESTORE" "$ORIG"
        fi
        rm -f "$BOX/ssaid_previous.xml"
        return 0
    fi
    if [ -f "$BOX/ssaid_previous.xml" ]; then
        cat "$BOX/ssaid_previous.xml" > "$SSAID"
    fi
    rm -f "$BOX/ssaid_previous.xml"
    return 1
}

result() {
    printf 'state=%s\ntime=%s\ndetail=%s\n' "$1" "$(date +%s)" "$2" > "$RESULT"
    log "Apply now: $1 $2"
}

apply_now() {
    [ -s "$PENDING" ] || fail "There are no pending changes"
    [ -f "$SSAID" ] || fail "Android ID storage not found"
    command -v stop >/dev/null 2>&1 && command -v start >/dev/null 2>&1 || fail "Restarting Android is not supported on this device"
    mkdir "$LOCK" 2>/dev/null || fail "Android ID is already being applied"
    result running ""
    if command -v setsid >/dev/null 2>&1; then
        setsid sh "$0" live < /dev/null > /dev/null 2>&1 &
    else
        nohup sh "$0" live < /dev/null > /dev/null 2>&1 &
    fi
    echo "OK|restarting"
}

framework_up() {
    [ "$framework" = 1 ] && return 0
    framework=1
    start
}

live() {
    for g in /sys/fs/cgroup /acct /dev/cpuctl /dev/cpuset /dev/stune /dev/memcg /dev/blkio; do
        [ -f "$g/cgroup.procs" ] && echo "$$" > "$g/cgroup.procs" 2>/dev/null
    done
    framework=1
    trap 'framework_up; rm -rf "$LOCK"' EXIT
    trap 'exit 1' HUP INT TERM
    sleep 2
    cp -f "$PENDING" "$EXPECTED" || { result failed "Could not read the pending change"; exit 1; }

    log "Stopping the Android framework"
    framework=0
    stop
    n=0
    while pidof system_server >/dev/null 2>&1 && [ "$n" -lt 30 ]; do
        sleep 1
        n=$((n + 1))
    done
    if pidof system_server >/dev/null 2>&1; then
        rm -f "$EXPECTED"
        result failed "Android did not stop"
        exit 1
    fi

    if ! apply; then
        rm -f "$EXPECTED"
        result failed "Could not write Android ID storage"
        exit 1
    fi
    log "Android ID storage updated, starting the Android framework"
    framework_up

    n=0
    until service check settings 2>/dev/null | grep -q ': found'; do
        [ "$n" -ge 180 ] && break
        sleep 1
        n=$((n + 1))
    done
    sleep 5

    mkdir -p "$WORK"
    if decode "$SSAID" "$WORK/live.xml" && decode "$EXPECTED" "$WORK/expected.xml"; then
        values "$WORK/expected.xml" > "$WORK/expected"
        values "$WORK/live.xml" > "$WORK/live"
        bad=$(awk -v live="$WORK/live" 'BEGIN { while ((getline l < live) > 0) { split(l, f, " "); L[f[1]] = f[2] } }
            ($1 in L) && L[$1] != $2 { n++ } END { print n + 0 }' "$WORK/expected")
        if [ "$bad" -eq 0 ]; then
            result applied ""
        else
            result failed "Android restored $bad previous IDs"
        fi
    else
        result applied "unverified"
    fi
    rm -rf "$WORK" "$EXPECTED"
}

case "$1" in
    status) status ;;
    apps) apps "$2" ;;
    set) set_global "$2" ;;
    app) set_app "$2" "$3" ;;
    restoreapp) restore_app "$2" ;;
    restore) restore ;;
    apply) apply ;;
    applynow) apply_now ;;
    live) live ;;
    *) echo "Usage: $0 status|apps [system]|set <id>|app <package> <id>|restoreapp <package>|restore|applynow|apply"; exit 1 ;;
esac
