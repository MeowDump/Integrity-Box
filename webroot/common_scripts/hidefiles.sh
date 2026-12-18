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

VAULT="/data/adb/Vault"
BASE="$VAULT/.hidefiles"
LOG="$VAULT/webui.log"
UNDO="$BASE/last_action.sh"
ERR="$BASE/.error"
HEADER='hmf_restore(){ if [ -e "$1" ] && [ ! -e "$2" ]; then mv "$1" "$2"; fi; }'

mkdir -p "$BASE/.unhide" "$VAULT"

log() {
    echo "$1" >> "$LOG"
}

reason() {
    r=$(grep -v '^[[:space:]]*$' "$ERR" 2>/dev/null | tail -n 1 | sed 's/.*: //')
    echo "${r:-$1}"
}

quote() {
    printf "'%s'" "$(printf '%s' "$1" | sed "s/'/'\\\\''/g")"
}

dev_of() {
    stat -L -c %d "$1" 2>/dev/null
}

lower_path() {
    case "$1" in
        /sdcard/*) l="/data/media/0/${1#/sdcard/}" ;;
        /storage/emulated/[0-9]*/*) r="${1#/storage/emulated/}"; l="/data/media/${r%%/*}/${r#*/}" ;;
        /data/media/*) l="$1" ;;
        *) return 1 ;;
    esac
    [ -d "$(dirname "$l")" ] || return 1
    echo "$l"
}

entries() {
    find "$1" 2>/dev/null | wc -l
}

bytes() {
    find "$1" -type f -exec stat -c %s {} + 2>/dev/null | awk '{s+=$1} END{print s+0}'
}

moved() {
    { [ ! -e "$1" ] && [ ! -L "$1" ]; } && { [ -e "$2" ] || [ -L "$2" ]; }
}

copy_move() {
    s="$1"; d="$2"; tmp="$d.hmf.$$"
    n=$(entries "$s"); b=$(bytes "$s")
    rm -rf "$tmp"
    if ! cp -a "$s" "$tmp" 2>"$ERR"; then
        rm -rf "$tmp"
        if ! cp -R "$s" "$tmp" 2>"$ERR"; then
            rm -rf "$tmp"
            reason "copy failed"
            return 1
        fi
    fi
    if [ "$(entries "$tmp")" != "$n" ] || [ "$(bytes "$tmp")" != "$b" ]; then
        rm -rf "$tmp"
        echo "copy verification failed"
        return 1
    fi
    if ! mv "$tmp" "$d" 2>"$ERR"; then
        rm -rf "$tmp"
        reason "could not finalize copy"
        return 1
    fi
    if ! rm -rf "$s" 2>"$ERR" || [ -e "$s" ]; then
        if [ -d "$d" ] && [ -d "$s" ]; then
            cp -a "$d/." "$s/" 2>/dev/null || cp -R "$d/." "$s/" 2>/dev/null
        fi
        if [ -e "$s" ] && [ "$(entries "$s")" = "$n" ]; then
            rm -rf "$d"
            reason "could not remove original"
        else
            echo "original only partly removed, full copy kept at $d"
        fi
        return 1
    fi
    return 0
}

relocate() {
    s="$1"; d="$2"
    { [ -e "$s" ] || [ -L "$s" ]; } || { echo "not found"; return 1; }
    { [ -e "$d" ] || [ -L "$d" ]; } && { echo "destination already exists"; return 1; }
    [ -d "$(dirname "$d")" ] || { echo "destination folder missing"; return 1; }
    : > "$ERR"
    msg=""
    sd=$(dev_of "$(dirname "$s")"); dd=$(dev_of "$(dirname "$d")")

    if [ -n "$sd" ] && [ "$sd" = "$dd" ]; then
        mv "$s" "$d" 2>"$ERR" && moved "$s" "$d" && return 0
    else
        msg=$(copy_move "$s" "$d") && return 0
    fi

    ls=$(lower_path "$s") || ls="$s"
    ld=$(lower_path "$d") || ld="$d"
    if [ "$ls$ld" != "$s$d" ] && [ -e "$ls" ] && [ ! -e "$ld" ] && [ "$(dev_of "$(dirname "$ls")")" = "$(dev_of "$(dirname "$ld")")" ]; then
        mv "$ls" "$ld" 2>>"$ERR" && moved "$ls" "$ld" && return 0
    fi

    [ -n "$msg" ] && { echo "$msg"; return 1; }
    reason "operation failed"
    return 1
}

add_undo() {
    if [ ! -f "$UNDO" ]; then
        echo "$HEADER" > "$UNDO"
    elif ! grep -q '^hmf_restore()' "$UNDO"; then
        { echo "$HEADER"; cat "$UNDO"; } > "$UNDO.tmp" && mv "$UNDO.tmp" "$UNDO"
    fi
    echo "hmf_restore $(quote "$1") $(quote "$2")" >> "$UNDO"
}

hide() {
    p="$1"; mode="$2"
    if [ ! -e "$p" ] && [ ! -L "$p" ]; then
        log "[SKIP] $p (missing)"
        echo "SKIP|$p|not found"
        return
    fi
    case "$p" in
        /system/addon.d|/vendor/bin/install-recovery.sh)
            log "[SKIP] $p (blocked)"
            echo "FAIL|$p|blocked"
            return
            ;;
    esac

    ts=$(date +%s)
    empty=0
    if [ -d "$p" ]; then
        [ -z "$(ls -A "$p" 2>/dev/null)" ] && empty=1
    elif [ ! -s "$p" ]; then
        empty=1
    fi

    if [ "$empty" = "1" ]; then
        tag="EMPTY"; dst="$BASE/.unhide/$(basename "$p").$ts"
    elif [ "$mode" = "move" ]; then
        tag="MOVE"; dst="$VAULT/$(basename "$p")"
        { [ -e "$dst" ] || [ -L "$dst" ]; } && dst="$dst.$ts"
    else
        tag="RENAME"
        suffix=$(tr -dc a-zA-Z0-9 < /dev/urandom 2>/dev/null | head -c 12)
        dst="$p.${suffix:-$ts}"
    fi

    if msg=$(relocate "$p" "$dst"); then
        add_undo "$dst" "$p"
        log "[$tag] $p -> $dst"
        echo "OK|$p|$tag"
    else
        log "[FAIL] $p: $msg"
        echo "FAIL|$p|$msg"
    fi
}

unhide() {
    [ -f "$UNDO" ] || { echo "RESULT|0|0"; return; }
    ok=0; fail=0
    awk '{a[NR]=$0} END{for(i=NR;i>0;i--)print a[i]}' "$UNDO" > "$UNDO.rev"
    : > "$UNDO.keep"
    while IFS= read -r line; do
        case "$line" in
            "hmf_restore "*) eval "set -- ${line#hmf_restore }" ;;
            "mv "*) eval "set -- ${line#mv }" ;;
            *) continue ;;
        esac
        [ $# -eq 2 ] || continue
        src="$1"; orig="$2"
        if [ ! -e "$src" ] && [ ! -L "$src" ]; then
            [ -e "$orig" ] || log "[MISSING] $src"
            continue
        fi
        if msg=$(relocate "$src" "$orig"); then
            ok=$((ok + 1))
            log "[RESTORE] $src -> $orig"
        else
            fail=$((fail + 1))
            echo "$line" >> "$UNDO.keep"
            log "[FAIL] restore $orig: $msg"
            echo "FAIL|$orig|$msg"
        fi
    done < "$UNDO.rev"
    if [ -s "$UNDO.keep" ]; then
        { echo "$HEADER"; awk '{a[NR]=$0} END{for(i=NR;i>0;i--)print a[i]}' "$UNDO.keep"; } > "$UNDO"
    else
        rm -f "$UNDO"
    fi
    rm -f "$UNDO.rev" "$UNDO.keep" "$ERR"
    echo "RESULT|$ok|$fail"
}

case "$1" in
    hide)
        log "[$(date)] RUN"
        shift
        while [ $# -ge 2 ]; do
            hide "$1" "$2"
            shift 2
        done
        rm -f "$ERR"
        ;;
    unhide)
        log "[$(date)] UNHIDE"
        unhide
        ;;
    *)
        echo "Usage: $0 hide <path> <move|rename> ... | unhide"
        exit 1
        ;;
esac
