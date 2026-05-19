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
required_vars=(BACKUP_SRC BACKUP_DEST BACKUP_RETENTION BACKUP_LOGFILE)
for var in "${required_vars[@]}"; do
    if [[ -z "${!var:-}" ]]; then
        error "Configuration variable '$var' is not set."
    fi
done

# logging setup
# Ensure log directory exists, then redirect everything
mkdir -p "$(dirname "$BACKUP_LOGFILE")"
exec &> "$BACKUP_LOGFILE"


# safety checks: 

# verify backup source directory exists
if [ ! -d "$BACKUP_SRC" ]; then
    error "directory \"$BACKUP_SRC\" does not exist"
fi


# verify the backup destination directory exists and is writable
if [ ! -d "$BACKUP_DEST" ]; then
    error "directory \"$BACKUP_DEST\" does not exist!"
elif [[ ! -w "$BACKUP_DEST" || ! -x "$BACKUP_DEST" ]]; then
    error "directory \"$BACKUP_DEST\" is not accessible (need write + execute)"
fi


# verify disk space before compressing (compression can fail on full disks). 
safety_factor=1.2

# Total size of input in KB
total_kb=$(du -sk "$BACKUP_SRC" | awk '{print $1}')
required_kb=$(awk -v t="$total_kb" -v s="$safety_factor" 'BEGIN{printf "%.0f", t*s}')

# Check space on the filesystem where the output will go
available_kb=$(df -kP "$BACKUP_DEST" | awk 'NR==2{print $4}')

if [ "$available_kb" -lt "$required_kb" ]; then
    error "Not enough space. Need ~${required_kb} KB, have ${available_kb} KB."
fi


# verify BACKUP_SRC dir isnt empty
[ -z "$(find "$BACKUP_SRC" -maxdepth 1 -not -name '.' -not -name '..' -print -quit)" ] && {
    warn "$BACKUP_SRC is empty";
    exit $WARNING;
}


# Actual working code    

# compress everthing in the source into a timestamped file in the destination
timestamp=$(date +%Y%m%d_%H%M%S)
output_filename="backup_$timestamp.tar.gz"
no_of_backups() {
        echo $(find "$BACKUP_DEST" -maxdepth 1 -name "backup_*.tar.gz" | wc -l)
    }
initial_no_of_backups=$(no_of_backups)

if ! tar -czf "$BACKUP_DEST/$output_filename" -C "$(dirname "$BACKUP_SRC")" "$(basename "$BACKUP_SRC")"; then
    error "tar command failed"
else
    info "Backup $output_filename successfully created"
    # delete all older backups so only the most recent x = BACKUP_RETENTION  remain
    purged=0
    until [[ $(no_of_backups) -le $((BACKUP_RETENTION + 1)) ]]; do
        oldest=$(ls -t "$BACKUP_DEST"/backup_*.tar.gz | tail -1)
        rm -- "$oldest"
        purged=$((purged + 1))
    done
    info "$purged backups were purged!"
fi

# logging success

exit $SUCCESS