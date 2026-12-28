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

MODPATH="/data/adb/modules/integrity-box"
. "$MODPATH/common_func.sh"

PROP="$MODPATH/integrity.box.prop"
URL="https://github.com/MeowDump/Integrity-Box/releases/download/archive/pixel.prop"

echo " ✦ $(t "Using lightning download mode")"
echo " ✦ $(t "Applying Meow's recommended pixel props")"
echo " "

TMP="/data/local/tmp/meow.prop"
BACKUP="/data/local/tmp/integrity.box.prop.bak"
NEW="$MODPATH/integrity.box.prop.tmp"

cleanup() {
    rm -f "$TMP" "$NEW" "$BACKUP"
}

trap cleanup EXIT
trap 'exit 1' HUP INT TERM

download_file() {
    rm -f "$TMP"

    case "$DL_MODE" in
        curl)
            "$DOWNLOADER" -k -fLsS --retry 2 --connect-timeout 15 --max-time 60 "$1" -o "$TMP" >/dev/null 2>&1
            ;;
        wget)
            "$DOWNLOADER" --no-check-certificate -q -T 60 "$1" -O "$TMP" >/dev/null 2>&1
            ;;
        busybox)
            "$DOWNLOADER" wget --no-check-certificate -q -T 60 "$1" -O "$TMP" >/dev/null 2>&1
            ;;
        toybox)
            "$DOWNLOADER" wget -q "$1" -O "$TMP" >/dev/null 2>&1
            ;;
        *)
            return 1
            ;;
    esac

    [ -s "$TMP" ]
}

download_with_fallback() {
    download_file "$URL" && return 0

    rm -f "$TMP"

    if [ "$DL_MODE" = "curl" ]; then
        for DNS in 1.1.1.1 8.8.8.8 9.9.9.9; do
            IPS=$(
                nslookup github.com "$DNS" 2>/dev/null |
                awk '
                    /^Address [0-9]+: / { print $3 }
                    /^Address: / { print $2 }
                '
            )

            for IP in $IPS; do
                case "$IP" in
                    *:*)
                        continue
                        ;;
                    *.*.*.*)
                        ;;
                    *)
                        continue
                        ;;
                esac

                if "$DOWNLOADER" -k -fLsS --retry 1 \
                    --connect-timeout 10 --max-time 60 \
                    --resolve "github.com:443:$IP" "$URL" \
                    -o "$TMP" >/dev/null 2>&1 && [ -s "$TMP" ]; then
                    return 0
                fi

                rm -f "$TMP"
            done
        done
    fi

    return 1
}

# The config section is normally carried over from the old file. If the old
# file never had one (or is missing some keys), the result would ship without
# the spoof settings, so make sure every setting exists with a safe default.
# Existing values are never changed, only missing keys are appended.
DEFAULT_CONFIG="spoofBuild=1 spoofProps=1 spoofApps=1 spoofPixel=1 spoofPhotos=1 spoofPatch=1 spoofProvider=0 spoofSignature=0 spoofVendingFinger=1 spoofVendingSdk=0 verboseLogs=0"

ensure_config() {
    file="$1"
    added=0
    if ! grep -q '^# Configuration$' "$file" && ! grep -q '^# Advanced Settings$' "$file"; then
        printf '\n# Configuration\n' >> "$file" || return 1
        added=1
    fi
    for pair in $DEFAULT_CONFIG; do
        key="${pair%%=*}"
        grep -q "^${key}=" "$file" && continue
        printf '%s\n' "$pair" >> "$file" || return 1
        added=1
    done
    [ "$added" -eq 1 ] && echo " ✦ $(t "Restored missing configuration settings")"
    return 0
}

echo " ✦ $(t "Downloading build properties...")"

detect_downloader

if ! download_with_fallback; then
    rm -f "$TMP"
    echo " ✖ $(t "Download failed. Check your internet connection and try again.")"
    echo " ✦ $(t "Existing properties were not changed.")"
    exit 1
fi

if [ ! -s "$TMP" ] ||
   ! grep -q '^MANUFACTURER=' "$TMP" ||
   ! grep -q '^MODEL=' "$TMP" ||
   ! grep -q '^FINGERPRINT=' "$TMP" ||
   ! grep -q '^DEVICE=' "$TMP"; then
    echo " ✖ $(t "Invalid build properties. Existing file was not changed.")"
    exit 1
fi

if [ -f "$PROP" ]; then
    echo " ✦ $(t "Existing integrity.box.prop found.")"

    if grep -q '^# Configuration$' "$PROP"; then
        if ! sed -n '/^# Configuration$/,$p' "$PROP" > "$BACKUP"; then
            echo " ✖ $(t "Failed to preserve configuration.")"
            exit 1
        fi
    elif grep -q '^# Advanced Settings$' "$PROP"; then
        if ! sed -n '/^# Advanced Settings$/,$p' "$PROP" > "$BACKUP"; then
            echo " ✖ $(t "Failed to preserve configuration.")"
            exit 1
        fi
    else
        : > "$BACKUP"
    fi

    if ! cp "$TMP" "$NEW"; then
        echo " ✖ $(t "Failed to prepare properties.")"
        exit 1
    fi

    if [ -s "$BACKUP" ]; then
        printf '\n' >> "$NEW" || exit 1
        cat "$BACKUP" >> "$NEW" || exit 1
    fi
else
    echo " ✦ $(t "No existing integrity.box.prop found.")"

    if ! cp "$TMP" "$NEW"; then
        echo " ✖ $(t "Failed to prepare properties.")"
        exit 1
    fi
fi

if [ ! -s "$NEW" ]; then
    echo " ✖ $(t "Failed to prepare properties.")"
    exit 1
fi

if ! ensure_config "$NEW"; then
    echo " ✖ $(t "Failed to write configuration settings.")"
    exit 1
fi

chmod 0644 "$NEW" || {
    echo " ✖ $(t "Failed to set file permissions.")"
    exit 1
}

if ! mv -f "$NEW" "$PROP"; then
    echo " ✖ $(t "Failed to install properties.")"
    exit 1
fi

echo " "
echo " ✦ $(t "Your PIF configuration is preserved.")"
echo " ✦ $(t "Build properties updated successfully.")"
echo " "
