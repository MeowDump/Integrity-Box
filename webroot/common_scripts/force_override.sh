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

L="/data/adb/Box-Brain/Integrity-Box-Logs/ForceSpoof.log"
mkdir -p "${L%/*}"

getprop | grep -i lineage | while read -r l; do
    p=${l#*[}
    p=${p%%]*}

    echo "$(date '+%F %T') DEL $p" >> "$L"
    delprop_if_exist "$p"
done
