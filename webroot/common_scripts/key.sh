#!/system/bin/sh

MODPATH="/data/adb/modules/integrity-box"
UPDATEPATH="/data/adb/modules_update/integrity-box"

# Load common functions
if [ -f "$MODPATH/common_func.sh" ]; then
    . "$MODPATH/common_func.sh"
elif [ -f "$UPDATEPATH/common_func.sh" ]; then
    . "$UPDATEPATH/common_func.sh"
else
    echo "ERROR: common_func.sh not found"
    exit 1
fi

# Paths
RECORD="/data/adb/Box-Brain"
TRICKY_STORE="/data/adb/tricky_store"
KEYBOX="$TRICKY_STORE/keybox.xml"
LOG_FILE="$RECORD/Integrity-Box-Logs/keybox.log"
TEMP_FILE="$(mktemp -p /data/local/tmp)"
CLEANUP="$MODPATH/webroot/common_scripts/cleanup.sh"
UCLEANUP="$UPDATEPATH/webroot/common_scripts/cleanup.sh"
BACKUP_DIR="$RECORD/KeyBackup"
TIMESTAMP=$(date '+%Y%m%d_%H%M%S')
KEYBOX_BACKUP="$BACKUP_DIR/keybox_$TIMESTAMP.xml"
SIM_KEY="/data/adb/teesim/keybox.xml"
SIM_KEYBACKUP="$BACKUP_DIR/teesim_keybox_$TIMESTAMP.xml"

log() {
    echo "$*" | tee -a "$LOG_FILE"
}

# Cleanup temp files on exit
trap 'rm -f "$TEMP_FILE"' EXIT

# Create directories
mkdir -p "$TRICKY_STORE" "$RECORD" "$RECORD/Integrity-Box-Logs" "$BACKUP_DIR"
touch "$LOG_FILE"

# Get busybox path
BB=$(P)

# Backup existing keybox with timestamp
if [ -s "$KEYBOX" ]; then
    cp -f "$KEYBOX" "$KEYBOX_BACKUP"
    log " ✦ Backed up default keybox"
fi

# Keybox download URL
KEYBOX_URL="https://github.com/MeowDump/Integrity-Box/releases/download/archive/Megatron"

# Known GitHub IPs (round-robin fallback)
GITHUB_IPS="140.82.112.3 140.82.113.3 140.82.114.3 140.82.115.3"

# Core download helper: tries one method with timeout
_try_download() {
    local url="$1"
    local out="$2"
    local dl_tool="$3"

    rm -f "$out"

    case "$dl_tool" in
        bb_wget)
            [ -n "$BB" ] && "$BB" wget -q --no-check-certificate -T 15 -t 1 -O "$out" "$url" 2>/dev/null
            ;;
        wget)
            wget -q --no-check-certificate --timeout=15 --tries=1 -O "$out" "$url" 2>/dev/null
            ;;
        curl)
            curl -fsSL --connect-timeout 15 --max-time 120 --insecure "$url" -o "$out" 2>/dev/null
            ;;
        curl_resolve)
            # curl with forced DNS (direct IP access, redirects still work)
            local ip="$4"
            curl -fsSL --connect-timeout 15 --max-time 120 --insecure \
                 --resolve "github.com:443:$ip" \
                 "https://github.com/MeowDump/Integrity-Box/releases/download/archive/Megatron" \
                 -o "$out" 2>/dev/null
            ;;
    esac

    [ -s "$out" ]
}

# Normal download with retries and backoff
_phase1_normal() {
    local url="$1"
    local out="$2"
    local attempt=0

    while [ "$attempt" -lt 3 ]; do
        attempt=$((attempt + 1))
        log " ✦ Fetching upstream ($attempt/3)..."

        if [ -n "$BB" ] && _try_download "$url" "$out" "bb_wget"; then return 0; fi
        if _try_download "$url" "$out" "wget"; then return 0; fi
        if _try_download "$url" "$out" "curl"; then return 0; fi

        sleep "$attempt"
    done
    return 1
}

# Temporarily override DNS and retry
_phase2_dns_override() {
    local url="$1"
    local out="$2"
    local attempt=0

    log " ✦ Trying with public DNS..."

    # Save current DNS (best effort)
    local old_dns1 old_dns2
    old_dns1=$(getprop net.dns1 2>/dev/null)
    old_dns2=$(getprop net.dns2 2>/dev/null)

    # Set public DNS temporarily
    setprop net.dns1 8.8.8.8
    setprop net.dns2 1.1.1.1
    setprop net.dns3 8.8.4.4
    sleep 2

    while [ "$attempt" -lt 2 ]; do
        attempt=$((attempt + 1))
        log " ✦ DNS override attempt $attempt/2..."

        if [ -n "$BB" ] && _try_download "$url" "$out" "bb_wget"; then
            _restore_dns "$old_dns1" "$old_dns2"
            return 0
        fi
        if _try_download "$url" "$out" "wget"; then
            _restore_dns "$old_dns1" "$old_dns2"
            return 0
        fi
        if _try_download "$url" "$out" "curl"; then
            _restore_dns "$old_dns1" "$old_dns2"
            return 0
        fi

        sleep 2
    done

    _restore_dns "$old_dns1" "$old_dns2"
    return 1
}

_restore_dns() {
    [ -n "$1" ] && setprop net.dns1 "$1"
    [ -n "$2" ] && setprop net.dns2 "$2"
}

# Direct IP connection (bypass DNS entirely)
_phase3_direct_ip() {
    local out="$1"
    local attempt=0

    log " ✦ Trying direct GitHub IPs..."

    for ip in $GITHUB_IPS; do
        attempt=$((attempt + 1))
        log " ✦ Trying IP $ip ($attempt/4)..."

        if _try_download "" "$out" "curl_resolve" "$ip"; then return 0; fi
        sleep 1
    done
    return 1
}

# Master fail-safe download orchestrator
fail_safe_download() {
    local url="$1"
    local out="$2"

    # Normal retries
    if _phase1_normal "$url" "$out"; then
        log " ✦ Source acquired"
        return 0
    fi

    # DNS override
    if _phase2_dns_override "$url" "$out"; then
        log " ✦ Source acquired (DNS override)"
        return 0
    fi

    # Direct IP
    if _phase3_direct_ip "$out"; then
        log " ✦ Source acquired (Direct IP)"
        return 0
    fi

    log " ✦ ERROR: All download phases exhausted"
    return 1
}

# Flag-based download switch
if [ -f "$RECORD/keyswitch" ]; then
    if ! fail_safe_download "$KEYBOX_URL" "$TEMP_FILE"; then
        log " ✦ ERROR: Download failed - check internet/DNS"
        rm -f "$TEMP_FILE"
        exit 3
    fi
else
    # download
    log " ✦ Fetching keybox from GitHub..."
    if [ -n "$BB" ] && "$BB" wget --help >/dev/null 2>&1; then
        "$BB" wget -q --no-check-certificate -O "$TEMP_FILE" "$KEYBOX_URL"
    elif command -v wget >/dev/null 2>&1; then
        wget -q --no-check-certificate -O "$TEMP_FILE" "$KEYBOX_URL"
    elif command -v curl >/dev/null 2>&1; then
        curl -fsSL --insecure "$KEYBOX_URL" -o "$TEMP_FILE"
    else
        log " ✦ ERROR: No downloader available (wget or curl)"
        exit 2
    fi
fi

# Check Source acquired
if [ ! -s "$TEMP_FILE" ]; then
    log " ✦ ERROR: Keybox update failed"
    log "     Try changing your network DNS"
    log " "
    log "     [ BAD INTERNET CONNECTION ]"
    rm -f "$TEMP_FILE"
    exit 3
fi

# Decode the downloaded file
# The file is encoded as: base64 > hex > ROT13
log " ✦ Decoding keybox file..."

TMP_HEX="$(mktemp -p /data/local/tmp)"

# Base64 decode
CURRENT="$TEMP_FILE"
for i in $(seq 1 10); do
    NEXT="$(mktemp -p /data/local/tmp)"
    if ! base64 -d "$CURRENT" > "$NEXT" 2>/dev/null; then
        log " ✦ ERROR: Base64 decode failed at iteration $i"
        rm -f "$NEXT" "$TMP_HEX"
        exit 4
    fi
    rm -f "$CURRENT"
    CURRENT="$NEXT"
done

# Hex decode
if ! xxd -r -p "$CURRENT" > "$TMP_HEX" 2>/dev/null; then
    log " ✦ ERROR: Hex decoding failed"
    rm -f "$CURRENT" "$TMP_HEX"
    exit 5
fi
rm -f "$CURRENT"

# ROT13 decode into a staging file
NEW_KEYBOX="$(mktemp -p /data/local/tmp)"

if ! tr 'A-Za-z' 'N-ZA-Mn-za-m' < "$TMP_HEX" > "$NEW_KEYBOX"; then
    log " ✦ ERROR: ROT13 decoding failed"
    rm -f "$TMP_HEX" "$NEW_KEYBOX"
    exit 6
fi
rm -f "$TMP_HEX"

# Validate the decoded payload before installing it
if [ ! -s "$NEW_KEYBOX" ]; then
    log " ✦ ERROR: Keybox is empty after decoding"
    rm -f "$NEW_KEYBOX"
    if [ ! -s "$KEYBOX" ] && [ -s "$KEYBOX_BACKUP" ]; then
        cp -f "$KEYBOX_BACKUP" "$KEYBOX"
        log " ✦ Restored backup keybox from $KEYBOX_BACKUP"
    fi
    exit 7
fi

# TrickyStore only accepts an AOSP keybox whose private key is SEC1. A PKCS#8 key
# ("BEGIN PRIVATE KEY") still matches the old loose grep, gets installed, and then
# never produces a device-attesting chain: the device silently drops to basic
# integrity with no way back, because nothing validates the installed file.
if ! grep -q "<Keybox" "$NEW_KEYBOX" 2>/dev/null ||
   ! grep -q "BEGIN EC PRIVATE KEY" "$NEW_KEYBOX" 2>/dev/null ||
   grep -q "BEGIN PRIVATE KEY" "$NEW_KEYBOX" 2>/dev/null; then
    log " ✦ ERROR: Decoded payload is not a usable keybox, current keybox kept"
    log " ✦ A keybox needs a SEC1 EC private key (BEGIN EC PRIVATE KEY);"
    log "     a PKCS#8 key (BEGIN PRIVATE KEY) installs cleanly and only ever"
    log "     reports BASIC_INTEGRITY, with no rollback available"
    rm -f "$NEW_KEYBOX"
    if [ ! -s "$KEYBOX" ] && [ -s "$KEYBOX_BACKUP" ]; then
        cp -f "$KEYBOX_BACKUP" "$KEYBOX"
        log " ✦ Restored backup keybox from $KEYBOX_BACKUP"
    fi
    exit 8
fi

# The signature comes from the chain carried by the keybox. A payload with a
# private key but fewer than three certificate entries passes a "looks like a
# keybox" grep, installs, and still reports basic integrity only.
CERT_COUNT="$(grep -o '<Certificate' "$NEW_KEYBOX" 2>/dev/null | grep -c .)"
if [ "${CERT_COUNT:-0}" -lt 3 ]; then
    log " ✦ ERROR: Keybox chain too short ($CERT_COUNT certificate entries), current keybox kept"
    rm -f "$NEW_KEYBOX"
    exit 8
fi

# Only swap when the content really changed
NEW_HASH="$(sha256sum "$NEW_KEYBOX" 2>/dev/null | awk '{print $1}')"
OLD_HASH="$(sha256sum "$KEYBOX" 2>/dev/null | awk '{print $1}')"

if [ -n "$NEW_HASH" ] && [ "$NEW_HASH" = "$OLD_HASH" ]; then
    log " ✦ Keybox already up to date"
    rm -f "$NEW_KEYBOX"
elif ! mv -f "$NEW_KEYBOX" "$KEYBOX"; then
    log " ✦ ERROR: Failed to install the decoded keybox"
    rm -f "$NEW_KEYBOX"
    if [ -s "$KEYBOX_BACKUP" ]; then
        cp -f "$KEYBOX_BACKUP" "$KEYBOX"
        log " ✦ Restored backup keybox from $KEYBOX_BACKUP"
    fi
    exit 9
else
    log " ✦ Keybox upgrade complete"
    log " "
fi

# Clean temporary files
if [ -f "$CLEANUP" ]; then
  sh "$CLEANUP" > /dev/null 2>&1
elif [ -f "$UCLEANUP" ]; then
  sh "$UCLEANUP" > /dev/null 2>&1
fi

# OMK Keybox Support
OMK_FLAG="/data/adb/Box-Brain/omk-key"
SIM_FLAG="/data/adb/Box-Brain/sim-key"
OMK_MODULE="/data/adb/modules/oh_my_keymint"
SIM_MODULE="/data/adb/modules/teesim"
OMK_DIR="/data/misc/keystore/omk"
OMK_KEYBOX="$OMK_DIR/keybox.xml"
OMK_KEYBOX_BAK="$OMK_DIR/keybox.xml.bak"

# Copy keybox to Oh My KeyMint only when enabled by the user
if [ -d "$OMK_MODULE" ] && [ ! -f "$OMK_MODULE/disable" ]; then
    if [ -f "$OMK_FLAG" ]; then
        if [ -s "$KEYBOX" ] && [ -d "$OMK_DIR" ]; then
            if [ -s "$OMK_KEYBOX" ]; then
                cp -f "$OMK_KEYBOX" "$OMK_KEYBOX_BAK"
                log " ✦ KeyMint attestation archived"
            fi
            if cp -f "$KEYBOX" "$OMK_KEYBOX"; then
                log " ✦ Attestation loaded to KeyMint"
            else
                log " ✦ ERROR: Failed to copy keybox to KeyMint"
            fi
        fi
    else
        log " ✦ Oh My KeyMint keybox update is disabled by user"
    fi
fi

# Copy keybox to TEE-SIM only when enabled by the user
if [ -d "$SIM_MODULE" ] && [ ! -f "$SIM_MODULE/disable" ]; then
    if [ -f "$SIM_FLAG" ]; then
        if [ -s "$KEYBOX" ] && [ -d "/data/adb/teesim" ]; then
            if [ -s "$SIM_KEY" ]; then
                cp -f "$SIM_KEY" "$SIM_KEYBACKUP"
                log " ✦ TEE-SIM attestation archived"
            fi
            if cp -f "$KEYBOX" "$SIM_KEY"; then
                log " ✦ Attestation loaded to TEE-SIM"
            else
                log " ✦ ERROR: Failed to copy keybox to TEE-SIM"
            fi
        fi
    else
        log " ✦ TEE-SIM keybox update is disabled by user"
    fi
fi
