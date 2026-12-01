#!/usr/bin/env bash
# Restore last wallpaper at login (picker symlink, else fallback image).
cur="$HOME/Pictures/wallpapers/Downloaded/walls/current"
fallback="$HOME/.config/hypr/wallpaper_effects/.wallpaper_current"
img=$(readlink -f "$cur" 2>/dev/null)
[ -f "$img" ] || img="$fallback"
for i in $(seq 1 50); do awww query >/dev/null 2>&1 && break; sleep 0.1; done
awww img "$img" --transition-type none
