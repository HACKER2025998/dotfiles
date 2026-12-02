#!/bin/bash
# Desktop side of the power profiles (started by startup.lua, one instance).
# Power-saver: blur and shadows off, screen dimmed, a notification.
# Options (Settings → Energy): ~/.config/hyprsettings-latto/powermode.conf
#   SAVER_EFFECTS=1  turn blur and shadows off      SAVER_DIM=20  dim the screen by N %
# Leaving it: the previous look and brightness come back (brightness only if
# the user did not change it meanwhile).
# Profile changes come from tlp-pd over D-Bus; latto-powerd does the system part.

. "$HOME/.config/quickshell/i18n/lang.sh"
cache=${XDG_RUNTIME_DIR:-/tmp}/latto-powermode
mkdir -p "$cache"
exec 9>"$cache/lock"; flock -n 9 || exit 0

opt() { hyprctl getoption "$1" -j 2>/dev/null | jq -r 'if has("int") then .int else .bool end' | sed 's/true/1/;s/false/0/'; }
lua_bool() { [ "$1" = 1 ] && echo true || echo false; }

enter_saver() {
    [ -e "$cache/active" ] && return
    local SAVER_EFFECTS=1 SAVER_DIM=20
    # shellcheck disable=SC1091
    [ -r "$HOME/.config/hyprsettings-latto/powermode.conf" ] && . "$HOME/.config/hyprsettings-latto/powermode.conf"
    if [ "$SAVER_EFFECTS" = 1 ]; then
        printf '%s %s\n' "$(opt decoration:blur:enabled)" "$(opt decoration:shadow:enabled)" > "$cache/visual"
        hyprctl eval 'hl.config({ decoration = { blur = { enabled = false }, shadow = { enabled = false } } })' >/dev/null
    fi
    local cur max new
    cur=$(brightnessctl -q g); max=$(brightnessctl -q m)
    new=$(( cur * (100 - SAVER_DIM) / 100 )); [ "$new" -lt $(( max / 100 + 1 )) ] && new=$(( max / 100 + 1 ))
    if [ "$new" -lt "$cur" ]; then
        brightnessctl -q s "$new"; echo "$cur $new" > "$cache/bright"
    fi
    touch "$cache/active"
    local why=""
    sleep 2  # latto-powerd writes state.json after its own debounce
    if jq -e '.auto' /run/latto-power/state.json >/dev/null 2>&1; then
        why=$(t " (low battery)" " (batterie faible)")
    fi
    notify-send -a "Power" -i battery-caution "$(t "Low Power Mode" "Mode économie d'énergie")$why" \
        "$(t "Efficiency cores only, effects off, screen dimmed." "Cœurs basse consommation seulement, effets coupés, écran atténué.")"
}

leave_saver() {
    [ -e "$cache/active" ] || return
    local blur shadow before set
    read -r blur shadow < "$cache/visual" 2>/dev/null &&
    hyprctl eval "hl.config({ decoration = { blur = { enabled = $(lua_bool "${blur:-1}") }, shadow = { enabled = $(lua_bool "${shadow:-1}") } } })" >/dev/null
    if read -r before set < "$cache/bright" 2>/dev/null && [ "$(brightnessctl -q g)" = "$set" ]; then
        brightnessctl -q s "$before"
    fi
    rm -f "$cache/active" "$cache/visual" "$cache/bright"
}

apply() {
    case "$(busctl get-property org.freedesktop.UPower.PowerProfiles /org/freedesktop/UPower/PowerProfiles org.freedesktop.UPower.PowerProfiles ActiveProfile 2>/dev/null | sed -n 's/^s "\(.*\)"$/\1/p')" in
        power-saver) enter_saver ;;
        "") ;;
        *) leave_saver ;;
    esac
}

apply
gdbus monitor --system --dest org.freedesktop.UPower.PowerProfiles \
        --object-path /org/freedesktop/UPower/PowerProfiles 2>/dev/null |
while read -r line; do
    case "$line" in *ActiveProfile*) apply ;; esac
done
