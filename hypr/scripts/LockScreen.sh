#!/usr/bin/env bash
# Lock the screen with hyprlock, showing the current wallpaper behind it.
# hyprlock reads ~/.cache/hyprlock-wallpaper.png; it is refreshed from the
# wallpaper awww is displaying whenever that wallpaper changes (GIFs use their
# first frame, since hyprlock cannot animate).

pidof hyprlock >/dev/null && exit 0

out="$HOME/.cache/hyprlock-wallpaper.png"
stamp="$out.source"
wall=$(awww query 2>/dev/null | sed -n 's/.*image: //p' | head -n1)

if [ -f "$wall" ] && { [ ! -f "$out" ] || [ "$(cat "$stamp" 2>/dev/null)" != "$wall" ] || [ "$wall" -nt "$out" ]; }; then
    magick "${wall}[0]" -resize '1920x1080^' -gravity center -extent 1920x1080 "$out.tmp.png" 2>/dev/null \
        && mv "$out.tmp.png" "$out" && printf '%s\n' "$wall" > "$stamp"
fi

exec hyprlock -q
