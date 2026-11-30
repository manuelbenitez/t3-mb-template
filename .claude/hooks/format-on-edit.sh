#!/usr/bin/env bash
# PostToolUse hook (Edit|Write): prettier --write and eslint --fix on the edited
# file, then feedback for Claude from that same eslint run
# (internal-docs/conventions/code-style.md):
#   - jsdoc/* errors left after the fix: {"decision":"block"} naming each one
#     (the first MAX_LISTED, each message capped at MAX_MESSAGE characters),
#     so the JSDoc is written in the same turn rather than at commit time;
#   - `//` comments the edit added: additionalContext asking to keep only a why.
#     A nudge, not a gate: a replace_all edit counts as one site, and `/* */`
#     comments are not counted;
#   - no readable eslint report (eslint missing, its config failing to load),
#     a file eslint could not parse, or a report jq could not read:
#     additionalContext saying the JSDoc check did not run.
# Silent otherwise. Never blocks on its own failure: the commit gate's eslint
# is the backstop. On a TERM or INT (the runner ending a timed-out hook) it
# stops prettier or eslint and their children before it exits, so no --fix
# lands after it has gone; a SIGKILL cannot be caught.
# One script, not two hooks: matching PostToolUse hooks run in parallel, and a
# second eslint pass would race this one's --fix write.
# Tests: scripts/hooks.test.d/60-format-on-edit.sh.
set -u
unset CDPATH
command -v jq >/dev/null || exit 0

# A tool runs in the background and is waited on: bash defers a trap until a
# foreground child exits, and the TERM has to stop the tool, not wait for it.
# The trap asks the job table, so a TERM right after the fork still finds it.
TMP=""
children() { # children <pid>; ps where there is no pgrep (a minimal container)
  pgrep -P "$1" 2>/dev/null || ps -A -o pid= -o ppid= 2>/dev/null | awk -v p="$1" '$2 == p { print $1 }'
}
tree() { # tree <pid>: the pid and its descendants
  local c
  printf '%s\n' "$1"
  for c in $(children "$1"); do tree "$c"; done
}
run() { # run <command...>: in the background, waited on; its exit code
  "$@" &
  wait "$!"
}
stop_tools() { # every running tool and its children
  local j
  # shellcheck disable=SC2046 # one pid per word
  for j in $(jobs -p); do kill -TERM $(tree "$j") 2>/dev/null; done
}
trap 'stop_tools; exit 143' TERM INT HUP
trap '[ -z "$TMP" ] || rm -rf "$TMP"' EXIT

INPUT=$(cat)
f=$(printf '%s' "$INPUT" | jq -r '.tool_input.file_path // .tool_response.filePath // empty' 2>/dev/null)
[ -n "$f" ] && [ -f "$f" ] || exit 0

PROJECT="${CLAUDE_PROJECT_DIR:-$(cd "$(dirname "$0")/../.." && pwd)}"
case "$f" in
  "$PROJECT"/*) ;;
  *) exit 0 ;;
esac
case "$f" in
  *node_modules/*|*/dist/*|*/.next/*|*/.turbo/*|*/.cache/*) exit 0 ;;
esac
cd "$PROJECT" || exit 0
rel="${f#"$PROJECT"/}"

case "$f" in
  *.ts|*.tsx|*.mts|*.cts|*.js|*.jsx|*.mjs|*.cjs|*.json|*.md|*.mdx|*.yaml|*.yml|*.css|*.scss|*.html)
    run pnpm exec prettier --write --log-level warn "$f" >/dev/null 2>&1 || true
    ;;
esac

# ESLint runs from the file's own package: each package owns its config.
case "$f" in
  *.ts|*.tsx|*.mts|*.cts|*.js|*.jsx|*.mjs|*.cjs) ;;
  *) exit 0 ;;
esac
pkg=$(printf '%s' "$rel" | grep -oE '^(apps|packages|tooling)/[^/]+')
[ -n "$pkg" ] && ls "$pkg"/eslint.config.* >/dev/null 2>&1 || exit 0

MAX_LISTED=20
MAX_MESSAGE=160
file_in_pkg="${rel#"$pkg"/}"
RERUN="pnpm -C $(printf '%q' "$pkg") exec eslint $(printf '%q' "$file_in_pkg")"
SKIPPED="so the JSDoc check did not run. Run: $RERUN"
# The report goes to a file: pnpm may print its own lines on stdout first.
lint() { cd "$pkg" && exec pnpm exec eslint --fix --no-warn-ignored --format json --output-file "$TMP/report.json" "$file_in_pkg"; }
# One line, capped; no regex, so a jq built without one still reads it.
JQ_LINE='def line: split("\n") | map(rtrimstr("\r") | select(length > 0)) | join(" ")
  | if length > $max then .[0:$max] + "…" else . end;'

UNRUN="" ALL=""
TMP=$(mktemp -d 2>/dev/null) || TMP=""
case "$TMP" in
  "") UNRUN="$rel: no temp directory for eslint's report (mktemp -d failed), $SKIPPED" ;;
  /*) ;;
  *) TMP="$PWD/$TMP" ;; # a relative TMPDIR, and eslint runs from the package
esac
if [ -n "$TMP" ]; then
  run lint >"$TMP/out" 2>&1
  if ! jq -e 'type == "array"' "$TMP/report.json" >/dev/null 2>&1; then
    # eslint's crash banner comes before its `Error: ...` line; pnpm prints its
    # own failure (ERR_PNPM_..., bracketed since pnpm 11) on stdout.
    why=$({ grep -m1 -E '^[[:space:]]*\[?([A-Za-z]*Error:|ERR_PNPM)' "$TMP/out" ||
      grep -m1 . "$TMP/out"; } | sed 's/^[[:space:]]*//' | cut -c1-"$MAX_MESSAGE")
    UNRUN="$rel: eslint could not run in $pkg${why:+ ($why)}, $SKIPPED"
  elif ! ALL=$(jq -r --argjson max "$MAX_MESSAGE" "$JQ_LINE"'
    .[0].messages[]?
    | select(.severity == 2 and ((.ruleId // "") | startswith("jsdoc/")))
    | "  \(.line):\(.column) \(.message | line) (\(.ruleId))"' "$TMP/report.json" 2>/dev/null); then
    ALL=""
    UNRUN="$rel: jq could not read eslint's report, $SKIPPED"
  else
    fatal=$(jq -r --argjson max "$MAX_MESSAGE" "$JQ_LINE"'
      first(.[0].messages[]? | select(.fatal == true)) | "\(.line):\(.column) \(.message | line)"' "$TMP/report.json" 2>/dev/null)
    [ -z "$fatal" ] || UNRUN="$rel: eslint could not parse the file ($fatal), $SKIPPED"
  fi
fi
JSDOC=$(printf '%s\n' "$ALL" | head -n "$MAX_LISTED")
TOTAL=$(printf '%s\n' "$ALL" | grep -c .)
[ "$TOTAL" -le "$MAX_LISTED" ] || JSDOC="$JSDOC"$'\n'"  … and $((TOTAL - MAX_LISTED)) more ($RERUN)"

# A line comment or a trailing one; `///`, a URL's `://` and tool directives
# (lint, types, test environment, coverage, JSX pragma) are not counted.
count_comments() {
  grep -E '(^|[[:space:]])//([^/]|$)' |
    grep -vcE '//[[:space:]]*(eslint-|@ts-|prettier-ignore|@vitest-environment|@jest-environment|@jsx|c8[[:space:]]|istanbul[[:space:]])' || true
}
NEW=$(printf '%s' "$INPUT" | jq -r '.tool_input.new_string // .tool_input.content // empty' 2>/dev/null | count_comments)
# A Write over an existing file is measured against what it replaced.
OLD=$(printf '%s' "$INPUT" | jq -r 'if .tool_name == "Write" then (.tool_response.originalFile // "") else (.tool_input.old_string // "") end' 2>/dev/null | count_comments)
ADDED=$((${NEW:-0} - ${OLD:-0}))

NOTE="$UNRUN"
if [ "$ADDED" -gt 0 ]; then
  NOTE="${NOTE:+$NOTE$'\n'}$rel: this edit adds $ADDED \`//\` comment(s). Keep one only for a why the code cannot say (an ordering, an outside constraint, a workaround); what the code does belongs in its names and its JSDoc (internal-docs/conventions/code-style.md)."
fi

if [ -n "$JSDOC" ]; then
  REASON="$rel: JSDoc missing or incomplete. Add it now (internal-docs/conventions/code-style.md):"$'\n'"$JSDOC"
  [ -z "$NOTE" ] || REASON="$REASON"$'\n'"$NOTE"
  jq -n --arg r "$REASON" '{decision: "block", reason: $r}'
elif [ -n "$NOTE" ]; then
  jq -n --arg c "$NOTE" '{hookSpecificOutput: {hookEventName: "PostToolUse", additionalContext: $c}}'
fi
exit 0
