# Sourced by our shell scripts: t "English" "Français" prints the text in the UI language
# (LANG from ~/.config/locale.conf, else $LANG; English unless it starts with fr).
_latto_lang() {
    local l=""
    [ -f "${XDG_CONFIG_HOME:-$HOME/.config}/locale.conf" ] && l=$(sed -n 's/^[[:space:]]*LANG[[:space:]]*=[[:space:]]*"\{0,1\}\([^"[:space:]]*\).*/\1/p' "${XDG_CONFIG_HOME:-$HOME/.config}/locale.conf" | head -1)
    case "${l:-${LANG:-}}" in fr*|FR*) echo fr ;; *) echo en ;; esac
}
UI_LANG=$(_latto_lang)
t() { if [ "$UI_LANG" = fr ]; then printf '%s' "$2"; else printf '%s' "$1"; fi; }
