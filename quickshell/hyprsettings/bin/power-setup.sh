#!/bin/bash
# Installs the latto power tuning (run as root, e.g. through pkexec):
#   /etc/tlp.d/50-latto-power.conf, /etc/latto/power.conf (kept if present),
#   /usr/local/lib/latto/latto-powerd + latto-powerd.service
set -e
src=$(dirname "$(readlink -f "$0")")/power
install -Dm644 "$src/50-latto-power.conf" /etc/tlp.d/50-latto-power.conf
if [ -e /etc/latto/power.conf ]; then  # keep the user's values, add new keys
    grep -E '^[A-Z_]+=' "$src/power.conf" | while IFS== read -r k v; do
        grep -q "^$k=" /etc/latto/power.conf || echo "$k=$v" >> /etc/latto/power.conf
    done
else
    install -Dm644 "$src/power.conf" /etc/latto/power.conf
fi
install -Dm755 "$src/latto-powerd" /usr/local/lib/latto/latto-powerd
install -Dm644 "$src/latto-powerd.service" /etc/systemd/system/latto-powerd.service
systemctl daemon-reload
command -v tlp >/dev/null && tlp start >/dev/null
systemctl reenable latto-powerd.service >/dev/null 2>&1
systemctl kill -s KILL latto-powerd.service 2>/dev/null || true
systemctl restart latto-powerd.service
echo ok
