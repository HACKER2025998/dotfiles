#!/usr/bin/env bash
# Lecture notes: the AI agents (Claude Code, Gemini CLI, Codex CLI).
#
#   agents.sh status              one line per agent: "<id> ok|signedout|missing"
#   agents.sh login <id>          sign-in command for that agent (runs in a terminal)
#   agents.sh notes <id> <title>  transcript on stdin -> course, summary and quiz sheets
#                                 (Markdown, split by <<<FILE x>>> lines) on stdout
#
# Launched from Hyprland the PATH is short: add where npm/nvm and ~/.local put the CLIs.
for d in "$HOME/.local/bin" "$HOME"/.nvm/versions/node/*/bin "$HOME/.npm-global/bin" "$HOME/.bun/bin"; do
    [ -d "$d" ] && PATH="$d:$PATH"
done
export PATH

state() {
    command -v "$1" >/dev/null 2>&1 || { echo missing; return; }
    case "$1" in
        claude) claude auth status 2>/dev/null | jq -e '.loggedIn == true' >/dev/null ;;
        gemini) [ -n "${GEMINI_API_KEY:-}" ] || jq -e '.refresh_token' "$HOME/.gemini/oauth_creds.json" >/dev/null 2>&1 ;;
        codex)  codex login status >/dev/null 2>&1 ;;
    esac && echo ok || echo signedout
}

prompt() {
    cat <<P
You are an excellent teacher's assistant who prepares study material for a student.
Standard input holds the automatic speech-to-text transcript of a class (the teacher,
maybe questions from students). It has recognition errors and no punctuation guarantees.
Fix obvious recognition errors from context.

Write THREE Markdown documents, all in the SAME LANGUAGE as the class. Put each one
after a line that holds exactly its marker, with nothing else on that line:
<<<FILE course>>>
<<<FILE summary>>>
<<<FILE quiz>>>
Output only these three markers and documents: no preamble, no code fence around them.

1. course: the full course sheet ("fiche de cours"), the main document.
- Start with "# $1", then a line with today's date ($(date +%F)).
- "## Overview": what the class is about and how its parts connect (4 to 8 sentences).
- "## Prerequisites": the concepts a student must already know to follow, each explained
  briefly but clearly.
- Then one "##" section per topic, in the order taught. For each: the teacher's
  explanations rewritten clearly and COMPLETELY, then your own deeper explanation so a
  student who missed the class understands (intuition, why it works, how it links to the
  rest), definitions in **bold**, worked examples, formulas (LaTeX between \$...\$),
  steps as lists, tables and comparisons when useful, common mistakes.
- Add the important concepts the teacher did not cover but that are needed to really
  master the subject, inside blockquotes starting with "> **Complement:**" (translated
  into the class language), so the student knows what comes from you.
- "## Glossary": every key term with a one-line definition.
- "## Key points to remember": what the teacher stressed, exam hints, warnings.
- "## To do": homework, deadlines, readings, announcements (omit if none).
- "## Questions": things that stayed unclear in the class (omit if none).
- "## To go further": topics or resources to study next.

2. summary: a one-page revision sheet ("fiche résumé") to read the night before the exam:
- "# $1 - Summary" (translated), then short bullet points per topic, the essential
  definitions, formulas and a few memory aids. No long paragraphs.

3. quiz: a self-test sheet ("fiche quiz"):
- "# $1 - Quiz" (translated).
- "## Multiple choice": 10 questions, options A to D, one correct answer each.
- "## True or false": 5 statements.
- "## Short answer": 5 questions that check understanding, not memory only.
- "## Exercise": 1 or 2 practical problems if the subject allows it (omit otherwise).
- "## Answers": at the end, every answer with a one or two sentence explanation.
Cover the whole class, from easy to hard.

Never contradict the class. Facts that are not in the transcript are allowed only as
clearly marked complements in the course sheet and in the quiz about them.
P
}

case "${1:-}" in
    status)
        for a in claude gemini codex; do echo "$a $(state "$a")"; done ;;
    login)
        case "${2:-}" in
            claude) claude auth login ;;
            codex)  codex login ;;
            gemini) echo "Sign in with Google in the browser, then type /quit."; gemini ;;
        esac ;;
    notes)
        p="$(prompt "${3:-Class notes}")"
        case "${2:-}" in
            claude) claude -p "$p" --output-format text --tools "" --no-session-persistence ;;
            gemini) gemini -p "$p" -o text --skip-trust ;;
            codex)
                out="$(mktemp)"
                codex exec --skip-git-repo-check --ephemeral -s read-only --color never -o "$out" "$p" >/dev/null &&
                    cat "$out"
                rc=$?; rm -f "$out"; exit $rc ;;
            *) echo "unknown agent: ${2:-}" >&2; exit 2 ;;
        esac ;;
    *) echo "usage: $0 status | login <agent> | notes <agent> <title>" >&2; exit 2 ;;
esac
