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

MODPATH="${0%/*}"
. $MODPATH/common_func.sh

# Paths
BOX="/data/adb/Box-Brain"
LOGDIR="$BOX/Integrity-Box-Logs"
SCRIPT_DIR="$MODPATH/webroot/common_scripts"

mkdir -p "$BOX" "$LOGDIR"
print_header
launch_webui

cleanup_root_logs
cleanup_ota
cleanup_lsposed
cleanup_gapps_logs

download_keybox
reset_tricky_store
verify_trickybox
update_targets

sh "$SCRIPT_DIR/status.sh" || true
sh "$MODPATH/pixelprop.sh" || true
sh "$SCRIPT_DIR/cleanup.sh" >/dev/null 2>&1

handle_security_patch

if [ -d "/data/adb/modules/teesim" ]; then
    sh "$SCRIPT_DIR/teesim.sh" || true
fi

if [ -d "/data/adb/modules/oh_my_keymint" ]; then
    sh "$SCRIPT_DIR/keymint.sh" || true
fi

update_module_description
sync_magisk_denylist
restart_google_services

if [ -f "$BOX/adblock" ]; then
    sh "$SCRIPT_DIR/adblock.sh" refresh 2>&1 | while IFS= read -r line; do
        case "$line" in RESULT\|*) ;; *) echo "$line" ;; esac
    done
fi

echo " "
echo " "
echo "    -- ACTION COMPLETED SUCCESSFULLY --"
check_integrity >/dev/null 2>&1
handle_delay
exit 0

