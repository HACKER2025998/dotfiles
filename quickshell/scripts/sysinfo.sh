#!/usr/bin/env bash
# Static machine facts for the SUPER+I dashboard, one "key=value" per line.
# Lists (disks, displays) repeat the key. Nothing here leaves the machine.

r() { cat "$1" 2>/dev/null | head -1 | tr -d '\n'; }
kv() { printf '%s=%s\n' "$1" "$2"; }

. /etc/os-release 2>/dev/null
kv os "${PRETTY_NAME:-Linux}"
kv osid "${ID:-linux}"
kv user "$(id -un)"
kv host "$(cat /proc/sys/kernel/hostname)"
kv kernel "$(uname -r)"
kv arch "$(uname -m)"
kv shell "$(basename "${SHELL:-sh}")"
kv boot "$(uptime -s 2>/dev/null)"
command -v pacman >/dev/null && kv packages "$(pacman -Qq 2>/dev/null | wc -l)"
command -v flatpak >/dev/null && kv flatpaks "$(flatpak list --app 2>/dev/null | wc -l)"
kv wm "$(hyprctl version -j 2>/dev/null | sed -n 's/.*"tag": *"\([^"]*\)".*/Hyprland \1/p' | head -1)"
kv term "${TERMINAL:-kitty}"

# Machine
dmi=/sys/class/dmi/id
kv vendor "$(r $dmi/sys_vendor)"
kv product "$(r $dmi/product_name)"
kv family "$(r $dmi/product_version)"
kv board "$(r $dmi/board_name)"
kv bios "$(r $dmi/bios_version) ($(r $dmi/bios_date))"
case "$(r $dmi/chassis_type)" in
    8|9|10|14|31|32) kv chassis "Laptop" ;;
    3|4|5|6|7|13|35|36) kv chassis "Desktop" ;;
    *) kv chassis "PC" ;;
esac

# CPU
model="$(awk -F': ' '/^model name/{print $2; exit}' /proc/cpuinfo)"
kv cpu "$model"
kv cpuvendor "$(awk -F': ' '/^vendor_id/{print $2; exit}' /proc/cpuinfo)"
kv threads "$(nproc --all)"
kv cores "$(lscpu -p=core 2>/dev/null | grep -v '^#' | sort -u | wc -l)"
kv maxghz "$(awk '{printf "%.1f", $1/1e6}' /sys/devices/system/cpu/cpu0/cpufreq/cpuinfo_max_freq 2>/dev/null)"
kv cache "$(lscpu 2>/dev/null | awk -F: '/^L3 cache/{gsub(/^ +/,"",$2); print $2}')"
gen=""
if [[ $model =~ ([0-9]+)(th|st|nd|rd)\ Gen ]]; then gen="${BASH_REMATCH[1]}"
elif [[ $model =~ i[3579]-([0-9]{4,5}) ]]; then n="${BASH_REMATCH[1]}"; [[ ${#n} -eq 5 ]] && gen="${n:0:2}" || gen="${n:0:1}"
fi
if [[ -n $gen ]]; then
    case $gen in
        2) code="Sandy Bridge";; 3) code="Ivy Bridge";; 4) code="Haswell";; 5) code="Broadwell";;
        6) code="Skylake";; 7) code="Kaby Lake";; 8) code="Coffee Lake";; 9) code="Coffee Lake";;
        10) code="Comet / Ice Lake";; 11) code="Tiger Lake";; 12) code="Alder Lake";;
        13|14) code="Raptor Lake";; *) code="";;
    esac
    case $gen in 1) s=st;; 2) s=nd;; 3) s=rd;; *) s=th;; esac
    kv cpugen "${gen}${s} gen${code:+ · $code}"
elif [[ $model =~ Core\ Ultra\ [579]\ ([0-9])[0-9]{2} ]]; then
    case ${BASH_REMATCH[1]} in 1) kv cpugen "Series 1 · Meteor Lake";; 2) kv cpugen "Series 2 · Lunar / Arrow Lake";; *) kv cpugen "Core Ultra";; esac
elif [[ $model =~ Ryzen\ [3579]\ (PRO\ )?([0-9])[0-9]{3} ]]; then
    kv cpugen "Ryzen ${BASH_REMATCH[2]}000 series"
fi

# GPU
lspci 2>/dev/null | grep -iE 'vga|3d controller|display controller' | sed -E 's/^[^:]+:[^:]+: //; s/ \(rev [0-9a-f]+\)//' | while read -r g; do kv gpu "$g"; done

# Disks: device|model|size, then mounts: mount|size|used|fs
lsblk -dno NAME,MODEL,SIZE,TYPE 2>/dev/null | awk '$NF=="disk"{name=$1; size=$(NF-1); $1=""; $(NF)=""; $(NF-1)=""; gsub(/^ +| +$/,""); print "disk=" name "|" $0 "|" size}'
df -PB1 -x tmpfs -x devtmpfs -x efivarfs -x overlay -x squashfs 2>/dev/null | awk 'NR>1 && $1 ~ /^\/dev\//{print "mount=" $6 "|" $2 "|" $3 "|" $1}'

# Network: only the interface that carries the default route
dev="$(ip route show default 2>/dev/null | awk '{for(i=1;i<NF;i++) if($i=="dev"){print $(i+1); exit}}')"
if [[ -n $dev ]]; then
    kv iface "$dev"
    kv ip "$(ip -4 -o addr show dev "$dev" 2>/dev/null | awk '{print $4; exit}')"
    kv ip6 "$(ip -6 -o addr show dev "$dev" scope global 2>/dev/null | awk '{print $4; exit}')"
    kv gateway "$(ip route show default dev "$dev" 2>/dev/null | awk '{print $3; exit}')"
    kv mac "$(r /sys/class/net/$dev/address)"
    [[ -d /sys/class/net/$dev/wireless ]] && kv ssid "$(nmcli -t -f active,ssid dev wifi 2>/dev/null | awk -F: '$1=="yes"{print $2; exit}')"
fi
kv dns "$(awk '/^nameserver/{print $2; exit}' /etc/resolv.conf 2>/dev/null)"

# Battery
for b in /sys/class/power_supply/BAT*; do
    [[ -d $b ]] || continue
    full="$(r $b/energy_full)"; design="$(r $b/energy_full_design)"
    [[ -z $full ]] && { full="$(r $b/charge_full)"; design="$(r $b/charge_full_design)"; }
    health=""; [[ -n $full && -n $design && $design -gt 0 ]] && health=$(( full * 100 / design ))
    kv battery "$(r $b/capacity)|$(r $b/status)|$health|$(r $b/cycle_count)"
    break
done

# Displays: name|make model|width|height|hz|scale|mm wide|mm high
command -v jq >/dev/null && hyprctl monitors -j 2>/dev/null | jq -r '.[] | "display=\(.name)|\(.make) \(.model)|\(.width)|\(.height)|\(.refreshRate)|\(.scale)|\(.physicalWidth)|\(.physicalHeight)"'
true
