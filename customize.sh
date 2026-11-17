#!/system/bin/sh

MODDIR="${0%/*}"
FLAG="/data/adb/Box-Brain"
LOG_DIR="$FLAG/Integrity-Box-Logs"
INSTALL_LOG="$LOG_DIR/Installation.log"
LOG_FILE="$LOG_DIR/DeviceType.log"
SCRIPT="$MODPATH/webroot/common_scripts"
MEOW="/data/adb/modules/integrity-box"
BRAND=$(getprop ro.product.system.brand)
TRICKY="/data/adb/tricky_store"
BOOT="/data/adb/service.d"

mkdir -p "$FLAG" || true
mkdir -p "$FLAG/PIF" || true
mkdir -p "$FLAG/TrickyBox" || true
mkdir -p "$LOG_DIR" || true
mkdir -p "$MEOW" || true
mkdir -p "$TRICKY" || true
mkdir -p "$BOOT" || true

# Installation default, guarded so that an upgrade keeps the choice made in the WebUI.
# The test cannot rely on the module directory here: the id became playintegrityfix and
# the migration further down removes the old directory, so "$MEOW/service.sh" reports a
# fresh installation on every upgrade. integrity_box_ui_settings is the marker used by
# the settings copy below, and it is the state that survives a flash.
if [ ! -f "$MEOW/service.sh" ] && [ ! -f "$FLAG/integrity_box_ui_settings" ]; then
    touch "$FLAG/keyswitch"
fi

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

    return 0
}

generate_hosts_block() {
    HOSTS_SOURCE="/system/etc/hosts"
    HOSTS_TARGET="$MODPATH/system/etc/hosts"
    TMP_HOSTS="$MODPATH/hosts.tmp"

    mkdir -p "$MODPATH/system/etc" || return 1

    if [ -f "$HOSTS_SOURCE" ]; then
        awk '
        {
            remove = 0
            for (i = 2; i <= NF; i++) {
                if ($i == "protectt.ai" || $i == "t7.protectt.ai") {
                    remove = 1
                }
            }
            if (!remove) print
        }
        ' "$HOSTS_SOURCE" > "$TMP_HOSTS" || return 1
    else
        printf "127.0.0.1 localhost\n::1 ip6-localhost\n" > "$TMP_HOSTS" || return 1
    fi

    printf "\n0.0.0.0 protectt.ai\n0.0.0.0 t7.protectt.ai\n" >> "$TMP_HOSTS" || return 1

    mv "$TMP_HOSTS" "$HOSTS_TARGET" || return 1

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
    ui_print "  No key press within 60 seconds: Enable by default"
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
    touch "$FLAG/auto-key"
    touch "$FLAG/force-reset"
    touch "$FLAG/PIF/skip_json"
    touch "$FLAG/PIF/skip_key"
    touch "$FLAG/PIF/advanced"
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

install_module() {
    check_integrity
    prepare_directories
    handle_module_props
    check_boot_hash
    setup_environment
    magisk_resetprop_rs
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
# Migrate if >v49
MIGRATE="/data/adb/modules/playintegrityfix"

if [ -d "$MIGRATE/toolkit" ]; then
    debug " ✦ Migrating files to new MODPATH"

    if [ -f "$MIGRATE/apps.txt" ]; then
        cp "$MIGRATE/apps.txt" "$MODPATH/apps.txt"
    fi

    if [ -f "$MIGRATE/custom.pif.prop" ]; then
        cp "$MIGRATE/custom.pif.prop" "$MODPATH/config.meow"
    fi

    rm -rf "$MIGRATE"
    debug " ✦ Migration complete!"
    debug " "
    debug "       N O T I C E "
    debug " ✦ Reboot is mandatory"
    debug " ✦ Play Integrity can fail anytime"
    debug " "
fi

if [ -f "$MEOW/config.meow" ]; then
    cp "$MEOW/config.meow" "$MODPATH/config.meow"
elif [ ! -f "$MEOW/service.sh" ]; then
    cp "$MODPATH/toolkit/pixelify.prop" "$MODPATH/config.meow"
fi

if [ ! -f "$FLAG/integrity_box_ui_settings" ]; then
    cp "$MODPATH/toolkit/integrity_box_ui_settings" "$FLAG/integrity_box_ui_settings"
fi

[ -d "$TRICKY/keys" ] && rm -rf "$TRICKY/keys"
#PATCH_DATE="$(cat "$FLAG/patch.txt" 2>/dev/null)"
#[ -z "$PATCH_DATE" ] && PATCH_DATE="$(date '+%Y-%m-05')"
#echo "all=$PATCH_DATE" > "$TRICKY/security_patch.txt"
 
install_module

# Fresh Installation 
if [ ! -f "$MEOW/service.sh" ]; then
    enable_recommended_settings
    boot_configuration
    detect_rom
    release_source
    
    if [ -z "$(ls -A "$FLAG/PIF" 2>/dev/null)" ] || [ "$BRAND" != "google" ]; then
       touch "$FLAG/PIF/bluejay"
    fi

    sed -i 's/^description=.*/description=> ᴄᴏɴꜰɪɢᴜʀᴇ ᴛʜᴇ ᴍᴏᴅᴜʟᴇ ʙᴇʜᴀᴠɪᴏᴜʀ ʙᴇꜰᴏʀᴇ ʀᴇʙᴏᴏᴛɪɴɢ ʙʏ ᴏᴘᴇɴɪɴɢ ᴛʜᴇ ᴡᴇʙᴜɪ/' "$MEOW/module.prop"
else
    sed -i 's/^description=.*/description=> Fun Fact: You can pass play integrity without OMK, tricky store or tee simulator module/' "$MODPATH/module.prop"
fi

if [ ! -d "/data/adb/modules/ksu-hosts" ] &&
   [ ! -d "/data/adb/modules_update/ksu-hosts" ] &&
   [ ! -d "/data/adb/modules/systemless-hosts-KernelSU-module" ] &&
   [ ! -d "/data/adb/modules_update/systemless-hosts-KernelSU-module" ] &&
   [ ! -d "/data/adb/modules/Re-Malwack" ] &&
   [ ! -d "/data/adb/modules_update/Re-Malwack" ] &&
   [ ! -d "/data/adb/modules/bindhosts" ] &&
   [ ! -d "/data/adb/modules_update/bindhosts" ]; then

    if [ -f "/data/adb/magisk/magisk" ] || [ -d "/data/adb/magisk" ]; then
        generate_hosts_block
    elif [ -d "/data/adb/metamodule" ]; then
        generate_hosts_block
    fi

fi

if [ -x "/data/adb/magisk/magisk" ]; then
    ADDON_ZIP="$MODPATH/toolkit/Addon.zip"
    debug " ✦ Installing addon assistant"
    /data/adb/magisk/magisk --install-module "$ADDON_ZIP" >/dev/null 2>&1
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

# Clean up any leftover files from previous deprecated methods
rm -f /data/data/com.google.android.gms/cache/custom.pif.prop /data/data/com.google.android.gms/custom.pif.prop \
    /data/data/com.google.android.gms/cache/config.meow /data/data/com.google.android.gms/config.meow

# Remove flag from /sdcard to avoid detection 
[ -f /sdcard/zygisk ] || [ -d /sdcard/zygisk ] && rm -rf /sdcard/zygisk

display_footer
exit 0

