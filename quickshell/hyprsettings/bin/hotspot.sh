#!/usr/bin/env bash
# hotspot.sh config | status | start | stop | setup | qr
# Name and password live in ~/.config/hyprsettings-latto/hotspot.json (mode 600). `start` takes
# new ones from the environment (HS_SSID, HS_PASS: not visible in ps) and saves them there.
#
# Shares this computer's internet over a Wi-Fi access point (DHCP + NAT for the clients).
#  - Wi-Fi client not connected (internet by cable or nothing): NetworkManager runs the AP on the
#    Wi-Fi card itself ("Latto Hotspot" connection, ipv4 shared).
#  - Wi-Fi client connected: the AP runs on a second, virtual interface (ap0) of the same card,
#    so the Wi-Fi connection stays up. The card allows 1 client + 1 AP on ONE channel, so the AP
#    takes the client's channel. NetworkManager can't drive ap0 (wpa_supplicant turns it back into
#    a client), so latto-hotspot@<user>.service (root: /usr/local/lib/latto/hotspot-ap, hostapd +
#    dnsmasq) does. `setup` installs it once, with hostapd and a polkit rule letting this user
#    start/stop that unit without a password.
# Exit codes for start: 0 ok, 3 setup needed, 4 activation failed (message on stdout).
set -u
CON="Latto Hotspot"
AP=ap0
HELPER=/usr/local/lib/latto/hotspot-ap
UNIT="latto-hotspot@$(id -un).service"
RUN=/run/latto-hotspot
CONF="${XDG_CONFIG_HOME:-$HOME/.config}/hyprsettings-latto/hotspot.json"

save_conf() {
    mkdir -p "$(dirname "$CONF")"
    ( umask 077; jq -n --arg s "$1" --arg p "$2" '{ssid: $s, password: $p}' > "$CONF.tmp" ) && mv "$CONF.tmp" "$CONF"
}
load_conf() {
    if [ ! -s "$CONF" ]; then
        save_conf "Latto-$(od -An -N2 -tx1 /dev/urandom | tr -d ' \n')" \
            "$(tr -dc 'a-km-zA-HJ-NP-Z2-9' < /dev/urandom | head -c 12)"
    fi
    SSID=$(jq -r '.ssid // ""' "$CONF"); PASS=$(jq -r '.password // ""' "$CONF")
}

wifi_dev() { nmcli -t -f DEVICE,TYPE device 2>/dev/null | awk -F: -v ap="$AP" '$2=="wifi" && $1!=ap {print $1; exit}'; }
wifi_connected() { [ "$(nmcli -g GENERAL.STATE device show "$1" 2>/dev/null | cut -d' ' -f1)" = 100 ] && \
    [ "$(nmcli -g GENERAL.CONNECTION device show "$1" 2>/dev/null)" != "$CON" ]; }
active_dev() {
    systemctl -q is-active "$UNIT" && { echo "$AP"; return; }
    nmcli -t -f NAME,DEVICE connection show --active 2>/dev/null | awk -F: -v c="$CON" '$1==c {print $2; exit}'
}

case "${1:-}" in
config)
    load_conf
    printf 'ssid=%s\npass=%s\n' "$SSID" "$PASS"
    ;;
status)
    WIF=$(wifi_dev)
    DEV=$(active_dev)
    echo "installed=$([ -x "$HELPER" ] && [ -f /etc/systemd/system/latto-hotspot@.service ] && command -v hostapd >/dev/null && cmp -s "$HELPER" "$(dirname "$0")/hotspot-ap" && echo 1 || echo 0)"
    echo "wifi=$WIF"
    wifi_connected "$WIF" && echo "wificonn=$(nmcli -g GENERAL.CONNECTION device show "$WIF")"
    [ -n "$WIF" ] && echo "freq=$(iw dev "$WIF" link 2>/dev/null | awk '/freq:/{print int($2); exit}')"
    # Where the internet comes from: the device of the default route.
    up=$(ip -4 route get 1.1.1.1 2>/dev/null | sed -n 's/.* dev \([^ ]*\).*/\1/p' | head -1)
    if [ -n "$up" ]; then
        echo "uplink=$up|$(nmcli -g GENERAL.TYPE device show "$up" 2>/dev/null)|$(nmcli -g GENERAL.CONNECTION device show "$up" 2>/dev/null)"
    fi
    if [ -n "$DEV" ]; then
        echo "active=$DEV"
        if [ "$DEV" = "$AP" ]; then
            load_conf; echo "ssid=$SSID"
            echo "band=$(cut -d' ' -f1 "$RUN/band" 2>/dev/null)"
            echo "ip=$(ip -4 -o addr show dev "$AP" | awk '{print $4; exit}')"
        else
            echo "ssid=$(nmcli -g 802-11-wireless.ssid connection show "$CON" 2>/dev/null)"
            echo "band=$(nmcli -g 802-11-wireless.band connection show "$CON" 2>/dev/null)"
            echo "ip=$(nmcli -g IP4.ADDRESS device show "$DEV" 2>/dev/null | head -1)"
        fi
        iw dev "$DEV" station dump 2>/dev/null | awk '
            function out() { if (mac) printf "client=%s|%s|%s\n", mac, sig, t }
            /^Station/ { out(); mac=$2; sig=""; t="" }
            /^[ \t]*signal:/ { sig=$2 }
            /connected time:/ { t=$3 }
            END { out() }' | while IFS= read -r line; do
                mac=${line#client=}; mac=${mac%%|*}
                # IP and name from the DHCP leases (ours, or NetworkManager's if readable), else ARP.
                lease=$(cat "$RUN/leases" /var/lib/NetworkManager/dnsmasq-"$DEV".leases 2>/dev/null | \
                    awk -v m="$mac" 'tolower($2)==tolower(m) {print $3 "|" ($4 == "*" ? "" : $4); exit}')
                [ -n "$lease" ] || lease="$(ip -4 neigh show dev "$DEV" 2>/dev/null | awk -v m="$mac" 'tolower($3)==tolower(m) {print $1; exit}')|"
                echo "$line|$lease"
            done
    fi
    ;;
start)
    if [ -n "${HS_SSID:-}" ]; then SSID=$HS_SSID PASS=${HS_PASS:-}; else load_conf; fi
    [ -n "$SSID" ] && [ ${#PASS} -ge 8 ] || { echo "Name empty or password shorter than 8 characters."; exit 4; }
    WIF=$(wifi_dev)
    [ -n "$WIF" ] || { echo "No Wi-Fi card found."; exit 4; }
    nmcli radio wifi on >/dev/null 2>&1
    nmcli connection down id "$CON" >/dev/null 2>&1
    nmcli connection delete id "$CON" >/dev/null 2>&1
    systemctl -q is-active "$UNIT" && systemctl stop "$UNIT"
    save_conf "$SSID" "$PASS"
    if wifi_connected "$WIF"; then
        # Next to the Wi-Fi connection: root helper (hostapd + dnsmasq on ap0).
        # (also when the installed helper is older than bin/hotspot-ap: setup reinstalls it)
        { [ -x "$HELPER" ] && [ -f /etc/systemd/system/latto-hotspot@.service ] && command -v hostapd >/dev/null \
            && cmp -s "$HELPER" "$(dirname "$0")/hotspot-ap"; } || exit 3
        if ! systemctl start "$UNIT" 2>/dev/null; then
            cat "$RUN/error" 2>/dev/null || echo "The hotspot service failed (journalctl -u $UNIT)."
            exit 4
        fi
        echo "ok $AP"; exit 0
    fi
    # Wi-Fi card free (internet by cable or none): NetworkManager runs the AP on it.
    if ! err=$(nmcli connection add type wifi con-name "$CON" ifname "$WIF" ssid "$SSID" autoconnect no \
            802-11-wireless.mode ap 802-11-wireless.band bg ipv4.method shared ipv6.method ignore \
            wifi-sec.key-mgmt wpa-psk wifi-sec.proto rsn wifi-sec.pairwise ccmp wifi-sec.group ccmp 2>&1 >/dev/null); then
        echo "$err"; exit 4
    fi
    if ! err=$(printf '802-11-wireless-security.psk:%s\n' "$PASS" | \
            timeout 40 nmcli --wait 30 connection up id "$CON" passwd-file /dev/stdin 2>&1); then
        nmcli connection delete id "$CON" >/dev/null 2>&1
        echo "$err" | grep -v '^Hint' | tail -2
        exit 4
    fi
    echo "ok $WIF"
    ;;
stop)
    nmcli connection down id "$CON" >/dev/null 2>&1
    nmcli connection delete id "$CON" >/dev/null 2>&1
    systemctl -q is-active "$UNIT" && systemctl stop "$UNIT"
    exit 0
    ;;
qr)
    # Wi-Fi QR code (phones join by scanning it), written as SVG; prints the file path.
    load_conf
    esc() { printf '%s' "$1" | sed 's/[\\;,:"]/\\&/g'; }
    out="${XDG_RUNTIME_DIR:-/tmp}/latto-hotspot-qr.svg"
    qrencode -t SVG -m 1 -o "$out" --foreground=000000 --background=FFFFFF \
        "WIFI:T:WPA;S:$(esc "$SSID");P:$(esc "$PASS");;" && echo "$out"
    ;;
setup)
    # One password prompt: hostapd, the root helper, its unit, NM/polkit/firewalld config.
    src=$(cd "$(dirname "$0")" && pwd)/hotspot-ap
    pkexec sh -c '
        set -e
        if ! command -v hostapd >/dev/null; then
            if command -v pacman >/dev/null; then pacman -S --needed --noconfirm hostapd
            elif command -v dnf >/dev/null; then dnf install -y hostapd
            elif command -v apt-get >/dev/null; then apt-get install -y hostapd
            else echo "install hostapd (NixOS: environment.systemPackages)" >&2; exit 5; fi >/dev/null
        fi
        install -Dm755 "$1" /usr/local/lib/latto/hotspot-ap
        # first try of this feature (ap0 driven by NetworkManager: refused on Intel cards)
        systemctl stop latto-hotspot-ap.service 2>/dev/null || true
        rm -f /etc/systemd/system/latto-hotspot-ap.service
        printf "%s\n" "[Unit]" \
            "Description=Latto Wi-Fi hotspot next to the Wi-Fi connection (hostapd + dnsmasq on ap0), for %i" \
            "After=NetworkManager.service firewalld.service" "" "[Service]" "Type=oneshot" "RemainAfterExit=yes" \
            "ExecStart=/usr/local/lib/latto/hotspot-ap start %i" "ExecStop=/usr/local/lib/latto/hotspot-ap stop" \
            > /etc/systemd/system/latto-hotspot@.service
        printf "%s\n" "# ap0 = Latto hotspot interface, driven by hostapd (/usr/local/lib/latto/hotspot-ap), not NM." \
            "[device-latto-hotspot]" "match-device=interface-name:ap0" "managed=0" \
            > /etc/NetworkManager/conf.d/latto-hotspot.conf
        printf "%s\n" "// Lets a local, active wheel user start/stop their own Latto hotspot without a password." \
            "polkit.addRule(function (action, subject) {" \
            "    if (action.id == \"org.freedesktop.systemd1.manage-units\" &&" \
            "        action.lookup(\"unit\") == \"latto-hotspot@\" + subject.user + \".service\" &&" \
            "        subject.isInGroup(\"wheel\") && subject.local && subject.active) {" \
            "        var verb = action.lookup(\"verb\");" \
            "        if (verb == \"start\" || verb == \"stop\" || verb == \"restart\") return polkit.Result.YES;" \
            "    }" "});" > /etc/polkit-1/rules.d/50-latto-hotspot.rules
        if systemctl -q is-active firewalld; then
            # NAT + forwarding out of the hotspot zone (nm-shared): permanent policy, then reload
            # (Docker re-adds its own rules on a firewalld reload).
            P="firewall-cmd -q --permanent"
            $P --new-policy=latto-hotspot 2>/dev/null || true   # NAME_CONFLICT if it exists
            $P --policy=latto-hotspot --add-ingress-zone=nm-shared 2>/dev/null || true
            $P --policy=latto-hotspot --add-egress-zone=ANY 2>/dev/null || true
            $P --policy=latto-hotspot --set-target=ACCEPT
            $P --policy=latto-hotspot --add-masquerade 2>/dev/null || true
            firewall-cmd -q --reload
        fi
        nmcli general reload conf 2>/dev/null || true
        systemctl daemon-reload' sh "$src"
    ;;
*) echo "usage: hotspot.sh config|status|start|stop|setup|qr" >&2; exit 2 ;;
esac
