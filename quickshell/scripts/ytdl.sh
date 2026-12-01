#!/bin/sh
# Opens the yt-dlp window (SUPER+Y, launcher entry "yt-dlp"), or brings the running one
# to the current workspace.
app="$HOME/.config/quickshell/ytdl"
win='class:^yt-dlp-gui$'

if qs -p "$app" ipc call ytdl show >/dev/null 2>&1; then
    ws=$(hyprctl activeworkspace -j | jq -r .id)
    hyprctl dispatch "hl.dsp.window.move({ workspace = $ws, window = \"$win\" })" >/dev/null
    hyprctl dispatch "hl.dsp.focus({ window = \"$win\" })" >/dev/null
    exit 0
fi

mkdir -p "$HOME/Music"
exec qs -p "$app" --no-duplicate --daemonize
