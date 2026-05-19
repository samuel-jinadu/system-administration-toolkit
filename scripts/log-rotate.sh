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
required_vars=(LOG_DIR ARCHIVE_DIR LOG_THRESHOLD_DAYS LOG_RETENTION_DAYS LOGROTATE_LOGFILE)
for var in "${required_vars[@]}"; do
    if [[ -z "${!var:-}" ]]; then
        error "Configuration variable '$var' is not set."
    fi
done


# logging setup
# Ensure log directory exists, then redirect everything
mkdir -p "$(dirname "$LOGROTATE_LOGFILE")"
exec &> "$LOGROTATE_LOGFILE"

# safety checks: 
# verify the log directory exists

if [  ! -d "$LOG_DIR" ]; then
    error "$LOG_DIR does not exist!"
fi

# verify the archive directory exists and is writable
if [ ! -d "$ARCHIVE_DIR" ]; then
    error "directory \"$ARCHIVE_DIR\" does not exist!"
elif [[ ! -w "$ARCHIVE_DIR" || ! -x "$ARCHIVE_DIR" ]]; then
    error "directory \"$ARCHIVE_DIR\" is not accessible (need write + execute)"
fi


# verify disk space before compressing (compression can fail on full disks). 
input_dir=$LOG_DIR
safety_factor=1.2

# Total size of input in KB
total_kb=$(du -sk "$input_dir" | awk '{print $1}')
required_kb=$(awk -v t="$total_kb" -v s="$safety_factor" 'BEGIN{printf "%.0f", t*s}')

# Check space on the filesystem where the output will go
available_kb=$(df -kP "$ARCHIVE_DIR" | awk 'NR==2{print $4}')

if [ "$available_kb" -lt "$required_kb" ]; then
    error "Not enough space. Need ~${required_kb} KB, have ${available_kb} KB."
fi


# Actual work:

# find logs older than a day
did_gzip_error=0

while IFS= read -r -d '' file; do
    if ! gzip "$file"; then
        warn "gzip failed for $file" >&2
        did_gzip_error=1
        continue
    fi
    mv "${file}.gz" "$ARCHIVE_DIR/"
done < <(find "$LOG_DIR" -type f -name "*.log" -mtime +$LOG_THRESHOLD_DAYS  -print0)


# find and delete compressed logs older than 30 days
find "$ARCHIVE_DIR" -type f -name "*.gz" -mtime "+$LOG_RETENTION_DAYS" -delete


# warning code

if [ "$did_gzip_error" -ne 0 ]; then
    warn "Compression of some files failed!"
    exit $WARNING
fi
