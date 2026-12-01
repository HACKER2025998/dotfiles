#!/bin/sh
# Lecture notes (SUPER+SHIFT+R, launcher entry "Lecture notes"): records a class, then the
# chosen AI writes Markdown notes. Pressing again cancels the setup or stops the recording.
app="$HOME/.config/quickshell/lecture"
qs -p "$app" ipc call lecture activate >/dev/null 2>&1 && exit 0
exec qs -p "$app" --no-duplicate --daemonize
