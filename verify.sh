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

UPDATE="/data/adb/modules_update/integrity-box"
HASHFILE="$UPDATE/hash"

# Check if hash file exists
if [ ! -f "$HASHFILE" ]; then
    echo " ✦ Hash file not found: $HASHFILE"
    exit 1
fi

while IFS='|' read -r RELPATH EXPECT_SHA256; do
    FILE="$UPDATE/$RELPATH"
    
    # Check if file exists
    if [ ! -f "$FILE" ]; then
        echo " ✦ File $FILE not found!"
        exit 1
    fi

    # Compute the actual SHA256 of the file
    ACTUAL_SHA256=$(sha256sum "$FILE" | awk '{print $1}')

    # Compare the actual and expected hashes
    if [ "$ACTUAL_SHA256" != "$EXPECT_SHA256" ]; then
        echo " ✦ Hash mismatch for $FILE (Expected: $EXPECT_SHA256, Got: $ACTUAL_SHA256)"
        exit 1
    fi
done < "$HASHFILE"
