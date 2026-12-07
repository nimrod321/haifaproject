#!/usr/bin/env python3
"""Hourly haifa backup: sqlite online backup -> verify -> hourly/, daily/ copies.
stdlib only. Runs as user ubuntu via systemd timer."""
import os, sys, sqlite3, shutil, tarfile, time
from datetime import datetime, timezone

DB = os.environ.get('HAIFA_DB', '/home/ubuntu/haifa_project/server/games.db')
STORAGE = os.environ.get('HAIFA_STORAGE', '/home/ubuntu/haifa_project/server/storage')
BACKUP_DIR = os.environ.get('HAIFA_BACKUP_DIR', '/home/ubuntu/haifa_backups')
HOURLY_KEEP_DAYS = int(os.environ.get('HOURLY_KEEP_DAYS', '14'))

HOURLY = os.path.join(BACKUP_DIR, 'hourly')
DAILY = os.path.join(BACKUP_DIR, 'daily')
os.makedirs(HOURLY, exist_ok=True)
os.makedirs(DAILY, exist_ok=True)

now = datetime.now(timezone.utc)
hourly_name = f'games-{now.strftime("%Y%m%dT%H%MZ")}.db'
daily_name = f'games-{now.strftime("%Y%m%d")}.db'
hourly_path = os.path.join(HOURLY, hourly_name)
tmp_path = hourly_path + '.tmp'

src = sqlite3.connect(f'file:{DB}?mode=ro', uri=True, timeout=60)
try:
    dst = sqlite3.connect(tmp_path)
    try:
        src.backup(dst)
        ok = dst.execute('PRAGMA integrity_check').fetchone()[0]
    finally:
        dst.close()
finally:
    src.close()

if ok != 'ok':
    corrupt = tmp_path + '.corrupt'
    os.replace(tmp_path, corrupt)
    print(f'integrity_check failed ({ok}); kept as {corrupt}', file=sys.stderr)
    sys.exit(1)

fd = os.open(tmp_path, os.O_RDWR)
os.fsync(fd)
os.close(fd)
os.replace(tmp_path, hourly_path)

daily_db = os.path.join(DAILY, daily_name)
if not os.path.exists(daily_db):
    shutil.copy2(hourly_path, daily_db)
    if os.path.isdir(STORAGE):
        tar_path = os.path.join(DAILY, f'storage-{now.strftime("%Y%m%d")}.tar.gz')
        with tarfile.open(tar_path, 'w:gz') as tf:
            tf.add(STORAGE, arcname='storage')

cutoff = time.time() - HOURLY_KEEP_DAYS * 86400
for name in os.listdir(HOURLY):
    p = os.path.join(HOURLY, name)
    if name.startswith('games-') and name.endswith('.db') and os.path.getmtime(p) < cutoff:
        os.remove(p)

print(f'backup ok: {hourly_path} ({os.path.getsize(hourly_path)} bytes, integrity ok)')
