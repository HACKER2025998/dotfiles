#!/usr/bin/env bash
# Screen recording toggle (SUPER + ALT + S, or the record button on the latto bar).
# First run: pick what to record with slurp, click a screen = whole screen,
# drag = a region, Esc = cancel. Second run: stop and save.
# Before that, a centered panel asks for the sound: PC, mic, both or none.
# Video in ~/Videos/Recordings (mp4, 60 fps). Recording a screen
# keeps everything shown on it, so switching workspaces stays in the video.
. "$HOME/.config/quickshell/i18n/lang.sh"

dir="$(xdg-user-dir VIDEOS 2>/dev/null || echo "$HOME/Videos")/Recordings"
pidf="${XDG_RUNTIME_DIR:-/tmp}/screenrecord.pid"

if [ -s "$pidf" ] && kill -0 "$(cat "$pidf")" 2>/dev/null; then
	kill -INT "$(cat "$pidf")" # gpu-screen-recorder finishes the file on SIGINT
	exit 0
fi

# Not recording: first ask which sound to record, in the centered Quickshell panel
# (quickshell/RecordPanel.qml), which runs this script again with --audio <choice>.
if [ "$1" != "--audio" ]; then
	qs -p "$HOME/.config/quickshell" ipc call record open 2>/dev/null && exit 0
	set -- --audio "$(cat "$HOME/.cache/screenrecord-audio" 2>/dev/null || echo system)" # panel unavailable
fi
case "$2" in
mic) audio=(-a default_input) ;;
both) audio=(-a "default_output|default_input") ;;
none) audio=() ;;
*) audio=(-a default_output) ;;
esac

if ! command -v gpu-screen-recorder >/dev/null; then
	notify-send -u critical "$(t "Screen recording" "Enregistrement d'écran")" "$(t "gpu-screen-recorder is not installed" "gpu-screen-recorder n'est pas installé")"
	exit 1
fi

# "%o %x %y %w %h": output under the selection, then the selected box.
sel=$(slurp -o -d -b '#00000055' -c '#ffffffcc' -s '#ffffff10' -f '%o %x %y %w %h') || exit 0
read -r out x y w h <<<"$sel"
[ -n "$w" ] && [ "$w" -gt 1 ] && [ "$h" -gt 1 ] || exit 0

# Same box as a whole monitor? Record that monitor, otherwise the region.
full=$(hyprctl monitors -j | jq -r --arg o "$out" --argjson x "$x" --argjson y "$y" --argjson w "$w" --argjson h "$h" \
	'.[] | select(.name == $o) | (if .transform % 2 == 1 then [.height, .width] else [.width, .height] end) as $s
	 | select(.x == $x and .y == $y and (($s[0] / .scale) | floor) == $w and (($s[1] / .scale) | floor) == $h) | .name')
if [ -n "$full" ]; then
	target=(-w "$full")
else
	target=(-w region -region "${w}x${h}+${x}+${y}")
fi

mkdir -p "$dir"
file="$dir/Enregistrement_$(date +%Y-%m-%d_%H-%M-%S).mp4"
gpu-screen-recorder "${target[@]}" -f 60 "${audio[@]}" -c mp4 -o "$file" 2>"${XDG_RUNTIME_DIR:-/tmp}/screenrecord.log" &
echo $! >"$pidf"
wait $!
rm -f "$pidf"

if [ -s "$file" ]; then
	act=$(notify-send -a "$(t "Screen recording" "Enregistrement d'écran")" -i video-x-generic -A open="$(t Open Ouvrir)" -A folder="$(t Folder Dossier)" \
		"$(t "Video saved" "Vidéo enregistrée")" "$(basename "$file")")
	case "$act" in
	open) xdg-open "$file" ;;
	folder) xdg-open "$dir" ;;
	esac
else
	notify-send -u critical "$(t "Screen recording" "Enregistrement d'écran")" "$(t "Failed:" "Échec :") $(tail -n 3 "${XDG_RUNTIME_DIR:-/tmp}/screenrecord.log")"
fi
