#!/usr/bin/env bash
# set-look.sh icons|cursor|scheme|font VALUE [SIZE]
# Icons go to GTK (gsettings), Qt (qt6ct, qt5ct) and KDE apps (kdeglobals); the cursor to
# gsettings, Hyprland (live) and hypr/lua/environment.lua (next login).
set -u
what="$1"; val="$2"; size="${3:-24}"
case "$what" in
icons)
    gsettings set org.gnome.desktop.interface icon-theme "$val"
    for f in "$HOME/.config/qt6ct/qt6ct.conf" "$HOME/.config/qt5ct/qt5ct.conf"; do
        [ -f "$f" ] && sed -i "s|^icon_theme=.*|icon_theme=$val|" "$f"
    done
    if command -v kwriteconfig6 >/dev/null; then kwriteconfig6 --file kdeglobals --group Icons --key Theme "$val"
    elif [ -f "$HOME/.config/kdeglobals" ]; then
        grep -q '^\[Icons\]' "$HOME/.config/kdeglobals" || printf '\n[Icons]\nTheme=%s\n' "$val" >> "$HOME/.config/kdeglobals"
        sed -i "/^\[Icons\]/,/^\[/ s|^Theme=.*|Theme=$val|" "$HOME/.config/kdeglobals"
    fi
    [ -f "$HOME/.config/gtk-3.0/settings.ini" ] && sed -i "s|^gtk-icon-theme-name=.*|gtk-icon-theme-name=$val|" "$HOME/.config/gtk-3.0/settings.ini"
    ;;
cursor)
    gsettings set org.gnome.desktop.interface cursor-theme "$val"
    gsettings set org.gnome.desktop.interface cursor-size "$size"
    hyprctl setcursor "$val" "$size" >/dev/null
    env="$HOME/.config/hypr/lua/environment.lua"
    sed -i -E "s|(\{ \"(XCURSOR|HYPRCURSOR)_THEME\", \")[^\"]*\"|\1$val\"|; s|(\{ \"(XCURSOR|HYPRCURSOR)_SIZE\", \")[^\"]*\"|\1$size\"|" "$env"
    [ -f "$HOME/.config/gtk-3.0/settings.ini" ] && sed -i "s|^gtk-cursor-theme-name=.*|gtk-cursor-theme-name=$val|; s|^gtk-cursor-theme-size=.*|gtk-cursor-theme-size=$size|" "$HOME/.config/gtk-3.0/settings.ini"
    [ -f "$HOME/.icons/default/index.theme" ] && sed -i "s|^Inherits=.*|Inherits=$val|" "$HOME/.icons/default/index.theme"
    ;;
scheme)
    gsettings set org.gnome.desktop.interface color-scheme "$val"
    [ "$val" = prefer-dark ] && t=1 || t=0
    [ -f "$HOME/.config/gtk-3.0/settings.ini" ] && sed -i "s|^gtk-application-prefer-dark-theme=.*|gtk-application-prefer-dark-theme=$t|" "$HOME/.config/gtk-3.0/settings.ini"
    ;;
font)
    gsettings set org.gnome.desktop.interface font-name "$val"
    ;;
esac
