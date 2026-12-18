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

F="/data/adb/tricky_store/keybox.xml"
T="/data/adb/tricky_store/keybox.xml.tmp"
L="/data/adb/Box-Brain/Integrity-Box-Logs/remove.log"
X="aristotle,socrates,plato,confucius"

log() {
    if [[ -z "${_L_LOG_INITIALIZED:-}" ]]; then
        : > "$L"
        _L_LOG_INITIALIZED=1
    fi

    echo "- $1" >> "$L"
}

disable_conflict() {
    path="$1"
    flag="$path/disable"
    module="$(basename "$path")"

    if [ -d "$path" ]; then
        touch "$flag"
        log "Conflict detected: $path"
        log "Created disable flag: $flag"
        log "$module will be disabled after boot."
        echo " ✦ $module will be disabled after boot."
    fi
}

delete_if_exist() {
    path="$1"
    if [ -e "$path" ]; then
        rm -rf "$path"
        log "Deleted: $path"
    fi
}

mkdir -p "$(dirname "$L")"
touch "$L"
{
    echo ""
    echo "••••••• Cleanup Started •••••••"

    if [ ! -f "$F" ]; then
        log "File not found: $F"
        echo "••••••• Cleanup Aborted •••••••"
        exit 0
    fi

    log "Removing leftover files"

Z="$(cat "$F")"

Y=""
FIRST=1
IFS=','

for LINE in $(echo "$Z"); do
    for WORD in $X; do
        LINE="${LINE//$WORD/}"
    done
    if [ "$FIRST" -eq 1 ]; then
        Y="$LINE"
        FIRST=0
    else
        Y="$Y
$LINE"
    fi
done

IFS="$OLD_IFS"

printf "%s\n" "$Y" > "$T"
mv "$T" "$F"

    log "Deleting known leftover files from my modules..."
    delete_if_exist /data/adb/integrity_box_verify
	delete_if_exist /data/adb/modules_update/integrity-box/verify.sh
	delete_if_exist /data/adb/service.d/shamiko.sh # we don't need this anymore 
	delete_if_exist /data/adb/modules_update/auto_generated # canary updater
	delete_if_exist /data/adb/modules/auto_generated # canary updater
	delete_if_exist /data/adb/modules_update/playintegrityfix # old module id
	delete_if_exist /data/adb/modules/playintegrityfix # old module id 
	disable_conflict /data/adb/modules_update/playintegrityfork # conflict 
	disable_conflict /data/adb/modules/playintegrityfork # conflict
	disable_conflict /data/adb/modules/COPG-VD # conflict
	disable_conflict /data/adb/modules_update/COPG-VD # conflict
	disable_conflict /data/adb/modules/specter # conflict
	disable_conflict /data/adb/modules_update/specter # conflict
	disable_conflict /data/adb/modules/Yurikey # conflict
	disable_conflict /data/adb/modules_update/Yurikey # conflict
	disable_conflict /data/adb/modules/duck-toolbox # conflict
	disable_conflict /data/adb/modules_update/duck-toolbox # conflict
	delete_if_exist /data/adb/modules_update/integrity-box/hash
	delete_if_exist /data/adb/modules_update/integrity-box/credits.md
	delete_if_exist /data/adb/modules_update/integrity-box/acknowledgement.md
	delete_if_exist /data/adb/modules_update/integrity-box/README.md
	delete_if_exist /data/adb/modules_update/integrity-box/CHANGELOG.md
	delete_if_exist /data/adb/modules/integrity-box/tmp.prop
	delete_if_exist /data/adb/modules/integrity-box/custom.pif.json
	delete_if_exist /data/adb/modules/integrity-box/custom.pif.json.bak
	delete_if_exist /data/adb/modules/integrity-box/pixel.txt.bak
	delete_if_exist /data/adb/modules/integrity-box/pixel.txt
	delete_if_exist /data/adb/modules/integrity-box/pif.prop
	delete_if_exist /data/adb/modules/integrity-box/pif.json
	delete_if_exist /data/adb/modules/integrity-box/toolkit/legacy.prop
	delete_if_exist /data/adb/modules/integrity-box/toolkit/Addon.zip
	delete_if_exist /data/adb/modules/integrity-box/PIXEL_LATEST_HTML
	delete_if_exist /data/adb/modules/integrity-box/PIXEL_OTA_HTML
	delete_if_exist /data/adb/modules/integrity-box/PIXEL_VERSIONS_HTML
	delete_if_exist /data/adb/modules/integrity-box/PIXEL_ZIP_METADATA
	delete_if_exist /data/adb/modules/integrity-box/pixelprop
	delete_if_exist /data/adb/pif.prop
	delete_if_exist /data/adb/service.d/package.sh
	delete_if_exist /data/local/tmp/dialerlog
	delete_if_exist /data/adb/pif.json
	delete_if_exist /data/adb/integrity-box
	delete_if_exist /data/local/tmp/keybox_scan.log
	delete_if_exist /data/local/tmp/keybox_runner.log
	delete_if_exist /data/adb/modules/integrity-box/consent.sh
	delete_if_exist /data/adb/modules/integrity-box/config.md
	delete_if_exist /data/adb/modules/integrity-box/legacy
	delete_if_exist /data/adb/modules/integrity-box/autopif4
	delete_if_exist /data/adb/modules/integrity-box/hello.sh
    echo "••••••• Cleanup Ended •••••••"
    echo " "
} >> "$L" 2>&1

# CONFLICT (Always Strong)
if [ -d "/data/adb/modules_update/tricky_store/zygisk" ] ||
   [ -d "/data/adb/modules/tricky_store/zygisk" ]; then
    touch "/data/adb/modules/tricky_store/disable"
fi

exit 0