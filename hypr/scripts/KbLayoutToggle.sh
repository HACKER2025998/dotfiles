#!/usr/bin/env bash
# Toggle every keyboard to the next layout in kb_layout (fr <-> us) and show which one is active.
. "$HOME/.config/quickshell/i18n/lang.sh"
hyprctl switchxkblayout all next >/dev/null
sleep 0.1
keymap=$(hyprctl devices -j | jq -r '[.keyboards[] | select(.main)][0].active_keymap // .keyboards[0].active_keymap')
case "$keymap" in
    French*) label="FR — AZERTY" ;;
    English*) label="EN — QWERTY" ;;
    *) label="$keymap" ;;
esac
notify-send -u low -t 1500 -h string:x-canonical-private-synchronous:kblayout "$(t Keyboard Clavier)" "$label"
