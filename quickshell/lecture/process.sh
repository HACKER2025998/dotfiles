#!/usr/bin/env bash
# Lecture notes: recorded class -> Markdown notes.
#
#   process.sh <job dir>
#
# The job dir (~/.cache/lecture-notes/<id>/) holds audio.ogg and job.json
# ({"agent", "name", "outdir"}), written by shell.qml when the recording stops.
# Steps: Whisper (whisper.cpp, local) turns the audio into text, the chosen agent
# (Claude Code, Gemini CLI or Codex CLI) turns the text into notes, the notes are
# saved as <outdir>/<name>.md, then the audio and the text are deleted.
# On failure everything is kept and the notification offers "Retry" (same command).
set -u

job="$(readlink -f "${1:?usage: process.sh <job dir>}")"
# The job dir gets deleted at the end: refuse anything outside the cache.
case "$job" in "$HOME/.cache/lecture-notes/"?*) ;; *) echo "not a lecture-notes job: $job" >&2; exit 2 ;; esac
here="$(dirname "$(readlink -f "$0")")"
models="${WHISPER_MODELS:-$HOME/.local/share/whisper}"
app="Lecture notes"
icon="audio-input-microphone"

notify() { notify-send -a "$app" -i "$icon" "$@"; }

fail() {
    echo "$(date '+%F %T') $1" >> "$job/error.log"
    local choice
    choice="$(timeout 3600 notify-send -a "$app" -i dialog-error -u critical \
        -A "retry=Retry" -A "folder=Show the recording" \
        "Notes failed" "$1 The recording is kept, nothing is lost.")"
    case "$choice" in
        retry) exec setsid -f "$0" "$job" ;;
        folder) xdg-open "$job" ;;
    esac
    exit 1
}

[ -f "$job/audio.ogg" ] && [ -f "$job/job.json" ] || { notify "Notes failed" "Nothing to process in $job."; exit 1; }
agent="$(jq -r '.agent' "$job/job.json")"
name="$(jq -r '.name' "$job/job.json")"
outdir="$(jq -r '.outdir' "$job/job.json")"
case "$agent" in claude) who="Claude" ;; gemini) who="Gemini" ;; codex) who="Codex" ;; *) who="$agent" ;; esac

notify "Work in progress" "$who is writing your notes from the recording. You will be notified when it is done."

# 1. Speech to text. The turbo model is used when present (better, slower), else small;
# the small one is downloaded on first use. VAD skips the silences (and Whisper's
# made-up sentences in them).
model=""
for m in "${WHISPER_MODEL:-}" "$models/ggml-large-v3-turbo-q5_0.bin" "$models/ggml-small.bin"; do
    [ -n "$m" ] && [ -s "$m" ] && { model="$m"; break; }
done
hf="https://huggingface.co"
if [ -z "$model" ]; then
    mkdir -p "$models"
    model="$models/ggml-small.bin"
    curl -fsSL --http1.1 --retry 3 -C - -o "$model.part" "$hf/ggerganov/whisper.cpp/resolve/main/ggml-small.bin" &&
        mv "$model.part" "$model" || fail "Could not download the Whisper model (no internet?)."
fi
vad="$models/ggml-silero-v5.1.2.bin"
[ -s "$vad" ] || curl -fsSL --http1.1 --retry 3 -o "$vad" "$hf/ggml-org/whisper-vad/resolve/main/ggml-silero-v5.1.2.bin" || rm -f "$vad"
command -v whisper-cli >/dev/null || fail "whisper-cli is missing: install the whisper-cpp package."

if [ ! -s "$job/transcript.txt" ]; then
    ffmpeg -hide_banner -loglevel error -y -i "$job/audio.ogg" -ar 16000 -ac 1 -c:a pcm_s16le "$job/audio.wav" ||
        fail "Could not read the recording."
    threads=$(( $(nproc) > 8 ? 8 : $(nproc) ))
    vadargs=()
    [ -s "$vad" ] && vadargs=(--vad --vad-model "$vad")
    # --max-context 0: no carried-over text, which is what sends Whisper into loops
    # repeating one made-up line over noise.
    nice -n 10 whisper-cli -m "$model" "${vadargs[@]}" -f "$job/audio.wav" -l auto -t "$threads" \
        --max-context 0 --suppress-nst -otxt -of "$job/transcript" -np > "$job/whisper.log" 2>&1 ||
        fail "The transcription failed (see whisper.log)."
    rm -f "$job/audio.wav"
    # Drop lines repeated back to back (what is left of such loops).
    awk 'NF && $0 != prev { print } { prev = $0 }' "$job/transcript.txt" > "$job/transcript.tmp" &&
        mv "$job/transcript.tmp" "$job/transcript.txt"
fi
words=$(wc -w < "$job/transcript.txt")
if [ "$words" -lt 3 ]; then
    rm -rf "$job"
    notify "No speech heard" "The recording was silent, so no notes were written."
    exit 0
fi

# 2. Text to notes (run from the job dir: the agents see nothing else).
cd "$job" || fail "Cannot enter $job."
"$here/agents.sh" notes "$agent" "$name" < "$job/transcript.txt" > "$job/notes.md" 2> "$job/agent.log" ||
    fail "$who could not write the notes (see agent.log). Is it still signed in?"
# Drop a code fence wrapped around the whole answer, if the agent added one.
sed -i -e '1{/^```/d}' -e '${/^```$/d}' "$job/notes.md"
[ "$(wc -w < "$job/notes.md")" -ge 5 ] || fail "$who returned empty notes."

# 3. Save, never over an existing file.
mkdir -p "$outdir" || fail "Cannot create $outdir."
safe="$(printf '%s' "$name" | tr '/\n\r' '-  ' | sed 's/^[ .]*//; s/ *$//')"
[ -n "$safe" ] || safe="Class $(date '+%F %Hh%M')"
dest="$outdir/$safe.md"
n=2
while [ -e "$dest" ]; do dest="$outdir/$safe ($n).md"; n=$((n + 1)); done
mv "$job/notes.md" "$dest" || fail "Cannot write $dest."

# Only the .md stays: audio, transcript and logs go.
rm -rf "$job"

shown="${dest/#$HOME/\~}"
choice="$(timeout 3600 notify-send -a "$app" -i "$icon" -A "open=Open" -A "folder=Show in folder" \
    "Work finished" "Your file is available: $shown")"
case "$choice" in
    open) xdg-open "$dest" ;;
    folder) xdg-open "$outdir" ;;
esac
exit 0
