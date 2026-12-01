#!/usr/bin/env bash
# Same steps as the wallpaper panel (quickshell/shell.qml applyWallpaper): awww, pywal
# colors, the "wallpaper" theme refresh, and the blurred copy.
set -u
p="$1"
[ -f "$p" ] || exit 1
walls="$HOME/Pictures/wallpapers/Downloaded/walls"
mkdir -p "$walls"
ln -sf "$p" "$walls/current"
awww query >/dev/null 2>&1 || { setsid -f awww-daemon --format xrgb >/dev/null 2>&1; sleep 0.5; }
awww img "$p" --transition-type any --transition-duration 2
python3 -c 'import sys, pywal; img = pywal.image.get(sys.argv[1]); pywal.export.every(pywal.colors.get(img))' "$p" >/dev/null 2>&1
T="$HOME/.config/themes/theme"
[ "$("$T" current 2>/dev/null)" = wallpaper ] && "$T" refresh >/dev/null 2>&1
src="$p"; case "$p" in *.gif) src="$p[0]" ;; esac
command -v convert >/dev/null && convert "$src" -resize 1920x -blur 0x8 -quality 85 "$walls/.current-blurred.jpg" 2>/dev/null
true
