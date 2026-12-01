#!/bin/sh
# Opens Settings (HyprSettingsLatto), or brings the running window to the current workspace.
# Optional argument: the page to show (wifi, bluetooth, sound, battery, sleep, bar, keybinds…).
app="$HOME/.config/quickshell/hyprsettings"
win='class:^hyprsettings-latto$'
page="${1:-}"

if qs -p "$app" ipc call settings show >/dev/null 2>&1; then
    [ -n "$page" ] && qs -p "$app" ipc call settings open "$page" >/dev/null 2>&1
    ws=$(hyprctl activeworkspace -j | jq -r .id)
    hyprctl dispatch "hl.dsp.window.move({ workspace = $ws, window = \"$win\" })" >/dev/null
    hyprctl dispatch "hl.dsp.focus({ window = \"$win\" })" >/dev/null
    exit 0
fi

mkdir -p "$HOME/.config/hyprsettings-latto" "$HOME/.config/latto"
HYPRSETTINGS_PAGE="$page" exec qs -p "$app" --no-duplicate --daemonize
