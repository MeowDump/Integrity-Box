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

BOX="/data/adb/Box-Brain"
boot="/data/adb/service.d"
backend="$MODPATH/webroot/common_scripts"
mkdir -p "$BOX/Integrity-Box-Logs"

# Some Magisk setups do not end up applying this module's sepolicy.rule, so
# zygote is denied access to /data/adb and cannot load the Zygisk code.
# Re-apply the rules live, one statement at a time so that an unknown type on
# this device can't skip the rest. Applying an already-present rule is a no-op.
# KernelSU and APatch apply the rule reliably, so this is Magisk-only.
if [ -z "$KSU" ] && [ -z "$APATCH" ] && command -v magiskpolicy >/dev/null 2>&1 && [ -f "$MODPATH/sepolicy.rule" ]; then
    while IFS= read -r rule || [ -n "$rule" ]; do
        case "$rule" in ''|'#'*) continue ;; esac
        magiskpolicy --live "$rule" >/dev/null 2>&1 || true
    done < "$MODPATH/sepolicy.rule"
fi

# Run cleanup on boot
sh "$backend/cleanup.sh" || true
[ ! -d "$MODPATH/toolkit/BootConfiguration" ] || rm -rf "$MODPATH/toolkit/BootConfiguration"

# Handle meow simulator 
if [ -d "/data/adb/modules/teesim" ]; then
    mkdir -p "$BOX"
    [ -f "$BOX/sim-pixel" ] || touch "$BOX/sim-pixel"
    [ -f "$BOX/sim-key" ] || touch "$BOX/sim-key"
    [ -f "$BOX/sim-target" ] || touch "$BOX/sim-target"
else
    [ ! -f "$BOX/sim-pixel" ] || rm "$BOX/sim-pixel"
    [ ! -f "$BOX/sim-key" ] || rm "$BOX/sim-key"
    [ ! -f "$BOX/sim-target" ] || rm "$BOX/sim-target"
fi

# Verify backend perms
for _f in \
    "$MODPATH/webroot/Canary.sh" \
    "$MODPATH/pixelprop.sh" \
    "$MODPATH/libTrickyStoreOSS.so" \
    "$MODPATH/attestation.dex" \
    "$MODPATH/inject" \
    "$MODPATH/daemon" \
    "$MODPATH/sepolicy.rule" \
    "$boot/tricky.sh" \
    "$boot/prop.sh" \
    "$boot/hash.sh" \
    "$boot/lineage.sh" \
    "$boot/.box_cleanup.sh" \
    "$backend/killer.sh" \
    "$backend/teesim.sh" \
    "$backend/susfiles.sh" \
    "$backend/PID.sh" \
    "$backend/web_bridge.sh" \
    "$backend/autopilot.sh" \
    "$backend/multiroot.sh" \
    "$backend/spectre.sh" \
    "$backend/resetprop.sh" \
    "$backend/Report.sh" \
    "$backend/adblock.sh" \
    "$backend/android_id.sh" \
    "$backend/hidefiles.sh" \
    "$backend/status.sh" \
    "$backend/force_override.sh" \
    "$backend/override_lineage.sh" \
    "$backend/keymint.sh" \
    "$backend/hehe.sh" \
    "$backend/zygisk.sh" \
    "$backend/extract_boot.sh"
do
    make_exec "$_f" || true
done

sh "$backend/adblock.sh" apply || true
sh "$backend/android_id.sh" apply || true

if [ -f /data/adb/magisk/magisk ]; then
    for binary in "$MODPATH"/resetprop-rs/resetprop-*; do
        [ -f "$binary" ] || continue
        chmod 755 "$binary"
    done
fi

# Skip disabling built-in spoofing when zygiskless mode is enabled 
if [ -f "$BOX/zygisk" ]; then
    [ -f "$BOX/disablegms" ] && rm -f "$BOX/disablegms"
    [ -f "$BOX/disablevending" ] && rm -f "$BOX/disablevending"
fi

# Handle Vending-specific prop
if [ -f "$BOX/enablevending" ]; then
    check_and_set_prop -f persist.sys.pixelprops.vending true
fi

if [ -f "$BOX/disablevending" ]; then
    check_and_set_prop -f persist.sys.pixelprops.vending false
fi

# Handle GMS-specific props
if [ -f "$BOX/enablegms" ]; then
    check_and_set_prop -f persist.sys.pihooks.disable.gms_key_attestation_block false
    check_and_set_prop -f persist.sys.pihooks.disable.gms_props false
    check_and_set_prop -f persist.sys.pihooks.enabled_features 1
    check_and_set_prop -f persist.sys.pihooks.disable 0
    check_and_set_prop -f persist.sys.kihooks.disable 0
fi

if [ -f "$BOX/disablegms" ]; then
    check_and_set_prop -f persist.sys.pihooks.disable.gms_key_attestation_block true
    check_and_set_prop -f persist.sys.pihooks.disable.gms_props true
    check_and_set_prop -f persist.sys.pihooks.enabled_features 0
    check_and_set_prop -f persist.sys.pihooks.disable 1
    check_and_set_prop -f persist.sys.kihooks.disable 1
fi

# Conditional early sensitive properties
check_and_set_prop ro.boot.warranty_bit 0
check_and_set_prop ro.vendor.boot.warranty_bit 0
check_and_set_prop ro.vendor.warranty_bit 0
check_and_set_prop ro.warranty_bit 0
check_and_set_prop ro.boot.realmebootstate green
check_and_set_prop ro.is_ever_orange 0
check_and_set_prop ro.adb.secure 1
check_and_set_prop ro.boot.veritymode.managed yes
check_and_set_prop ro.debuggable 0
check_and_set_prop ro.force.debuggable 0
check_and_set_prop ro.secure 1
delprop_if_exist ro.boot.verifiedbooterror
delprop_if_exist ro.boot.verifyerrorpart

for PROP in $(resetprop | grep -oE 'ro.*.build.tags'); do
    check_and_set_prop $PROP release-keys
done

for PROP in $(resetprop | grep -oE 'ro.*.build.type'); do
    check_and_set_prop $PROP user
done

# Fix multiple root implementation conflicts 
count=0

[ -e "$BOX/ROOT/apatch" ] && count=$((count + 1))
[ -e "$BOX/ROOT/magisk" ] && count=$((count + 1))
[ -e "$BOX/ROOT/kernelsu" ] && count=$((count + 1))

if [ "$count" -eq 1 ]; then
    sh "$backend/multiroot.sh"
fi

# Handle denylist for magisk users
if [ -d "/data/adb/magisk" ]; then
    echo "Magisk detected."

    if [ -d "$MODPATH/zygisk" ]; then
        # Remove Play Services and Play Store from Magisk DenyList, protect Google Wallet
        sync_magisk_denylist

        # Run common tasks for installation and boot-time
        . "$MODPATH/common_setup.sh"
    else
        # Add Play Services DroidGuard, Play Store, and Google Wallet in scripts-only mode
        magisk --denylist add com.google.android.gms com.google.android.gms.unstable >/dev/null 2>&1 || true
        magisk --denylist add com.android.vending >/dev/null 2>&1 || true
        magisk --denylist add com.google.android.apps.walletnfcrel >/dev/null 2>&1 || true
    fi

else
    echo "Skipped denylist, Bro's not using Magisk"
fi

exit 0
