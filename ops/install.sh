#!/usr/bin/env bash
# Idempotent installer for haifa ops: py-spy, watchdog timer, backup timer.
# Run on the server as: sudo bash ops/install.sh  (from repo root)
set -euo pipefail

if [ ! -x /opt/pyspy/bin/py-spy ]; then
    python3 -m venv /opt/pyspy
    /opt/pyspy/bin/pip install -q py-spy==0.4.0
fi

chmod +x ops/haifa-watchdog.sh
install -m 644 ops/haifa-watchdog.service ops/haifa-watchdog.timer \
    ops/haifa-backup.service ops/haifa-backup.timer /etc/systemd/system/

mkdir -p /home/ubuntu/haifa_backups
chown ubuntu:ubuntu /home/ubuntu/haifa_backups

install -D -m 644 ops/apt-daily-upgrade-haifa.conf /etc/systemd/system/apt-daily-upgrade.timer.d/haifa.conf
install -D -m 644 ops/journald-haifa.conf /etc/systemd/journald.conf.d/haifa.conf
systemctl restart systemd-journald

systemctl daemon-reload
systemctl enable --now haifa-watchdog.timer haifa-backup.timer
systemctl restart apt-daily-upgrade.timer
