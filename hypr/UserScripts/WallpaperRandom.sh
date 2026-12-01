#!/usr/bin/env bash
# /* ---- 💫 https://github.com/Fadilix 💫 ---- */  ##
# Script for Random Wallpaper ( CTRL ALT W)

wallDIR="$HOME/Pictures/Wallpapers"
themeCmd="$HOME/.config/themes/theme"

focused_monitor=$(hyprctl monitors | awk '/^Monitor/{name=$2} /focused: yes/{print name}')

mapfile -d '' PICS < <(find "$wallDIR" -type f \( -iname "*.jpg" -o -iname "*.jpeg" -o -iname "*.png" -o -iname "*.webp" -o -iname "*.gif" \) ! -name "tn_*" -print0)
[ ${#PICS[@]} -gt 0 ] || exit 1
RANDOMPICS=${PICS[$RANDOM % ${#PICS[@]}]}

# Transition config
FPS=240
TYPE="random"
DURATION=1
BEZIER=".43,1.19,1,.4"
SWWW_PARAMS="--transition-fps $FPS --transition-type $TYPE --transition-duration $DURATION --transition-bezier $BEZIER"

# Ensure daemon is available, then always apply the selected wallpaper.
awww query >/dev/null 2>&1 || (awww-daemon --format xrgb >/dev/null 2>&1 & sleep 0.2)
awww img -o $focused_monitor "${RANDOMPICS}" $SWWW_PARAMS

ln -sf "${RANDOMPICS}" "$HOME/Pictures/wallpapers/Downloaded/walls/current" 2>/dev/null

# Same color step as the wallpaper picker: pywal colors, then the Wallpaper theme follows them.
python3 -c "import pywal, sys; c = pywal.colors.get(pywal.image.get(sys.argv[1])); pywal.export.every(c)" "${RANDOMPICS}" &&
  [ "$("$themeCmd" current)" = wallpaper ] && "$themeCmd" refresh >/dev/null
