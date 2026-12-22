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

MODDIR="${0%/*}"
FLAG="/data/adb/Box-Brain"
LOG_DIR="$FLAG/Integrity-Box-Logs"
INSTALL_LOG="$LOG_DIR/Installation.log"
LOG_FILE="$LOG_DIR/DeviceType.log"
SCRIPT="$MODPATH/webroot/common_scripts"
MEOW="/data/adb/modules/integrity-box"
TRICKY="/data/adb/tricky_store"
BOOT="/data/adb/service.d"

mkdir -p "$FLAG" || true
mkdir -p "$FLAG/PIF" || true
mkdir -p "$FLAG/TrickyBox" || true
mkdir -p "$LOG_DIR" || true
mkdir -p "$MEOW" || true
mkdir -p "$TRICKY" || true
mkdir -p "$BOOT" || true
touch "$FLAG/keyswitch"

debug() {
    echo "$1" | tee -a "$INSTALL_LOG"
}

check_integrity() {
    debug "========================================="
    debug "          Integrity Box Installer    "
    debug "========================================="
    debug " ✦ Verifying Module Integrity    "
    
    if [ -n "$ZIPFILE" ] && [ -f "$ZIPFILE" ]; then
        if [ -f "$MODPATH/verify.sh" ]; then
            if sh "$MODPATH/verify.sh"; then
                debug " ✦ Module integrity verified." > /dev/null 2>&1
            else
                debug " ✘ Module integrity check failed!"
                exit 1
            fi
        else
            debug " ✘ Missing verification script!"
            exit 1
        fi
    fi
}

setup_environment() {
    debug " ✦ Setting up Environment "
    chmod +x "$SCRIPT/key.sh"
    sh "$SCRIPT/key.sh"
    debug " "
}

magisk_resetprop_rs() {
    # Drop Resetprop-RS if Magisk is unavailable.
    if [ ! -f /data/adb/magisk/magisk ]; then
        rm -rf "$MODPATH/resetprop-rs"
        return 0
    fi
}

tricky_box() {
  # Architecture handling
  case "$ARCH" in
    arm64) ABI_DIR="arm64-v8a" ;;
    arm) ABI_DIR="armeabi-v7a" ;;
    x64) ABI_DIR="x86_64" ;;
    x86) ABI_DIR="x86" ;;
    *) abort "! Unsupported architecture: $ARCH" ;;
  esac

  debug " ✦ Device platform: $ARCH"
  debug " ✦ Using ABI dir: $ABI_DIR"

  LIB_DIR="$MODPATH/lib/$ABI_DIR"

  # Verify required files
  if [ ! -f "$LIB_DIR/libTrickyStoreOSS.so" ] || [ ! -f "$LIB_DIR/libinject.so" ]; then
    abort "! Required libraries not found in $LIB_DIR"
  fi

  debug " ✦ Installing libraries"

  if ! mv "$LIB_DIR/libTrickyStoreOSS.so" "$MODPATH/libTrickyStoreOSS.so"; then
    abort "! Failed to move libTrickyStoreOSS.so"
  fi

  if ! mv "$LIB_DIR/libinject.so" "$MODPATH/inject"; then
    abort "! Failed to move libinject.so"
  fi

  if ! chmod 755 "$MODPATH/inject" "$MODPATH/libTrickyStoreOSS.so"; then
    abort "! Failed to set permissions"
  fi

  rm -rf "$MODPATH/lib"

  debug " ✦ Libraries installed successfully"
  debug " "
}

update_boot_scripts() {
    local src="$SCRIPT/boot"

    mkdir -p "$BOOT" || return 1

    for name in prop.sh lineage.sh hash.sh .box_cleanup.sh tricky.sh; do
        if [ -f "$src/$name" ]; then
            cp -f "$src/$name" "$BOOT/$name" || {
                debug " ✗ Failed to update $name"
                return 1
            }
            chmod 755 "$BOOT/$name"
        else
            debug " ✗ Missing source script: $src/$name"
        fi
    done

    for dir in "$BOOT" /data/adb/post-fs-data.d; do
        mkdir -p "$dir" && cp -f "$src/box_bootloop_saver.sh" "$dir/box_bootloop_saver.sh" && chmod 755 "$dir/box_bootloop_saver.sh" || debug " ✗ Failed to install Bootloop Saver"
    done

    return 0
}

generate_hosts_block() {
    HOSTS_SOURCE="/system/etc/hosts"
    HOSTS_TARGET="$MODPATH/system/etc/hosts"
    TMP_HOSTS="$MODPATH/hosts.tmp"

    DEFAULT_BLOCK="protectt.ai t7.protectt.ai mobile.protectt.ai t3.protectt.ai t4.protectt.ai vpbank.zimperium.com zapac-rfd.zimperium.com cdn.zimperium.com edge.zimperium.com stest.zimperium.com zapac.zimperium.com s3.brimo.nsgt.bri.co.id"

    mkdir -p "$MODPATH/system/etc" || return 1

    if [ -f "$HOSTS_SOURCE" ] && [ "$(head -n 1 "$HOSTS_SOURCE")" != "# Integrity Box ad block" ]; then
        awk -v block="$DEFAULT_BLOCK" '
        BEGIN { n = split(block, b, " "); for (i = 1; i <= n; i++) deny[b[i]] = 1 }
        {
            remove = 0
            for (i = 2; i <= NF; i++) {
                if (tolower($i) in deny) {
                    remove = 1
                }
            }
            if (!remove) print
        }
        ' "$HOSTS_SOURCE" > "$TMP_HOSTS" || return 1
    else
        printf "127.0.0.1 localhost\n::1 ip6-localhost\n" > "$TMP_HOSTS" || return 1
    fi

    if [ -f "$FLAG/bankingbox" ]; then
        printf "\n" >> "$TMP_HOSTS" || return 1
        for d in $DEFAULT_BLOCK; do printf "0.0.0.0 %s\n" "$d" >> "$TMP_HOSTS" || return 1; done
    fi

    mv "$TMP_HOSTS" "$HOSTS_TARGET" || return 1
    chmod 755 "$MODPATH/system" "$MODPATH/system/etc" 2>/dev/null || true
    chmod 644 "$HOSTS_TARGET" 2>/dev/null || true
    chcon u:object_r:system_file:s0 "$MODPATH/system" "$MODPATH/system/etc" "$HOSTS_TARGET" 2>/dev/null || true

    return 0
}

manage_safemode() {
    local timeout_seconds=60 line
    
    ui_print "----------------------------------------"
    ui_print "        Safemode Configuration"
    ui_print "----------------------------------------"
    ui_print " "
    ui_print "  Safemode prevents certain custom ROM-specific"
    ui_print "  functions from running on stock ROMs. This is"
    ui_print "  intended to avoid potentially rare issues such as"
    ui_print "  bootloops or broken cameras on some devices"
    ui_print " "
    ui_print "  Safemode is enabled by default. Disabling it"
    ui_print "  can help improve Play Integrity results"
    ui_print " "
    ui_print "  You can always enable or disable it"
    ui_print "  later, manually through the WebUI"
    ui_print " "
    ui_print "  Volume Up   : Enable Safemode"
    ui_print "  Volume Down : Disable Safemode"
    ui_print " "
    ui_print "  Press a volume key to make your choice..."
    ui_print " "
    ui_print "----------------------------------------"
    read -r -t "$timeout_seconds" line < <(getevent -ql | awk '/KEY_VOLUME/ {print; exit}')

    if [ $? -eq 142 ]; then
        debug " ✦ Timeout: enabling safemode by default"
        touch "$FLAG/safemode" 2>/dev/null
        return 0
    fi

    if echo "$line" | grep -q "KEY_VOLUMEUP"; then
        touch "$FLAG/safemode" 2>/dev/null
        debug " ✦ Volume Up pressed: safemode enabled"
    elif echo "$line" | grep -q "KEY_VOLUMEDOWN"; then
        rm -f "$FLAG/safemode" 2>/dev/null
        debug " ✦ Volume Down pressed: safemode disabled"
    else
        touch "$FLAG/safemode" 2>/dev/null
    fi
}

bootloop_saver_help() {
    debug " ✦ Bootloop Saver is enabled. If your device ever"
    debug "   gets stuck in a bootloop, press the same volume"
    debug "   key twice while it boots (or the power / assistant"
    debug "   key 3 times if a volume key is broken). Every"
    debug "   module gets disabled and the device reboots"
    debug " "
}

manage_bootloop_saver() {
    local timeout_seconds=60 line

    if [ -f "$FLAG/bootloop_saver" ]; then
        touch "$FLAG/.bootloop_prompted" 2>/dev/null
        bootloop_saver_help
        return 0
    fi

    # Asked once already and the user said no: don't ask on every update
    if [ -f "$FLAG/.bootloop_prompted" ]; then
        debug " ✦ Bootloop Saver is off, you can enable it in WebUI settings"
        return 0
    fi
    touch "$FLAG/.bootloop_prompted" 2>/dev/null

    ui_print "----------------------------------------"
    ui_print "      Bootloop Saver Configuration"
    ui_print "----------------------------------------"
    ui_print " "
    ui_print "  Bootloop Saver rescues your device if a"
    ui_print "  module ever causes a bootloop. While the"
    ui_print "  device boots, press the same volume key"
    ui_print "  twice (or the power / assistant key 3 times)"
    ui_print "  and every module gets disabled"
    ui_print " "
    ui_print "  You can always enable or disable it"
    ui_print "  later through the WebUI"
    ui_print " "
    ui_print "  Volume Up   : Enable Bootloop Saver"
    ui_print "  Volume Down : Keep it disabled"
    ui_print " "
    ui_print "  Press a volume key to make your choice..."
    ui_print " "
    ui_print "----------------------------------------"
    read -r -t "$timeout_seconds" line < <(getevent -ql | awk '/KEY_VOLUME/ && /DOWN/ {print; exit}')

    if [ $? -eq 142 ]; then
        debug " ✦ Timeout: Bootloop Saver stays disabled"
        return 0
    fi

    if echo "$line" | grep -q "KEY_VOLUMEUP"; then
        touch "$FLAG/bootloop_saver" 2>/dev/null
        debug " ✦ Volume Up pressed: Bootloop Saver enabled"
        bootloop_saver_help
    elif echo "$line" | grep -q "KEY_VOLUMEDOWN"; then
        debug " ✦ Volume Down pressed: Bootloop Saver disabled"
    fi
}

manage_adblock() {
    local timeout_seconds=60 line

    touch "$FLAG/.adblock_prompted" 2>/dev/null

    ui_print "----------------------------------------"
    ui_print "        Ad Block Configuration"
    ui_print "----------------------------------------"
    ui_print " "
    ui_print "  Ad blocking blocks ads and trackers"
    ui_print "  system-wide using the AdAway hosts list"
    ui_print " "
    ui_print "  You can always enable or disable it"
    ui_print "  and choose another list later through the WebUI"
    ui_print " "
    ui_print "  Volume Up   : Enable Ad Blocking"
    ui_print "  Volume Down : Disable Ad Blocking"
    ui_print " "
    ui_print "  Press a volume key to make your choice..."
    ui_print " "
    ui_print "----------------------------------------"
    read -r -t "$timeout_seconds" line < <(getevent -ql | awk '/KEY_VOLUME/ && /DOWN/ {print; exit}')

    if [ $? -eq 142 ]; then
        debug " ✦ Timeout: ad blocking disabled by default"
        return 0
    fi

    if echo "$line" | grep -q "KEY_VOLUMEUP"; then
        if sh "$SCRIPT/adblock.sh" spaceok; then
            touch "$FLAG/adblock" "$FLAG/adblock_adaway" 2>/dev/null
            debug " ✦ Volume Up pressed: ad blocking enabled"
        else
            sh "$SCRIPT/adblock.sh" space 2>&1 | tee -a "$INSTALL_LOG"
            debug " ✦ Not enough system space, ad blocking left disabled"
            debug "   Free up space and enable it later through the WebUI"
        fi
    elif echo "$line" | grep -q "KEY_VOLUMEDOWN"; then
        debug " ✦ Volume Down pressed: ad blocking disabled"
    fi
}

detect_rom() {
    local TS RESULT=0
    TS="$(date '+%Y-%m-%d %H:%M:%S')"

    > "$LOG_FILE" 2>/dev/null
    echo "ROM Detection Started - $TS" >> "$LOG_FILE" 2>/dev/null

    local props="
        ro.lineage.version
        ro.mod.version
        ro.custom.device
        sys.eliteprops.keybox
        sys.eliteprops.photos
        sys.eliteprops.pixelprops
        ro.lineage.build.version.plat.sdk
        ro.infinity.version
        ro.axion.version
        ro.crdroid.device
    "
    for prop in $props; do
        local val
        val=$(getprop "$prop" 2>/dev/null)
        if [ -n "$val" ]; then
            echo "$TS | Custom ROM detected via prop: $prop=$val" >> "$LOG_FILE" 2>/dev/null
            echo "Result: Custom ROM" >> "$LOG_FILE" 2>/dev/null
            echo "Detection Completed - $(date)" >> "$LOG_FILE" 2>/dev/null
            debug " ✦ ROM type: Custom ROM"
            #Disable built-in spoofing by default 
            touch "$FLAG/disablegms"
            touch "$FLAG/disablevending"
            return 1
        fi
    done

    local pkgs="
        org.lineageos.audiofx
        com.hentai.omaha
        com.nikgapps.overlay.gmscore
        com.android.axion.sandbox
        org.omnirom.omnijaws
        org.omnirom.omnistyle
        org.evolution.updater
        com.caf.fmradio
        org.lineageos.etar
        com.bitgapps.playstore.overlay
        co.aospa.sense.settings.overlay
        org.lineageos.aperture
        org.lineageos.aperture.frameworksbaseoverlay
        android.aosp.overlay
        lineageos.platform
        com.libremobileos.freeform
        org.calyxos.backup.contacts
        net.pixelos.ota
        org.clover.settings.overlay
        com.bootleggers.shishufied.clockfont.LowerAtmosphere
        com.goolag.pif
        com.rising.updater
        com.infinity.updater
    "
    for pkg in $pkgs; do
        if pm path "$pkg" >/dev/null 2>&1; then
            echo "$TS | Custom ROM detected via package: $pkg" >> "$LOG_FILE" 2>/dev/null
            echo "Result: Custom ROM" >> "$LOG_FILE" 2>/dev/null
            echo "Detection Completed - $(date)" >> "$LOG_FILE" 2>/dev/null
            debug " ✦ ROM type: Custom ROM"
            #Disable built-in spoofing by default 
            touch "$FLAG/disablegms"
            touch "$FLAG/disablevending"
            return 1
        fi
    done

    if getprop | grep -iq "lineage" 2>/dev/null; then
        echo "$TS | Custom ROM detected via getprop lineage" >> "$LOG_FILE" 2>/dev/null
        echo "Result: Custom ROM" >> "$LOG_FILE" 2>/dev/null
        echo "Detection Completed - $(date)" >> "$LOG_FILE" 2>/dev/null
        debug " ✦ ROM type: Custom ROM"
        #Disable built-in spoofing by default 
        touch "$FLAG/disablegms"
        touch "$FLAG/disablevending"
        return 1
    fi

    if [ -f /system/build.prop ] && grep -iq "lineage" /system/build.prop 2>/dev/null; then
        echo "$TS | Custom ROM detected via /system/build.prop" >> "$LOG_FILE" 2>/dev/null
        echo "Result: Custom ROM" >> "$LOG_FILE" 2>/dev/null
        echo "Detection Completed - $(date)" >> "$LOG_FILE" 2>/dev/null
        debug " ✦ ROM type: Custom ROM"
        #Disable built-in spoofing by default 
        touch "$FLAG/disablegms"
        touch "$FLAG/disablevending"
        return 1
    fi

    if [ -f /vendor/build.prop ] && grep -iq "lineage" /vendor/build.prop 2>/dev/null; then
        echo "$TS | Custom ROM detected via /vendor/build.prop" >> "$LOG_FILE" 2>/dev/null
        echo "Result: Custom ROM" >> "$LOG_FILE" 2>/dev/null
        echo "Detection Completed - $(date)" >> "$LOG_FILE" 2>/dev/null
        debug " ✦ ROM type: Custom ROM"
        #Disable built-in spoofing by default 
        touch "$FLAG/disablegms"
        touch "$FLAG/disablevending"
        return 1
    fi

    local sensitive_pkgs="
        com.samsung.android.app.updatecenter
        com.samsung.android.biometrics.app.setting
        com.samsung.android.game.gos
        com.sec.android.soagent
        com.xiaomi.account
        com.wssyncmldm
        com.oplus.ota
        com.xiaomi.misettings
        com.oplus.romupdate
    "
    local FOUND_SENSITIVE=0
    for pkg in $sensitive_pkgs; do
        if pm list packages -s 2>/dev/null | grep -q "^package:$pkg$"; then
            FOUND_SENSITIVE=1
            echo "$TS | PM_DETECTED | $pkg" >> "$LOG_FILE" 2>/dev/null
        elif find /system /product /system_ext /apex -type d -name "*$pkg*" 2>/dev/null | grep -q .; then
            FOUND_SENSITIVE=1
            echo "$TS | FS_DETECTED | $pkg" >> "$LOG_FILE" 2>/dev/null
        else
            echo "$TS | NOT_FOUND | $pkg" >> "$LOG_FILE" 2>/dev/null
        fi
    done

    if [ "$FOUND_SENSITIVE" -eq 1 ]; then
        touch "$FLAG/skip" 2>/dev/null
        debug " ✦ ROM type: Stock ROM"
        echo "$TS | ACTION | skip flag created (sensitive stock device)" >> "$LOG_FILE" 2>/dev/null
    fi

    echo "$TS | ACTION | safemode flag created" >> "$LOG_FILE" 2>/dev/null
    echo "Result: Stock ROM" >> "$LOG_FILE" 2>/dev/null
    echo "Detection Completed - $(date)" >> "$LOG_FILE" 2>/dev/null
    debug " ✦ ROM type: Stock ROM"
    manage_safemode
    return 0
}

boot_configuration() {
    debug " ✦ Fresh installation detected"
    debug " ✦ Enabling Boot Configuration UI"
    debug " ✦ Open WebUI after installation to"
    debug "   configure settings before rebooting"
    debug " "

    mkdir -p "$MEOW/webroot"
    cp "$MODPATH/toolkit/BootConfiguration/index.html" "$MEOW/webroot/index.html"
    chmod 644 "$MEOW/webroot/index.html"
}

cleanup() {
    chmod +x "$SCRIPT/cleanup.sh"
    sh "$SCRIPT/cleanup.sh"
}

prepare_directories() {
    debug " ✦ Preparing Required Directories  "
    [ ! -d "/data/adb/modules/integrity-box" ] && mkdir -p "/data/adb/modules/integrity-box"
    [ ! -f "$MODPATH/module.prop" ] && return 1
}

handle_module_props() {
    debug " ✦ Handling Module Properties "
    touch "$MEOW/update"
    cp "$MODPATH/module.prop" "$MEOW/module.prop" > /dev/null 2>&1
}

check_boot_hash() {
    debug " ✦ Creating Verified Boot Hash config"
    debug " "
    if [ ! -f "/data/adb/Box-Brain/hash.txt" ]; then
        touch "/data/adb/Box-Brain/hash.txt"
    fi
}

setup_blacklist() {
    if [ ! -f "$FLAG/blacklist.txt" ]; then
        cp "$MODPATH/toolkit/blacklist.txt" "$FLAG/blacklist.txt"
    fi
}

setup_status() {
    if [ ! -f "$FLAG/status.json" ]; then
        cp "$MODPATH/toolkit/status.json" "$FLAG/status.json"
    fi
}

release_source() {
    nohup am start -a android.intent.action.VIEW -d "https://t.me/MeowRedirect" > /dev/null 2>&1 &
}

enable_recommended_settings() {
    debug " ✦ Enabling Recommended Settings "
    touch "$FLAG/iframe_back_button"
    touch "$FLAG/noredirect"
    touch "$FLAG/ignore"
    touch "$FLAG/keyswitch"
    touch "$FLAG/wait"
    touch "$FLAG/autopilot"
    touch "$FLAG/action_exec"
    touch "$FLAG/force-reset"
    touch "$FLAG/PIF/skip_json"
    touch "$FLAG/PIF/skip_key"
    touch "$FLAG/PIF/advanced"
}

request_hot_install() {
    local f reason=""

    [ "$KSU_HAS_HOT_INSTALL" = "true" ] || return 0
    [ -f "$MEOW/service.sh" ] || return 0
    [ "$MEOW" != "$MODPATH" ] || return 0
    [ -f "$MODPATH/hotinstall.sh" ] || return 0

    for f in classes.dex libTrickyStoreOSS.so inject daemon attestation.dex; do
        if [ -e "$MODPATH/$f" ] || [ -e "$MEOW/$f" ]; then
            cmp -s "$MODPATH/$f" "$MEOW/$f" || reason="$f"
        fi
    done

    if [ -f "$MODPATH/system/etc/hosts" ] && ! cmp -s "$MODPATH/system/etc/hosts" "$MEOW/system/etc/hosts"; then
        debug " ✦ Ad block hosts will apply on next reboot"
    fi

    for dir in zygisk system; do
        [ -d "$MODPATH/$dir" ] || [ -d "$MEOW/$dir" ] || continue
        if [ "$(cd "$MODPATH/$dir" 2>/dev/null && find . -type f ! -path ./etc/hosts | sort)" != "$(cd "$MEOW/$dir" 2>/dev/null && find . -type f ! -path ./etc/hosts | sort)" ]; then
            reason="$dir"
            continue
        fi
        [ "$dir" = system ] && continue
        for f in "$MODPATH/$dir"/*; do
            [ -f "$f" ] || continue
            cmp -s "$f" "$MEOW/$dir/${f##*/}" || reason="$dir"
        done
    done

    if [ -n "$reason" ]; then
        debug " ✦ Reboot required to load the updated ${reason}"
        return 0
    fi

    export MODULE_HOT_INSTALL_REQUEST=true
    export MODULE_HOT_RUN_SCRIPT=hotinstall.sh
    debug " ✦ Hot install: Enjoy, No need to reboot"
}

display_footer() {
    debug "_________________________________________"
    debug " "
    debug "             Installation Completed "
    debug "    This module was released by 𝗠𝗘𝗢𝗪 𝗗𝗨𝗠𝗣"
    debug " "
    debug " "
    debug " "
    debug " "
    debug " "
    debug " "
}

preserve_system_dir() {
    [ -d "$MEOW/system" ] || return 0
    [ "$MEOW" = "$MODPATH" ] && return 0
    mkdir -p "$MODPATH/system" || return 1
    cp -af "$MEOW/system/." "$MODPATH/system/" 2>/dev/null || debug " ✘ Could not preserve system directory"
    chcon -R u:object_r:system_file:s0 "$MODPATH/system" 2>/dev/null || true
}

check_host_module() {
    HOST_CONFLICT=$(ADBLOCK_MODDIR="$MODPATH" sh "$SCRIPT/adblock.sh" other)
    if [ -n "$HOST_CONFLICT" ]; then
        debug " ✦ Another host module detected ($HOST_CONFLICT),"
        debug "    skipping built-in host blocker generation"
        rm -f "$MODPATH/system/etc/hosts"
        rmdir "$MODPATH/system/etc" "$MODPATH/system" 2>/dev/null
    fi
}

install_module() {
#    check_integrity
    prepare_directories
    handle_module_props
    check_boot_hash
    setup_environment
    magisk_resetprop_rs
    preserve_system_dir
    check_host_module
    cleanup
    setup_blacklist
    setup_status
    tricky_box
    update_boot_scripts
}

chmod +x "$MODPATH/hello.sh"
sh "$MODPATH/hello.sh"

echo "
  ___     _                _ _        
 |_ _|_ _| |_ ___ __ _ _ _(_) |_ _  _ 
  | || ' \  _/ -_) _  | '_| |  _| || |
 |___|_||_\__\___\__, |_| |_|\__|\_, |
 | _ ) _____ __  |___/           |__/ 
 | _ \/ _ \ \ /                       
 |___/\___/_\_\                       
                                                
                                      
"

if [ -f "$MEOW/custom.pif.prop" ]; then
    cp "$MEOW/custom.pif.prop" "$MODPATH/integrity.box.prop"
elif [ -f "$MEOW/integrity.box.prop" ]; then
    cp "$MEOW/integrity.box.prop" "$MODPATH/integrity.box.prop"
elif [ ! -f "$MEOW/service.sh" ]; then
    cp "$MODPATH/toolkit/pixelify.prop" "$MODPATH/integrity.box.prop"
fi
if [ -f "$MODPATH/integrity.box.prop" ]; then
    chmod 644 "$MODPATH/integrity.box.prop" 2>/dev/null || true
    chcon u:object_r:system_file:s0 "$MODPATH/integrity.box.prop" 2>/dev/null || true
fi

if [ ! -f "$FLAG/integrity_box_ui_settings" ]; then
    cp "$MODPATH/toolkit/integrity_box_ui_settings" "$FLAG/integrity_box_ui_settings"
fi

[ -d "$TRICKY/keys" ] && rm -rf "$TRICKY/keys"
printf '%s\n' "2026-12-05" > "$FLAG/patch.txt"
printf 'all=%s\n' "$(cat "$FLAG/patch.txt")" > "$TRICKY/security_patch.txt"
 
install_module
rm -f "$FLAG/adblock_apps" "$FLAG/adblock_clean_hosts"
rm -f "$FLAG/auto-key" "$FLAG/auto-action" "$FLAG/AutoPilot/auto-key" "$FLAG/AutoPilot/auto-action"

# Banking Box blocks the handful of hardcoded anti-root / banking detection
# hosts. It used to ship always-on as part of the hosts file, so enable it
# once by default; after that the user controls it in the WebUI.
if [ ! -f "$FLAG/.bankingbox_prompted" ]; then
    touch "$FLAG/bankingbox" "$FLAG/.bankingbox_prompted" 2>/dev/null
    debug " ✦ Banking Box enabled (blocks known anti-root detection hosts)"
fi

# Fresh Installation 
if [ ! -f "$MEOW/service.sh" ]; then
    enable_recommended_settings
    boot_configuration
    detect_rom
    manage_adblock
    manage_bootloop_saver
    release_source

    sed -i 's/^description=.*/description=> ᴄᴏɴꜰɪɢᴜʀᴇ ᴛʜᴇ ᴍᴏᴅᴜʟᴇ ʙᴇʜᴀᴠɪᴏᴜʀ ʙᴇꜰᴏʀᴇ ʀᴇʙᴏᴏᴛɪɴɢ ʙʏ ᴏᴘᴇɴɪɴɢ ᴛʜᴇ ᴡᴇʙᴜɪ/' "$MEOW/module.prop"
else
    sed -i 's/^description=.*/description=> Fun Fact: You can pass play integrity without OMK, tricky store or tee simulator/' "$MODPATH/module.prop"
    if [ ! -f "$FLAG/.adblock_prompted" ]; then
        if [ -f "$FLAG/adblock" ]; then
            touch "$FLAG/.adblock_prompted" 2>/dev/null
        else
            manage_adblock
        fi
    fi
    manage_bootloop_saver
fi

if [ -n "$HOST_CONFLICT" ]; then
    { [ -f "$FLAG/adblock" ] || [ -f "$FLAG/bankingbox" ]; } && debug " ✦ Hosts file skipped, $HOST_CONFLICT already provides one"
elif [ ! -f "$FLAG/adblock" ] && [ ! -f "$FLAG/bankingbox" ]; then
    rm -f "$MODPATH/system/etc/hosts"
    rmdir "$MODPATH/system/etc" "$MODPATH/system" 2>/dev/null
else
    # Only the ad blocker can fill the partition; Banking Box is a few lines.
    [ -f "$FLAG/adblock" ] && sh "$SCRIPT/adblock.sh" space 2>&1 | tee -a "$INSTALL_LOG"
    mkdir -p "$MODPATH/system/etc"
    if [ "$MEOW" != "$MODPATH" ] && [ "$(head -n 1 "$MEOW/system/etc/hosts" 2>/dev/null)" = "# Integrity Box ad block" ]; then
        # Update or hot install: keep the hosts file the user already has.
        # No download and no rebuild, the Action button refreshes it later.
        if cmp -s "$MEOW/system/etc/hosts" "$MODPATH/system/etc/hosts" || cp -af "$MEOW/system/etc/hosts" "$MODPATH/system/etc/hosts"; then
            debug " ✦ Hosts file has been updated!"
        else
            debug " ✗ Could not copy the hosts file, press the Action button after reboot"
        fi
    else
        if [ -f "$FLAG/adblock" ] && [ ! -s "$FLAG/adblock_hosts" ]; then
            debug " ✦ Downloading $(sh "$SCRIPT/adblock.sh" name) hosts, large lists can take a minute..."
            ADBLOCK_ANNOUNCED=1 sh "$SCRIPT/adblock.sh" fetch 2>&1 | tee -a "$INSTALL_LOG"
        fi
        debug " ✦ Building hosts file, please wait..."
        if ADBLOCK_MODDIR="$MODPATH" sh "$SCRIPT/adblock.sh" apply && [ "$(head -n 1 "$MODPATH/system/etc/hosts" 2>/dev/null)" = "# Integrity Box ad block" ]; then
            debug " ✦ Hosts file generated"
        else
            [ -f "$MODPATH/system/etc/hosts" ] || generate_hosts_block
            debug " ✗ Hosts file not generated, press the Action button after reboot"
        fi
    fi
    # Reset SELinux labels on overlay dirs created in manager app context (avoids MCS taint bootloops)
    chmod 755 "$MODPATH/system" "$MODPATH/system/etc" 2>/dev/null || true
    [ -f "$MODPATH/system/etc/hosts" ] && chmod 644 "$MODPATH/system/etc/hosts" 2>/dev/null || true
    chcon -R u:object_r:system_file:s0 "$MODPATH/system" 2>/dev/null || true
fi

if [ -z "$HOST_CONFLICT" ] && [ -x "/data/adb/magisk/magisk" ] && ! grep -qs '^author=integrity-box' /data/adb/modules/hosts/module.prop /data/adb/modules_update/hosts/module.prop; then
    debug " ✦ Installing addon assistant"
    /data/adb/magisk/magisk --install-module "$MODPATH/toolkit/Addon.zip" >/dev/null 2>&1
fi

# Zygiskless installation 
if [ -d /sdcard/zygisk ] || [ -f /sdcard/zygisk ] || [ -f /data/adb/Box-Brain/zygisk ]; then
    debug " ✦ Proceeding Zygiskless Installation"
    debug " ✦ Disabled: Zygisk Attestation fallback"
    debug " ✦ Enabled:  Pixel Mode"
    sed -i 's/^description=.*/description=⏤͟͞𝗣𝗜𝗫𝗘𝗟 𝗠𝗢𝗗𝗘 🍋‍🟩 has been enabled, all zygisk related components has been removed/' "$MODPATH/module.prop"
    sed -i 's/^description=.*/description=⏤͟͞𝗣𝗜𝗫𝗘𝗟 𝗠𝗢𝗗𝗘 🍋‍🟩 has been enabled, all zygisk related components has been removed/' "$MEOW/module.prop"
    rm -rf $MODPATH/common_setup.sh \
        $MODPATH/zygisk \
        $MODPATH/classes.dex
fi

# Run common tasks
if [ -d "$MODPATH/zygisk" ]; then
    . $MODPATH/common_func.sh
    . $MODPATH/common_setup.sh
fi

# Remove flag from /sdcard to avoid detection 
[ -f /sdcard/zygisk ] || [ -d /sdcard/zygisk ] && rm -rf /sdcard/zygisk

request_hot_install
display_footer
[ "$MODULE_HOT_INSTALL_REQUEST" = "true" ] || exit 0
