#!/usr/bin/env bash
# Only run on the disposable target VM. Always restore Nginx on exit.
set -euo pipefail
[[ ${EUID} -eq 0 ]] || { echo 'Run with sudo on the lab VM'; exit 1; }
restore() { systemctl start nginx; systemctl reset-failed ansible-lab-healthcheck.service; }
trap restore EXIT
systemctl stop nginx
if systemctl start ansible-lab-healthcheck.service; then
  echo 'FAIL: monitoring missed Nginx outage' >&2
  exit 1
fi
echo 'PASS: systemd healthcheck detected outage'
journalctl -u ansible-lab-healthcheck.service -n 15 --no-pager
restore
systemctl start ansible-lab-healthcheck.service
echo 'PASS: service restored and healthcheck passed'
