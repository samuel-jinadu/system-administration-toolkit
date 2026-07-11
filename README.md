

# System Administration Toolkit

A collection of production-ready Bash scripts that automate essential server maintenance tasks: **log rotation**, **directory backups**, and **file synchronization**. Every script follows strict conventions for configuration, logging, and exit codes, making the toolkit predictable, testable, and safe to run via cron.

---

## Table of Contents

- [Tasks Automated](#tasks-automated)
- [Conventions](#conventions)
- [Project Structure](#project-structure)
- [Dependencies](#dependencies)
- [Installation](#installation)
- [Configuration](#configuration)
- [Scripts](#scripts)
  - [log-rotate.sh](#log-rotatesh)
  - [backup.sh](#backupsh)
  - [sync.sh](#syncsh)
- [Cron Scheduling](#cron-scheduling)
- [Testing](#testing)
- [Troubleshooting](#troubleshooting)

---

## Tasks Automated

| Task | Script | What it does |
|------|--------|--------------|
| **Log Rotation** | `log-rotate.sh` | Compresses `.log` files older than *N* days with `gzip`, moves them to an archive directory, and deletes archives older than a retention period. |
| **Directory / Database Backup** | `backup.sh` | Creates a timestamped `.tar.gz` archive of a source directory, then enforces a retention policy so only the most recent *N* backups remain. |
| **File Synchronization** | `sync.sh` | Mirrors a source directory to a destination using `rsync --delete`. A dry-run preview warns about deletions before they happen. |

Each script is self-contained: it validates its own inputs, checks pre-conditions (disk space, directory permissions), logs every action, and returns a standardized exit code.

---

## Conventions

All toolkit scripts obey the following rules so operators know exactly what to expect.

| Convention | Value / Path |
|------------|--------------|
| **Script home** | `/opt/toolkit/scripts/` |
| **Log directory** | `/var/log/toolkit/` |
| **Configuration** | `/etc/toolkit/config.sh` (override with `TOOLKIT_CONFIG` env variable) |
| **Exit code: Success** | `0` |
| **Exit code: Warning** | `1` (non-fatal, e.g., empty source, partial compression failure) |
| **Exit code: Error** | `2` (fatal, e.g., missing directory, insufficient disk space, failed command) |
| **Logging format** | `DD.MM.YY-HH:MM:SS | level: message` |
| **Log redirection** | Each script runs `exec &> "$LOGFILE"` so stdout and stderr are captured persistently. |

---

## Project Structure

```
system-administration-toolkit/
├── scripts/
│   ├── log-rotate.sh          # compress, archive, and purge old logs
│   ├── backup.sh              # timestamped tar.gz backups with rotation
│   └── sync.sh                # rsync mirror with deletion warnings
├── config/
│   ├── config.test.sh         # local test paths & settings
│   └── config.prod.sh         # production settings (copied to /etc/toolkit/config.sh)
├── tests/
│   └── test_env/              # disposable directories used by run_tests.sh
├── run_tests.sh               # local test harness (safe, no root required)
├── setup.sh                   # automated installer (must be run as root)
└── README.md                  # this file
```

---

## Dependencies

All scripts rely on standard Linux utilities present on virtually every server:

`bash` `find` `gzip` `tar` `rsync` `df` `awk` `date` `mkdir` `rm` `ls` `touch`

No additional packages are required on a typical Ubuntu / Debian / CentOS / RHEL minimal install.

---

## Installation

### Automated Installation (Recommended)

Run the provided installer as root. It creates system directories, installs scripts and configuration, and sets up cron jobs.

```bash
git clone https://github.com/samuel-jinadu/system-administration-toolkit.git
cd system-administration-toolkit
sudo bash setup.sh
```

The installer will:
1. Create `/opt/toolkit/scripts`, `/var/log/toolkit`, and `/etc/toolkit`
2. Copy scripts to `/opt/toolkit/scripts/`
3. Copy `config/config.prod.sh` to `/etc/toolkit/config.sh`
4. Install cron jobs in `/etc/cron.d/toolkit`
5. Enable and start the system cron daemon

### Manual Installation

If you prefer to install by hand:

```bash
git clone https://github.com/samuel-jinadu/system-administration-toolkit.git
cd system-administration-toolkit

sudo mkdir -p /opt/toolkit/scripts
sudo mkdir -p /var/log/toolkit
sudo mkdir -p /etc/toolkit

sudo cp scripts/*.sh /opt/toolkit/scripts/
sudo cp config/config.prod.sh /etc/toolkit/config.sh
sudo chmod +x /opt/toolkit/scripts/*.sh
```

### Verify a Manual Run

```bash
sudo /opt/toolkit/scripts/log-rotate.sh
sudo /opt/toolkit/scripts/backup.sh
sudo /opt/toolkit/scripts/sync.sh
```

### Inspect Logs

```bash
sudo tail /var/log/toolkit/log-rotate.log
sudo tail /var/log/toolkit/backup.log
sudo tail /var/log/toolkit/sync.log
```

---

## Configuration

All runtime settings live in `/etc/toolkit/config.sh`. This file is sourced at the top of every script. It **must** define:

- Helper functions: `error()`, `warn()`, `info()`
- Exit-code constants: `SUCCESS=0`, `WARNING=1`, `ERROR=2`

You can point to a different config file at runtime by exporting `TOOLKIT_CONFIG`:

```bash
export TOOLKIT_CONFIG="/path/to/custom/config.sh"
```

### Production variables (`/etc/toolkit/config.sh`)

| Variable | Used by | Description | Example |
|----------|---------|-------------|---------|
| `LOG_DIR` | log-rotate.sh | Directory containing `.log` files | `/var/log/myapp` |
| `ARCHIVE_DIR` | log-rotate.sh | Where compressed logs are stored | `/tmp/log_archive` |
| `LOG_THRESHOLD_DAYS` | log-rotate.sh | Compress logs older than this many days | `1` |
| `LOG_RETENTION_DAYS` | log-rotate.sh | Delete archives older than this many days | `30` |
| `LOGROTATE_LOGFILE` | log-rotate.sh | Log output destination | `/var/log/toolkit/log-rotate.log` |
| `BACKUP_SRC` | backup.sh | Directory to back up | `/srv/data` |
| `BACKUP_DEST` | backup.sh | Where to store `.tar.gz` files | `/backups` |
| `BACKUP_RETENTION` | backup.sh | Number of recent backups to keep | `1` |
| `BACKUP_LOGFILE` | backup.sh | Log output destination | `/var/log/toolkit/backup.log` |
| `SYNC_SRC` | sync.sh | Source directory for rsync | `/srv/data/uploads` |
| `SYNC_DEST` | sync.sh | Destination directory | `/backups/uploads` |
| `SYNC_LOGFILE` | sync.sh | Log output destination | `/var/log/toolkit/sync.log` |

**Security note:** Do not store secrets (passwords, API keys) in the world-readable config file. Source a separate `.env` file if credentials are required.

### Test configuration (`config/config.test.sh`)

Used during development. It points all paths into the local `tests/test_env/` tree and logs to `/dev/stdout`, ensuring real system files are never touched. See [Testing](#testing).

---

## Scripts

Each script performs the same pre-flight checks in order:

1. Source configuration (`$TOOLKIT_CONFIG` or `/etc/toolkit/config.sh`)
2. Validate that all mandatory variables are non-empty
3. Ensure the log directory exists and redirect output
4. Verify source/destination directories exist and are writable
5. Verify sufficient disk space exists (with a safety multiplier)
6. Warn and exit with code `1` if the source directory is empty
7. Execute the core task
8. Enforce retention / cleanup rules

### log-rotate.sh

**Purpose:** Prevent log files from filling the disk.

**Input:** `LOG_DIR`, `ARCHIVE_DIR`, `LOG_THRESHOLD_DAYS`, `LOG_RETENTION_DAYS`

**Process:**
1. Find `.log` files in `LOG_DIR` older than `LOG_THRESHOLD_DAYS` days.
2. Compress each file with `gzip`.
3. Move the resulting `.gz` files into `ARCHIVE_DIR`.
4. Delete any `.gz` archives in `ARCHIVE_DIR` older than `LOG_RETENTION_DAYS` days.

**Output:** Compressed archives in `ARCHIVE_DIR`; activity written to `LOGROTATE_LOGFILE`.

**Error handling:**
- Exits `2` if `LOG_DIR` or `ARCHIVE_DIR` does not exist or is not writable.
- Exits `2` if disk space is insufficient.
- Exits `1` if individual files fail to compress; successfully processed files are still archived.
- Exits `0` on full success.

### backup.sh

**Purpose:** Create timestamped compressed backups and enforce a retention policy.

**Input:** `BACKUP_SRC`, `BACKUP_DEST`, `BACKUP_RETENTION`

**Process:**
1. Create `backup_YYYYMMDD_HHMMSS.tar.gz` in `BACKUP_DEST` using `tar -czf`.
2. After a successful archive, delete older backups until only the most recent `BACKUP_RETENTION` files remain.

**Output:** Backup archives in `BACKUP_DEST`; activity written to `BACKUP_LOGFILE`.

**Error handling:**
- Exits `2` if `BACKUP_SRC` is missing, `BACKUP_DEST` is inaccessible, or `tar` fails.
- Exits `2` if disk space is insufficient.
- Exits `1` if the source directory is empty (no backup created).
- Exits `0` on success. Cleanup failures are logged but do not fail the script if the new backup exists.

### sync.sh

**Purpose:** Mirror a source directory to a destination with `rsync`.

**Input:** `SYNC_SRC`, `SYNC_DEST`

**Process:**
1. Run a dry-run (`rsync -avn --delete`) to discover which files would be deleted.
2. Log every pending deletion as a warning.
3. Execute the live sync with `rsync -av --delete`.

**Output:** Destination directory matches the source; activity written to `SYNC_LOGFILE`.

**Error handling:**
- Exits `2` if `SYNC_SRC` or `SYNC_DEST` does not exist or is not writable.
- Exits `2` if disk space is insufficient.
- Exits `1` if the source directory is empty.
- Exits `2` if `rsync` returns a fatal error; exits `0` on success.

---

## Cron Scheduling

If you used `setup.sh`, cron jobs are already installed at `/etc/cron.d/toolkit`:

```cron
SHELL=/bin/bash
PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin

# System Administration Toolkit
0 2 * * *   root   /opt/toolkit/scripts/log-rotate.sh >> /var/log/toolkit/log-rotate.log 2>&1
0 3 * * *   root   /opt/toolkit/scripts/backup.sh    >> /var/log/toolkit/backup.log    2>&1
0 */6 * * * root   /opt/toolkit/scripts/sync.sh      >> /var/log/toolkit/sync.log      2>&1
```

If you installed manually, add these lines to root's crontab (`sudo crontab -e`):

```cron
# System Administration Toolkit
0 2 * * * /opt/toolkit/scripts/log-rotate.sh   # Daily at 02:00
0 3 * * * /opt/toolkit/scripts/backup.sh        # Daily at 03:00
0 */6 * * * /opt/toolkit/scripts/sync.sh        # Every 6 hours
```

Ensure the cron daemon is active:

```bash
sudo systemctl enable cron
sudo systemctl start cron
```

---

## Testing

A local test harness exercises every script in a safe, disposable environment.

### Quick Setup

To create the test environment without running assertions:

```bash
bash run_tests.sh
```

### Run the Full Suite

```bash
bash run_tests.sh 0
```

**What it does:**
1. Removes and recreates `tests/test_env/` with dummy directories and files.
2. Sources `config/config.test.sh` (all paths point inside `tests/test_env/`).
3. Runs success and failure scenarios for each script.
4. Prints a color-coded **PASS / FAIL** summary and the exit code of every test.

### Skip Failure Tests

If you want to skip the first *N* failure scenarios (useful when debugging a specific issue):

```bash
bash run_tests.sh 3   # skips the first 3 failure tests
```

### Test a Single Script Manually

```bash
export TOOLKIT_CONFIG="./config/config.test.sh"
source "$TOOLKIT_CONFIG"
./scripts/log-rotate.sh
./scripts/backup.sh
./scripts/sync.sh
```

You can edit `config/config.test.sh` to simulate edge cases (e.g., extremely low `BACKUP_RETENTION`, missing directories) without affecting production data.

---
## Deployment

This toolkit is designed for installation on any Ubuntu/Debian server.

**Local Testing:** Fully validated on WSL2 and VirtualBox Ubuntu 22.04 using the included `run_tests.sh` harness.

**Production Path:** The `setup.sh` installer creates system directories at `/opt/toolkit/`, installs cron jobs with proper `PATH` and log redirection, and verifies the cron daemon. See [Installation](#installation) for the manual steps.

**Why no live VPS screenshot?** The toolkit is intentionally generic — it is meant to be dropped onto any existing application server (your data pipeline, a web server, a database host) and maintain it. It does not require its own dedicated infrastructure to prove value.

---

## Troubleshooting

| Symptom | Likely cause | Fix |
|---------|--------------|-----|
| **Script exits 2 immediately** | Config file missing or a mandatory variable is unset. | Verify `/etc/toolkit/config.sh` exists and defines every required variable. |
| **"Not enough space" error** | Destination filesystem is too full for the safety margin. | Free disk space or lower the safety factor in the script (not recommended). |
| **Backup/sync warns and exits 1** | Source directory is empty. | Confirm `BACKUP_SRC` or `SYNC_SRC` contains files. |
| **Cron jobs not running** | Cron daemon is stopped or jobs are missing. | Check `systemctl status cron` and `sudo crontab -l` (or `cat /etc/cron.d/toolkit`). |
| **Silent failures** | Output is redirected to the log file. | Inspect `/var/log/toolkit/*.log` for `error:` or `warning:` lines. |
| **"gzip failed" warning** | A `.log` file may be open by another process or permissions are wrong. | Check file locks and ownership in `LOG_DIR`. |

**Debug mode:** If a script misbehaves, run it with Bash tracing to see exactly which command fails:

```bash
sudo bash -x /opt/toolkit/scripts/log-rotate.sh
```

---

## License

This project is released under the MIT License. Use it freely in your own infrastructure.