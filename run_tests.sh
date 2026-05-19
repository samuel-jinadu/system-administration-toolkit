#!/bin/bash

# helper functions
newline() {
    echo ""
}

pass() {
    echo -e "\e[1;32m$1 passed!\e[0m"   # 1; = bold
}

fail() {
    echo -e "\e[1;31m$1 failed! (exit=$exit_code)\e[0m"
    echo "--- script output ---"
    echo "$output"
    echo "---------------------"
}

# SETUP
setup() {
    echo "Running setup routine!"

    # Give Windows time to release directory handles
    sleep 3

    # 1. Remove any old test_env (clean slate)
    rm -rf ./tests/test_env

    # 2. Create all directories
    mkdir -p ./tests/test_env/var/log/myapp         # LOG_DIR
    mkdir -p ./tests/test_env/tmp/log_archive       # ARCHIVE_DIR
    mkdir -p ./tests/test_env/srv/data/uploads
    mkdir -p ./tests/test_env/backups
    mkdir -p ./tests/test_env/var/log/toolkit       # LOG_FILE dir
    mkdir -p "./tests/test_env/backups/uploads"

    # 3. Create dummy files for log rotation
    echo "current log line" > ./tests/test_env/var/log/myapp/app.log
    echo "old log entry that should be rotated" > ./tests/test_env/var/log/myapp/old.log

    # Make old.log look old
    # 2 days ago in seconds since epoch (more portable)
    touch --date="@$(($(date +%s) - 172800))" ./tests/test_env/var/log/myapp/old.log

    # 4. Create dummy files for backup & sync sources
    echo "important application data" > ./tests/test_env/srv/data/important_file.txt
    echo "user uploaded content" > ./tests/test_env/srv/data/uploads/user_upload.txt
    echo "user uploaded content" > ./tests/test_env/srv/data/uploads/user_upload1.txt
    echo "user uploaded content" > ./tests/test_env/srv/data/uploads/user_upload2.txt

    # 5. Create log file
    touch ./tests/test_env/var/log/toolkit/toolkit.log

    # 6. Make dummy backups
        # Real tiny .tar.gz files (optional — empty files work fine for rm/ls tests)
        tar -czf ./tests/test_env/backups/backup_20240110_120000.tar.gz -T /dev/null
        tar -czf ./tests/test_env/backups/backup_20240111_120000.tar.gz -T /dev/null
        tar -czf ./tests/test_env/backups/backup_20240112_120000.tar.gz -T /dev/null
        touch -d "3 days ago" ./tests/test_env/backups/backup_20240110_120000.tar.gz
        touch -d "2 days ago" ./tests/test_env/backups/backup_20240111_120000.tar.gz
        touch -d "1 day ago"  ./tests/test_env/backups/backup_20240112_120000.tar.gz
}

# NEW: captures stdout + stderr and the exit code so we can inspect *why* something failed
run_test() {
    output=$("$@" 2>&1)
    exit_code=$?
}

# -----------------------------------------------------------------------------
# Argument handling: skip N failure tests
SKIP_FAILURES=0
if [ $# -gt 0 ]; then
    SKIP_FAILURES="$1"
fi

export TOOLKIT_CONFIG="./config/config.test.sh"
source "$TOOLKIT_CONFIG"

if [ $# -eq 0 ]; then
    echo "Not yet running tests!"
    setup
    exit 0
fi

# --- Success: rotates old.log, keeps app.log, produces no errors ----------------
echo "Testing log rotate for success"
setup
run_test ./scripts/log-rotate.sh

if [ "$exit_code" -ne "$SUCCESS" ]; then
    fail "Success (exit code $exit_code != $SUCCESS)"
elif [ ! -f "./tests/test_env/tmp/log_archive/old.log.gz" ]; then
    fail "Success (old.log.gz missing from archive)"
elif [ -f "./tests/test_env/var/log/myapp/old.log" ]; then
    fail "Success (old.log was not removed from LOG_DIR)"
elif [ ! -f "./tests/test_env/var/log/myapp/app.log" ]; then
    fail "Success (app.log went missing)"
else
    pass "Success"
fi

newline

# --- Failure tests ---
failure_num=0

should_skip() {
    failure_num=$((failure_num + 1))
    if [ "$failure_num" -le "$SKIP_FAILURES" ]; then
        # echo "Skipping failure test #$failure_num"
        return 0
    fi
    return 1
}

# 1. LOG_DIR missing
if ! should_skip; then
    echo "Testing log rotate for LOG_DIR absence!"
    setup
    rm -rf ./tests/test_env/var/log/myapp
    run_test ./scripts/log-rotate.sh

    if [ "$exit_code" -eq "$ERROR" ] && grep -q "does not exist" <<< "$output"; then
        pass "LOG_DIR absence"
    else
        fail "LOG_DIR absence"
    fi
    newline
fi

# 2. gzip error (directory blocks .gz creation)
if ! should_skip; then
    echo "Testing log rotate for gzip error!"
    setup
    mkdir -p ./tests/test_env/var/log/myapp/old.log.gz
    run_test ./scripts/log-rotate.sh

    if [ "$exit_code" -eq "$WARNING" ] \
       && grep -qE "gzip failed|Compression of some files failed" <<< "$output"
    then
        pass "gzip error"
    else
        fail "gzip error"
    fi
    newline
fi

# 3. Archive directory missing
if ! should_skip; then
    echo "Testing log rotate for archive dir exists and is writeable"
    setup
    rm -rf "./tests/test_env/tmp/log_archive"
    run_test ./scripts/log-rotate.sh

    if [ "$exit_code" -eq "$ERROR" ] && grep -q "does not exist" <<< "$output"; then
        pass "archive dir error"
    else
        fail "archive dir error"
    fi
    newline
fi

# 4. Insufficient disk space (mocked du / df)
if ! should_skip; then
    echo "Testing log rotate for insufficient disk space!"
    setup

    mkdir -p ./tests/test_env/bin

    cat > ./tests/test_env/bin/du <<'EOF'
#!/bin/bash
echo "1000	."
EOF
    chmod +x ./tests/test_env/bin/du

    cat > ./tests/test_env/bin/df <<'EOF'
#!/bin/bash
echo "Filesystem     1K-blocks     Used Available Use% Mounted on"
echo "/dev/fake        1000000   999900       100  99% /fake"
EOF
    chmod +x ./tests/test_env/bin/df

    REAL_PATH="$PATH"
    PATH="./tests/test_env/bin:$PATH"
    run_test ./scripts/log-rotate.sh
    PATH="$REAL_PATH"

    if [ "$exit_code" -eq "$ERROR" ] && grep -q "Not enough space" <<< "$output"; then
        pass "Disk space check"
    else
        fail "Disk space check"
    fi
    newline
fi

# 5. Config file missing
if ! should_skip; then
    echo "Testing log rotate for config absence"
    setup
    (
        export TOOLKIT_CONFIG="./config/config.fake.sh"
        run_test ./scripts/log-rotate.sh

        if [ "$exit_code" -eq "$ERROR" ] && grep -q "Config file.*not found" <<< "$output"; then
            pass "Config check"
        else
            fail "Config check"
        fi
    )
    newline
fi

# 6. Config vars missing
if ! should_skip; then
    echo "Testing log rotate for missing mandatory config variable!"
    setup
    (
        # Copy real config, delete the LOG_DIR line, save to temp file
        grep -v '^export LOG_DIR=' ./config/config.test.sh > ./tests/test_env/config_no_logdir.sh

        export TOOLKIT_CONFIG="./tests/test_env/config_no_logdir.sh"
        unset LOG_DIR                       # ← wipe the inherited value
        run_test ./scripts/log-rotate.sh

        if [ "$exit_code" -eq "$ERROR" ] && grep -q "Configuration variable 'LOG_DIR' is not set" <<< "$output"; then
            pass "Missing mandatory variable"
        else
            fail "Missing mandatory variable"
        fi
    )
fi


# --- Success: makes backup, deletes old backups, produces no errors ----------------
echo "Testing backup script for success"
setup
run_test ./scripts/backup.sh


if [ "$exit_code" -ne "$SUCCESS" ]; then
    fail "Success (exit code $exit_code != $SUCCESS)"
elif [ ! $(find "$BACKUP_DEST" -maxdepth 1 -name "backup_*.tar.gz" | wc -l) -eq 2 ]; then
    fail "Success (unexpected number of backups)"
else
    pass "Success"
fi

newline


# i realised it was pointless writing failure tests since these tests are for my personal use and woud be meaningless in production, tsk tsk what a waste of time



# --- Success: makes backup, deletes old backups, produces no errors ----------------
echo "Testing backup script for success"
setup
run_test ./scripts/sync.sh


if [ "$exit_code" -ne "$SUCCESS" ]; then
    fail "Success (exit code $exit_code != $SUCCESS)"
else
    pass "Success"
fi

newline