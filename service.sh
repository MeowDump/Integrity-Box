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

# Module path and file references
BRAND="$(getprop ro.product.brand)"
MANUFACTURER="$(getprop ro.product.manufacturer)"
PIF="/data/adb/modules/integrity-box"
SCRIPT="$MODPATH/webroot/common_scripts"
BOX="/data/adb/Box-Brain"
LOG_DIR="$BOX/Integrity-Box-Logs"
PROP="$PIF/system.prop"
PROP1="ro.crypto.state=encrypted"
PROP2="ro.build.tags=release-keys"
PROP3="ro.build.type=user"
LOG="$LOG_DIR/service.log"
LOG2="$LOG_DIR/encrypt.log"
#LOG3="$LOG_DIR/autopif.log"
LOG4="$LOG_DIR/twrp.log"
LOG5="$LOG_DIR/tag.log"
LOG6="$LOG_DIR/build.log"

# Log folder
mkdir -p "$LOG_DIR"

# Logger function
log() {
    echo "$(date '+%Y-%m-%d %H:%M:%S') | $1" | tee -a "$LOG"
}

# Boot-Phase Properties
# Wait for boot
if [ -n "$RESETPROP_RS" ]; then
    $PROP_WAIT sys.boot_completed 1
else
    $PROP_WAIT sys.boot_completed 0
fi

# â€¢â€¢â€¢â€¢ EARLY BOOT PROPS â€¢â€¢â€¢â€¢
check_and_set_prop "ro.boot.vbmeta.device_state" "locked"
check_and_set_prop "vendor.boot.vbmeta.device_state" "locked"
check_and_set_prop "ro.boot.verifiedbootstate" "green"
check_and_set_prop "vendor.boot.verifiedbootstate" "green"
check_and_set_prop "ro.boot.flash.locked" "1"
check_and_set_prop "ro.boot.veritymode" "enforcing"
check_and_set_prop "ro.boot.warranty_bit" "0"
check_and_set_prop "ro.warranty_bit" "0"
check_and_set_prop "ro.vendor.boot.warranty_bit" "0"
check_and_set_prop "ro.vendor.warranty_bit" "0"
check_and_set_prop "ro.debuggable" "0"
check_and_set_prop "ro.force.debuggable" "0"
check_and_set_prop "ro.secure" "1"
check_and_set_prop "ro.adb.secure" "1"
check_and_set_prop "sys.oem_unlock_allowed" "0"
check_and_set_prop "ro.build.type" "user"
check_and_set_prop "ro.build.tags" "release-keys"
check_and_set_prop "persist.sys.developer_options" "0"
check_and_set_prop "persist.sys.dev_mode" "0"
check_and_set_prop "persist.sys.debuggable" "0"
check_and_set_prop "ro.oem_unlock_supported" "0"
check_and_set_prop "ro.hardware.virtual_device" "0"
resetprop_if_match "ro.bootmode" "recovery" "unknown"
resetprop_if_match "ro.boot.bootmode" "recovery" "unknown"
resetprop_if_match "vendor.boot.bootmode" "recovery" "unknown"

if [ "${BRAND}" = "realme" ] || [ "${MANUFACTURER}" = "realme" ]; then
    check_and_set_prop "ro.boot.realmebootstate" "green"
    check_and_set_prop "ro.boot.realme.lockstate" "1"
fi

if [ "$BRAND" = "Xiaomi" ] || [ "$MANUFACTURER" = "Xiaomi" ]; then
    check_and_set_prop "ro.secureboot.lockstate" "locked"
fi

# USB/ADB
# Reset system properties if mismatch
#[ -n "$(resetprop sys.usb.adb.disabled)" ] && [ "$(resetprop sys.usb.adb.disabled)" != "1" ] && resetprop sys.usb.adb.disabled 1
#[ -n "$(resetprop service.adb.root)" ] && [ "$(resetprop service.adb.root)" != "0" ] && resetprop service.adb.root 0

# SELinux
check_and_set_prop "ro.boot.selinux" "enforcing"
[ "$IS_MAGISK" = "true" ] && ! [ -f "$MODPATH/skipdelprop" ] && delprop_if_exist "ro.build.selinux"

# Fix SELinux permissions if permissive
#if [ "$(cat /sys/fs/selinux/enforce 2>/dev/null)" = "0" ]; then
#    chmod 640 /sys/fs/selinux/enforce 2>/dev/null
#    chmod 440 /sys/fs/selinux/policy 2>/dev/null
#fi

# Run compact after early props if supported
run_compact
wait_for_boot

# Spoof Encryption 
{
  echo "ENCRYPT CHECK ($(date))"

  if [ -f $BOX/encrypt ]; then
    if grep -qxF "$PROP1" "$PROP"; then
      echo "Prop already exists, no action needed"
    else
      echo "$PROP1" >> "$PROP"
      echo "Spoofed prop: $PROP1"
    fi
  else
    if grep -qxF "$PROP1" "$PROP"; then
      sed -i "\|^${PROP1}\$|d" "$PROP"
      echo "Removed line: $PROP1"
    else
      echo "Prop not present, no action needed"
    fi
  fi

  echo
} >> "$LOG2" 2>&1

# Spoof Tag 
{
  echo "TAG CHECK ($(date))"

  if [ -f $BOX/tag ]; then
    if grep -qxF "$PROP2" "$PROP"; then
      echo "Prop already exists, no action needed"
    else
      echo "$PROP2" >> "$PROP"
      echo "Spoofed prop: $PROP2"
    fi
  else
    if grep -qxF "$PROP2" "$PROP"; then
      sed -i "\|^${PROP2}\$|d" "$PROP"
      echo "Removed line: $PROP2"
    else
      echo "Prop not present, no action needed"
    fi
  fi

  echo
} >> "$LOG5" 2>&1

# Spoof Build 
{
  echo "BUILD CHECK ($(date))"

  if [ -f $BOX/build ]; then
    if grep -qxF "$PROP3" "$PROP"; then
      echo "Prop already exists, no action needed"
    else
      echo "$PROP3" >> "$PROP"
      echo "Spoofed prop: $PROP3"
    fi
  else
    if grep -qxF "$PROP3" "$PROP"; then
      sed -i "\|^${PROP3}\$|d" "$PROP"
      echo "Removed line: $PROP3"
    else
      echo "Prop not present, no action needed"
    fi
  fi

  echo
} >> "$LOG6" 2>&1

sh "$SCRIPT/adblock.sh" sync >/dev/null 2>&1
sh "$SCRIPT/adblock.sh" bind >/dev/null 2>&1
sh "$SCRIPT/adblock.sh" apps-apply >/dev/null 2>&1 || true

# Rename twrp folder to avoid root detection
{
  echo "TWRP/FOX RENAME ($(date))"
  echo
  [ -f $BOX/twrp ] && hide_recovery_folders
} >> "$LOG4" 2>&1

# Hide PIF
if [ -f "$BOX/hidehook" ]; then
   log "hidehook flag found, executing resetprop.sh..."
   sh "$SCRIPT/resetprop.sh"
   log "resetprop.sh executed successfully"
else
   log "hidehook flag not found, skipping resetprop.sh"
fi

# Hide custom ROM
if [ -f "$BOX/spoof-custom-rom-boot" ]; then
   log "spoof-custom-rom-boot flag found, executing prop.sh..."
   sh "$SCRIPT/prop.sh"
   log "prop.sh executed successfully"
else
   log "spoof-custom-rom-boot flag not found, skipping prop.sh"
fi

# Hide sus files
if [ -f "$BOX/nuke-sus-boot" ]; then
   log "nuke-sus-boot flag found, executing susfiles.sh..."
   sh "$SCRIPT/susfiles.sh"
   log "susfiles.sh executed successfully"
else
   log "nuke-sus-boot flag not found, skipping susfiles.sh"
fi

# Spoof selinux status
if [ -f "$BOX/spoof-selinux-boot" ]; then
    log "spoof-selinux-boot flag found"
    if [ "$(getenforce)" != "Enforcing" ]; then
        log "Current SELinux status: $(getenforce), changing to enforcing"
        setenforce 1
        log "SELinux status spoofed to enforcing"
    else
        log "SELinux already enforcing, no change needed"
    fi
else
    log "spoof-selinux-boot flag not found, skipping"
fi

# Override lineage props
if [ -f "$BOX/spoof-los-boot" ]; then
   log "spoof-los-boot flag found, executing override_lineage.sh..."
   sh "$SCRIPT/override_lineage.sh"
   log "override_lineage.sh executed successfully"
else
   log "spoof-los-boot flag not found, skipping override_lineage.sh"
fi

# Nuke lineage props
if [ -f "$BOX/nuke-los-boot" ]; then
   log "nuke-los-boot flag found, executing force_override.sh..."
   sh "$SCRIPT/force_override.sh"
   log "force_override.sh executed successfully"
else
   log "nuke-los-boot flag not found, skipping force_override.sh"
fi

resetprop --compact >/dev/null 2>&1 || true
update_module_description

# Daemon watchdog
if [ -f "$BOX/autopilot" ]; then
    (
        AP_LOCK="/data/adb/Box-Brain/AutoPilot/emergency-monitor.lock/pid"
        HEARTBEAT="$BOX/daemon_heartbeat"

        while :; do
            daemon_pid=""
            if [ -r "$AP_LOCK" ]; then
                daemon_pid=$(cat "$AP_LOCK" 2>/dev/null)
                case "$daemon_pid" in
                    *[!0-9]*|"") daemon_pid="" ;;
                esac
            fi

            if [ ! -f "$BOX/autopilot" ]; then
                :
            elif [ -n "$daemon_pid" ] && kill -0 "$daemon_pid" 2>/dev/null; then
                # Daemon process exists. Avoid duplicate launches.
                :
            else
                # No valid live daemon PID. Check heartbeat before relaunch.
                last=$(cat "$HEARTBEAT" 2>/dev/null)
                case "$last" in
                    *[!0-9]*|"") last=0 ;;
                esac

                now=$(date +%s)
                if [ "$last" -eq 0 ] || [ $((now - last)) -gt 180 ]; then
                    sh "$SCRIPT/autopilot.sh" >/dev/null 2>&1 &
                fi
            fi

            sleep 60
        done
    ) &
fi
