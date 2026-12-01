#!/usr/bin/env bash
# set-language.sh en|fr [system]
# Makes the locale available (generates it, asks for the password once if needed), writes
# LANG to ~/.config/locale.conf (read at login by /etc/profile.d/locale.sh and live by our
# Quickshell windows), and passes it to the running session so apps started from now on
# use it. With "system", also sets it for the login screen and other users (localectl).
# Exit codes: 0 ok, 3 the locale could not be made available (NixOS: i18n.supportedLocales).
set -u
case "${1:-}" in
    fr) loc=fr_FR.UTF-8 lang_list=fr:en ;;
    en) loc=en_US.UTF-8 lang_list=en ;;
    *) echo "usage: set-language.sh en|fr [system]" >&2; exit 2 ;;
esac
short=${loc%%.*}

have_locale() { locale -a 2>/dev/null | grep -qiE "^${short}\.utf-?8$"; }

if ! have_locale; then
    if [ -f /etc/NIXOS ]; then
        echo "NixOS: add \"$loc/UTF-8\" to i18n.supportedLocales in configuration.nix" >&2
        exit 3
    fi
    pkexec sh -c '
        loc="$1"
        if [ -f /etc/locale.gen ]; then
            grep -q "^#\{0,1\} *$loc UTF-8" /etc/locale.gen || echo "$loc UTF-8" >> /etc/locale.gen
            sed -i "s/^# *\($loc UTF-8\)/\1/" /etc/locale.gen
            locale-gen
        elif command -v dnf >/dev/null; then
            dnf install -y "glibc-langpack-${loc%%_*}"
        elif command -v localedef >/dev/null; then
            localedef -i "${loc%%.*}" -f UTF-8 "$loc"
        fi' sh "$loc" >/dev/null 2>&1
    have_locale || exit 3
fi

conf="${XDG_CONFIG_HOME:-$HOME/.config}/locale.conf"
tmp=$(mktemp)
[ -f "$conf" ] && grep -vE '^[[:space:]]*(LANG|LANGUAGE)=' "$conf" > "$tmp"
{ echo "LANG=$loc"; echo "LANGUAGE=$lang_list"; cat "$tmp"; } > "$conf"
rm -f "$tmp"

# Apps launched from now on (by Hyprland, systemd or D-Bus) get the new language.
hyprctl eval "hl.env(\"LANG\", \"$loc\")" >/dev/null 2>&1
hyprctl eval "hl.env(\"LANGUAGE\", \"$lang_list\")" >/dev/null 2>&1
systemctl --user set-environment "LANG=$loc" "LANGUAGE=$lang_list" 2>/dev/null
dbus-update-activation-environment "LANG=$loc" "LANGUAGE=$lang_list" 2>/dev/null

if [ "${2:-}" = system ]; then
    localectl set-locale "LANG=$loc" || exit 4
fi
exit 0
