#!/bin/bash

export SUCCESS=0
export WARNING=1
export ERROR=2

error() {
    timestamp=$(date +%d.%m.%y-%R:%S)
    echo "$timestamp | error: $1"
    exit $ERROR
}

warn() {
    timestamp=$(date +%d.%m.%y-%R:%S)
    echo "$timestamp | warning: $1"
}

info() {
    timestamp=$(date +%d.%m.%y-%R:%S)
    echo "$timestamp | info: $1"
}

export -f error
export -f warn
export -f info

# Exit codes: `0` = success, `1` = warning, `2` = error


# log rotate contants
export LOG_DIR="./tests/test_env/var/log/myapp"
export ARCHIVE_DIR="./tests/test_env/tmp/log_archive"
export LOG_RETENTION_DAYS=30
export LOG_THRESHOLD_DAYS=1
export LOGROTATE_LOGFILE="/dev/stdout"


# backup script contants
export BACKUP_SRC="./tests/test_env/srv/data"
export BACKUP_DEST="./tests/test_env/backups"
export BACKUP_RETENTION=1
export BACKUP_LOGFILE="/dev/stdout"


# sync script constants
export SYNC_SRC="./tests/test_env/srv/data/uploads"
export SYNC_DEST="./tests/test_env/backups/uploads"
export SYNC_LOGFILE="/dev/stdout"
