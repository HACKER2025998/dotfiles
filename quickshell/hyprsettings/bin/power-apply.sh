#!/bin/bash
# Root side of Settings → Energy (run through pkexec):
#   power-apply.sh KEY=VALUE...   writes /etc/latto/power.conf and restarts latto-powerd
# Installs the power tuning first (power-setup.sh) if latto-powerd is missing.
set -e
conf=/etc/latto/power.conf
here=$(dirname "$(readlink -f "$0")")
[ -x /usr/local/lib/latto/latto-powerd ] || "$here/power-setup.sh" >/dev/null
declare -A range=([AUTO_SAVER_PCT]="0 50" [ECORES_ON_SAVER]="0 1" [SAV_PL1_W]="4 28"
    [SAV_PL2_W]="6 51" [BAL_BAT_PL1_W]="6 28" [BAL_BAT_PL2_W]="8 51" [SAV_GPU_MHZ]="300 1500")
for kv in "$@"; do
    k=${kv%%=*}; v=${kv#*=}
    [ -n "${range[$k]:-}" ] || { echo "unknown setting: $k" >&2; exit 2; }
    read -r lo hi <<< "${range[$k]}"
    [[ $v =~ ^[0-9]+$ ]] && [ "$v" -ge "$lo" ] && [ "$v" -le "$hi" ] || { echo "$k: $v out of range $lo-$hi" >&2; exit 2; }
    if grep -q "^$k=" "$conf"; then sed -i "s/^$k=.*/$k=$v/" "$conf"; else echo "$k=$v" >> "$conf"; fi
done
systemctl restart latto-powerd.service
