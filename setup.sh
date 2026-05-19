#!/bin/bash
set -euo pipefail

# Run this as root:  sudo bash setup.sh


# 1. Am I root?
if [[ "${EUID:-$(id -u)}" -ne 0 ]]; then
    echo "Error: Run as root (sudo bash setup.sh)" >&2
    exit 1
fi

# 2. Create directories
mkdir -p /opt/toolkit/scripts
mkdir -p /var/log/toolkit
mkdir -p /etc/toolkit

# 3. Copy scripts
cp scripts/*.sh /opt/toolkit/scripts/
chmod +x /opt/toolkit/scripts/*.sh

# 4. Copy config
cp config/config.prod.sh /etc/toolkit/config.sh

# 5. Install cron jobs with PATH and logging
cat > /etc/cron.d/toolkit << 'EOF'
SHELL=/bin/bash
PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin

# Daily at 02:00 — rotate logs
0 2 * * *   root   /opt/toolkit/scripts/log-rotate.sh >> /var/log/toolkit/log-rotate.log 2>&1
# Daily at 03:00 — backup data
0 3 * * *   root   /opt/toolkit/scripts/backup.sh    >> /var/log/toolkit/backup.log    2>&1
# Every 6 hours — sync files
0 */6 * * * root   /opt/toolkit/scripts/sync.sh      >> /var/log/toolkit/sync.log      2>&1
EOF

chmod 644 /etc/cron.d/toolkit

# 6. Make sure cron is running
systemctl enable cron
systemctl start cron

echo ""
echo "✅ Toolkit installed!"
echo "   Scripts: /opt/toolkit/scripts/"
echo "   Config:  /etc/toolkit/config.sh  <-- EDIT THIS FILE"
echo "   Logs:    /var/log/toolkit/"
echo "   Cron:    /etc/cron.d/toolkit"
echo ""
echo "Next steps:"
echo "   1. sudo nano /etc/toolkit/config.sh   # Set your real paths"
echo "   2. sudo /opt/toolkit/scripts/backup.sh  # Test it manually"
echo "   3. sudo tail /var/log/toolkit/backup.log"