#!/usr/bin/env bash
# Shows Claude Code and Codex sessions live on the latto bar: the island in the
# middle ("project · Thinking · 16s") and the agent chip on the left.
#
#   ./setup-agents.sh            set up Claude Code and Codex (whichever is installed)
#   ./setup-agents.sh --remove   take the hooks out again
#
# Claude Code: hook scripts go to ~/.claude/hooks and are registered in
# ~/.claude/settings.json; your other settings and hooks are kept.
# Codex: builds latto-agent (needs Go), adds a `notify` line to
# ~/.codex/config.toml and writes ~/.codex/hooks.json. Open Codex, run /hooks
# and trust the Latto commands once.
# Every file is backed up next to itself (*.bak.<time>) before it is changed.

set -euo pipefail
LATTO="$HOME/.config/quickshell/latto"
ISLAND="$LATTO/latto-island"
HOOKS="$HOME/.claude/hooks"
SETTINGS="$HOME/.claude/settings.json"
CODEX="${CODEX_HOME:-$HOME/.codex}"
stamp=$(date +%s)

say() { printf '  %s\n' "$*"; }
need() { command -v "$1" >/dev/null 2>&1 || { say "missing: $1"; exit 1; }; }
need jq
[ -f "$LATTO/shell.qml" ] || { say "latto is not installed; run ./install.sh first"; exit 1; }

DROP='if .hooks then .hooks |= (with_entries(.value |= (map(.hooks |= map(select((.command // "") | test("latto-(notify|activity)\\.sh") | not))) | map(select(.hooks | length > 0)))) | with_entries(select(.value | length > 0))) | if (.hooks | length) == 0 then del(.hooks) else . end else . end'

if [ "${1:-}" = --remove ]; then
  if [ -f "$SETTINGS" ]; then
    cp "$SETTINGS" "$SETTINGS.bak.$stamp"
    jq "$DROP" "$SETTINGS" > "$SETTINGS.tmp" && mv "$SETTINGS.tmp" "$SETTINGS"
    say "Claude Code: latto hooks removed"
  fi
  if [ -f "$CODEX/config.toml" ]; then
    cp "$CODEX/config.toml" "$CODEX/config.toml.bak.$stamp"
    sed -i '/latto-agent/d; /^# Add at the top level of ~\/.codex\/config.toml/d' "$CODEX/config.toml"
    rm -f "$CODEX/hooks.json"
    say "Codex: latto notify line and hooks removed"
  fi
  exit 0
fi

# --- Claude Code --------------------------------------------------------------
if command -v claude >/dev/null 2>&1 || [ -d "$HOME/.claude" ]; then
  mkdir -p "$HOOKS"
  cp "$ISLAND/integrations/claude-code/latto-activity.sh" "$ISLAND/integrations/claude-code/latto-notify.sh" "$HOOKS/"
  chmod +x "$HOOKS"/latto-*.sh
  # The installed bar runs from ~/.config/quickshell/latto: point the hooks at it.
  printf 'LATTO_DIR=%q\nLATTO_SHELL=%q\n' "$LATTO" "$LATTO" > "$HOOKS/latto.env"
  [ -f "$SETTINGS" ] || echo '{}' > "$SETTINGS"
  cp "$SETTINGS" "$SETTINGS.bak.$stamp"
  jq --arg dir "$HOOKS" "$DROP"' |
    def hook($event; $script; $arg; $async):
      .hooks[$event] = ((.hooks[$event] // []) + [{hooks: [
        {type: "command", command: "\($dir)/\($script) \($arg) 2>/dev/null || true", timeout: 10}
        + (if $async then {async: true} else {} end)]}]);
    hook("Notification"; "latto-notify.sh"; "notification"; false)
    | hook("Stop"; "latto-notify.sh"; "stop"; false)
    | hook("UserPromptSubmit"; "latto-activity.sh"; "prompt"; true)
    | hook("PreToolUse"; "latto-activity.sh"; "tool"; true)
    | hook("PostToolUse"; "latto-activity.sh"; "tool-done"; true)
    | hook("Notification"; "latto-activity.sh"; "input"; true)
    | hook("Stop"; "latto-activity.sh"; "stop"; true)
    | hook("SessionEnd"; "latto-activity.sh"; "end"; true)' "$SETTINGS" > "$SETTINGS.tmp"
  mv "$SETTINGS.tmp" "$SETTINGS"
  say "Claude Code: hooks added (running sessions pick them up after /hooks or a restart)"
else
  say "Claude Code not found, skipped"
fi

# --- Codex --------------------------------------------------------------------
if command -v codex >/dev/null 2>&1; then
  need go
  "$ISLAND/integrations/agents/build.sh"
  mkdir -p "$CODEX"
  touch "$CODEX/config.toml"
  if grep -q '^notify' "$CODEX/config.toml"; then
    say "Codex: config.toml already has a notify command; add latto's by hand:"
    LATTO_DIR="$ISLAND" "$ISLAND/bin/latto-agent" configure codex | sed 's/^/    /'
  else
    cp "$CODEX/config.toml" "$CODEX/config.toml.bak.$stamp"
    { LATTO_DIR="$ISLAND" "$ISLAND/bin/latto-agent" configure codex; echo; cat "$CODEX/config.toml.bak.$stamp"; } > "$CODEX/config.toml"
  fi
  [ -f "$CODEX/hooks.json" ] && cp "$CODEX/hooks.json" "$CODEX/hooks.json.bak.$stamp"
  LATTO_DIR="$ISLAND" "$ISLAND/bin/latto-agent" configure codex-hooks > "$CODEX/hooks.json"
  say "Codex: notify and hooks added. Open Codex, run /hooks and trust the Latto commands."
else
  say "Codex not found, skipped"
fi
