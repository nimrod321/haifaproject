#!/usr/bin/env bash
# haifa watchdog: probes /healthz; after MAX_FAILS consecutive failures dumps
# py-spy stacks and restarts the service. Runs every 30s via systemd timer.
set -u

HEALTH_URL=${HEALTH_URL:-http://127.0.0.1:5000/healthz}
STATE_DIR=${STATE_DIR:-/run/haifa-watchdog}
DUMP_DIR=${DUMP_DIR:-/var/log/haifa-watchdog}
MAX_FAILS=${MAX_FAILS:-3}
PYSPY=${PYSPY:-/opt/pyspy/bin/py-spy}
DRY_RUN=${DRY_RUN:-0}

mkdir -p "$STATE_DIR" "$DUMP_DIR"
FAILS_FILE="$STATE_DIR/fails"
[ -f "$FAILS_FILE" ] || echo 0 > "$FAILS_FILE"

# systemd Restart=always handles dead processes; don't fight deploys
systemctl is-active --quiet haifa || exit 0

if curl -fsS -m 10 "$HEALTH_URL" >/dev/null 2>&1; then
    echo 0 > "$FAILS_FILE"
    exit 0
fi

fails=$(cat "$FAILS_FILE" 2>/dev/null || echo 0)
fails=$((fails + 1))
echo "$fails" > "$FAILS_FILE"
logger -p user.warning -t haifa-watchdog "healthz failed (${fails}/${MAX_FAILS})"

if [ "$fails" -ge "$MAX_FAILS" ]; then
    pid=$(systemctl show -p MainPID --value haifa 2>/dev/null || echo 0)
    if [ "${pid:-0}" != "0" ] && [ -x "$PYSPY" ]; then
        ts=$(date -u +%Y%m%dT%H%M%SZ)
        timeout 30 "$PYSPY" dump --pid "$pid" > "$DUMP_DIR/dump-${ts}.txt" 2>&1
    fi
    if [ "$DRY_RUN" = "1" ]; then
        logger -p user.warning -t haifa-watchdog "DRY_RUN: would restart haifa"
    else
        logger -p user.warning -t haifa-watchdog "restarting haifa"
        systemctl restart haifa
    fi
    echo 0 > "$FAILS_FILE"
fi
exit 0
