#!/bin/bash
set -euo pipefail


# Source toolkit configuration (fallback to default path)
CONFIG="${TOOLKIT_CONFIG:-/etc/toolkit/config.sh}"
if [[ -f "$CONFIG" ]]; then
    source "$CONFIG"
else
    timestamp=$(date +%d.%m.%y-%R:%S)
    echo "$timestamp | error: Config file $CONFIG not found"
    exit 2
fi


# Validate mandatory configuration
required_vars=(SYNC_SRC SYNC_DEST SYNC_LOGFILE)
for var in "${required_vars[@]}"; do
    if [[ -z "${!var:-}" ]]; then
        error "Configuration variable '$var' is not set."
    fi
done


# logging setup
# Ensure log directory exists, then redirect everything
mkdir -p "$(dirname "$SYNC_LOGFILE")"
exec &> "$SYNC_LOGFILE"


# safety checks: 

# verify sync source directory exists
if [ ! -d "$SYNC_SRC" ]; then
    error "directory \"$SYNC_SRC\" does not exist"
fi


# verify the sync destination directory exists and is writable
if [ ! -d "$SYNC_DEST" ]; then
    error "directory \"$SYNC_DEST\" does not exist!"
elif [[ ! -w "$SYNC_DEST" || ! -x "$SYNC_DEST" ]]; then
    error "directory \"$SYNC_DEST\" is not accessible (need write + execute)"
fi


# verify destination has enough space for the sync. 
safety_factor=1

# Total size of input in KB
total_kb=$(du -sk "$SYNC_SRC" | awk '{print $1}')
required_kb=$(awk -v t="$total_kb" -v s="$safety_factor" 'BEGIN{printf "%.0f", t*s}')

# Check space on the filesystem where the output will go
available_kb=$(df -kP "$SYNC_DEST" | awk 'NR==2{print $4}')

if [ "$available_kb" -lt "$required_kb" ]; then
    error "Not enough space. Need ~${required_kb} KB, have ${available_kb} KB."
fi


# verify SYNC_SRC dir isnt empty
[ -z "$(find "$SYNC_SRC" -mindepth 1 -print -quit)" ] && {
    warn "$SYNC_SRC is empty";
    exit $WARNING;
}



# main

deletions=$(rsync -avn --delete "$SYNC_SRC/" "$SYNC_DEST/" | grep '^deleting ' || true)
if [ -n "$deletions" ]; then
    warn "sync will delete the following files:"
    echo "$deletions" | while read -r line; do warn "$line"; done
fi

if ! rsync -av --delete "$SYNC_SRC/" "$SYNC_DEST/"; then
    error "rsync command failed!"
else
    info "synchronisation successful!"
fi

exit $SUCCESS