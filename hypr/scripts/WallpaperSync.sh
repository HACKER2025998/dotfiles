#!/usr/bin/env bash
# Usage: WallpaperSync.sh OUTPUT
# Puts the current wallpaper on a screen that was just plugged in or switched back on
# (projection): awww shows nothing, or an old picture, on it otherwise.
# Called by lua/startup.lua on monitor.added.
output=${1:?usage: WallpaperSync.sh OUTPUT}
shows_output() { awww query 2>/dev/null | grep -q "^: $output: "; }

for _ in $(seq 50); do shows_output && break; sleep 0.1; done
shows_output || exit 0
sleep 0.5 # let the daemon finish restoring its own cache first

# The picker and the random wallpaper keep this link up to date.
img=$(readlink -f "$HOME/Pictures/wallpapers/Downloaded/walls/current" 2>/dev/null)
[ -f "$img" ] || img=$(awww query | sed -n 's/.*image: //p' | head -n1)
[ -f "$img" ] || exit 0
exec awww img -o "$output" "$img" --transition-type none
