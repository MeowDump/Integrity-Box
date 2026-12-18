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
backend="$MODPATH/webroot/common_scripts"

for f in \
    "$MODPATH"/*.sh \
    "$backend"/*.sh \
    "$MODPATH/webroot/Canary.sh" \
    "$MODPATH/libTrickyStoreOSS.so" \
    "$MODPATH/attestation.dex" \
    "$MODPATH/inject" \
    "$MODPATH/daemon"
do
    [ -f "$f" ] && chmod 755 "$f"
done

[ ! -d "$MODPATH/toolkit/BootConfiguration" ] || rm -rf "$MODPATH/toolkit/BootConfiguration"

echo " ✦ Integrity Box updated without a reboot"
exit 0
