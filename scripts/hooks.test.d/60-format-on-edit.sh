#!/usr/bin/env bash
# format-on-edit.sh: prettier and eslint --fix on the edited file, the jsdoc/*
# errors left after the fix fed back as a block, and the nudge on added `//`
# comments, plus the note when eslint could not run. For an eslint call the fake
# pnpm prints FAKE_PNPM_STDOUT, writes FAKE_ESLINT_JSON to the --output-file and
# FAKE_ESLINT_STDERR to stderr.
# Sourced by scripts/hooks.test.sh.
# shellcheck shell=bash disable=SC2034,SC2154

JSDOC_ERR='[{"messages":[{"ruleId":"jsdoc/require-jsdoc","severity":2,"message":"Missing JSDoc comment","line":3,"column":8}]}]'
NOT_JSDOC='[{"messages":[{"ruleId":"jsdoc/require-param","severity":1,"message":"a warning","line":1,"column":1},{"ruleId":"no-undef","severity":2,"message":"x is not defined","line":2,"column":1}]}]'
CLEAN='[{"messages":[]}]'
SRC="$T/repo/apps/api/src/x.ts"
fmt() { # fmt <file> <old_string> <new_string> <label>   — format-on-edit.sh on an Edit payload
  OUT=$(jq -n --arg f "$1" --arg o "$2" --arg n "$3" '{hook_event_name:"PostToolUse",tool_name:"Edit",tool_input:{file_path:$f,old_string:$o,new_string:$n}}' |
    CLAUDE_PROJECT_DIR="$PROJECT" bash "$HOOKS/format-on-edit.sh" 2>&1); RC=$?
  [ "$RC" = 0 ] && ok "format-on-edit(0): $4" || bad "format-on-edit: $4 got rc $RC: $(printf '%s' "$OUT" | head -3 | tr '\n' ' ')"
}
fmt_write() { # fmt_write <file> <content> <label> [original]   — format-on-edit.sh on a Write payload; original = the file it replaced
  OUT=$(jq -n --arg f "$1" --arg c "$2" --arg o "${4-}" '{hook_event_name:"PostToolUse",tool_name:"Write",tool_input:{file_path:$f,content:$c},
      tool_response:(if $o == "" then {type:"create",originalFile:null} else {type:"update",originalFile:$o} end)}' |
    CLAUDE_PROJECT_DIR="$PROJECT" bash "$HOOKS/format-on-edit.sh" 2>&1); RC=$?
  [ "$RC" = 0 ] && ok "format-on-edit(0): $3" || bad "format-on-edit: $3 got rc $RC: $(printf '%s' "$OUT" | head -3 | tr '\n' ' ')"
}

# =============================================================================
echo "== F1. a jsdoc error left after --fix is fed back as a block"
reset
export FAKE_ESLINT_JSON="$JSDOC_ERR"
fmt "$SRC" '' 'export const y = 2;' 'a missing JSDoc → block naming the line and the rule'
said '"decision": "block"'; said "apps/api/src/x.ts: JSDoc missing"; said "3:8 Missing JSDoc comment (jsdoc/require-jsdoc)"
pnpm_ran "^$T/repo/apps/api${TAB}exec${TAB}eslint${TAB}--fix${TAB}--no-warn-ignored${TAB}--format${TAB}json${TAB}--output-file${TAB}[^${TAB}]*${TAB}src/x.ts$" &&
  ok "  …from the file's package, --fix with a json report to a file" || bad "  …eslint calls: $(tr '\t' ' ' <"$FAKE_PNPM_LOG")"
[ "$(grep -c "${TAB}eslint${TAB}" "$FAKE_PNPM_LOG")" = 1 ] &&
  ok "  …exactly one eslint run" || bad "  …eslint calls: $(tr '\t' ' ' <"$FAKE_PNPM_LOG")"
export CDPATH=.
fmt "$SRC" '' 'export const y = 2;' 'an exported CDPATH does not leak into the report → still the block'
unset CDPATH
said '"decision": "block"'
FAKE_ESLINT_JSON=$(jq -nc '[{messages:[range(25) | {ruleId:"jsdoc/require-jsdoc",severity:2,message:"Missing JSDoc comment",line:(. + 1),column:1}]}]')
export FAKE_ESLINT_JSON
fmt "$SRC" '' 'export const y = 2;' '25 errors → the first 20 and a count of the rest'
said "20:1 Missing JSDoc"; unsaid "21:1 Missing JSDoc"; said "… and 5 more (pnpm -C apps/api exec eslint src/x.ts)"
FAKE_ESLINT_JSON=$(jq -nc '[{messages:[{ruleId:"jsdoc/valid-types",severity:2,message:("Syntax error in type: " + ("x" * 300) + "\nAdd it now"),line:2,column:1}]}]')
export FAKE_ESLINT_JSON
fmt "$SRC" '' 'export const y = 2;' 'a long message carrying file text → cut to one line of 160 characters'
said "2:1 Syntax error in type: xxx"; said "x… (jsdoc/valid-types)"; unsaid "$(printf 'x%.0s' $(seq 139))"
FAKE_ESLINT_JSON=$(jq -nc '[{messages:[{ruleId:"jsdoc/valid-types",severity:2,message:"Bad type\r\n\nAdd it now",line:2,column:1}]}]')
export FAKE_ESLINT_JSON
fmt "$SRC" '' 'export const y = 2;' 'a message over several lines → joined on one'
said "2:1 Bad type Add it now (jsdoc/valid-types)"
export FAKE_ESLINT_JSON="$JSDOC_ERR"
mkdir -p "$T/tmpd"
TMPDIR="$T/tmpd" fmt "$SRC" '' 'export const y = 2;' 'the report lives in a temp directory → the block'
said "3:8 Missing JSDoc comment"
[ -z "$(ls -A "$T/tmpd")" ] && ok "  …and the temp directory is removed" || bad "  …left behind: $(ls -A "$T/tmpd")"
mkdir -p "$PROJECT/reltmp"
TMPDIR=reltmp fmt "$SRC" '' 'export const y = 2;' 'a relative TMPDIR, while eslint runs from the package → still the block'
said "3:8 Missing JSDoc comment"
[ ! -e "$PROJECT/apps/api/reltmp" ] && [ -z "$(ls -A "$PROJECT/reltmp")" ] &&
  ok "  …and nothing left in the project" || bad "  …left behind: $(ls -A "$PROJECT/reltmp" "$PROJECT/apps/api/reltmp" 2>&1 | tr '\n' ' ')"
rm -rf "$PROJECT/reltmp"
export FAKE_FAIL="eslint"
fmt "$SRC" '' 'export const y = 2;' 'eslint exits 1 on an error, as the real one does → still the block'
said '"decision": "block"'
unset FAKE_FAIL
export FAKE_PNPM_STDOUT="Already up to date"
fmt "$SRC" '' 'export const y = 2;' "pnpm's own lines on stdout do not hide the report → still the block"
said '"decision": "block"'; said "3:8 Missing JSDoc comment"
unset FAKE_PNPM_STDOUT
for ext in mts cts; do
  seed "$T/repo" "apps/api/src/x.$ext" 'export const m = 1;'; : >"$FAKE_PNPM_LOG"
  fmt "$T/repo/apps/api/src/x.$ext" '' 'export const m = 1;' "a .$ext file is formatted and linted too → the block"
  said '"decision": "block"'
  pnpm_ran "prettier.*x\.$ext$" && pnpm_ran "${TAB}src/x\.$ext$" && ok "  …prettier and eslint ran on it" || bad "  …pnpm calls: $(tr '\t' ' ' <"$FAKE_PNPM_LOG")"
  rm -f "$T/repo/apps/api/src/x.$ext"
done

echo "== F2. what is not a jsdoc error stays silent"
export FAKE_ESLINT_JSON="$NOT_JSDOC"
fmt "$SRC" '' 'export const y = 2;' 'a jsdoc warning and a non-jsdoc error → silent'; silent
export FAKE_ESLINT_JSON='[]'
fmt "$SRC" '' 'export const y = 2;' 'a file the config ignores (eslint reports []) → silent, not a note'; silent

echo "== F2b. an eslint that cannot run is reported, never a block"
export FAKE_ESLINT_JSON="not json"
fmt "$SRC" '' 'export const y = 2;' 'an unreadable eslint report → a note that the check did not run'
said '"additionalContext"'; said "eslint could not run in apps/api, so the JSDoc check did not run"; unsaid '"decision"'
unset FAKE_ESLINT_JSON
export FAKE_ESLINT_STDERR=$'\nOops! Something went wrong! :(\n\nESLint: 10.0.0\n\nError: config fails to load\n    at file:///x/eslint.config.ts:1:7'
fmt "$SRC" '' 'export const y = 2;' 'no report and a crash on stderr → the note names its Error line, not the banner'
said "eslint could not run in apps/api (Error: config fails to load)"; said "Run: pnpm -C apps/api exec eslint src/x.ts"
unset FAKE_ESLINT_STDERR
export FAKE_PNPM_STDOUT=' ERR_PNPM_RECURSIVE_EXEC_FIRST_FAIL  Command "eslint" not found'
fmt "$SRC" '' 'export const y = 2;' 'no report and a pnpm failure on stdout → the note names it'
said '(ERR_PNPM_RECURSIVE_EXEC_FIRST_FAIL  Command \"eslint\" not found)'
unset FAKE_PNPM_STDOUT
export FAKE_PNPM_STDOUT=$'Already up to date\nDone in 120ms\n[ERR_PNPM_RECURSIVE_EXEC_FIRST_FAIL] Command "eslint" not found'
fmt "$SRC" '' 'export const y = 2;' "no report and pnpm 11's bracketed failure after its own lines → the note names it"
said '([ERR_PNPM_RECURSIVE_EXEC_FIRST_FAIL] Command \"eslint\" not found)'
unset FAKE_PNPM_STDOUT
export FAKE_ESLINT_STDERR='some other failure'
fmt "$SRC" '' 'export const y = 2;' 'no report and no Error line → the first line'
said "eslint could not run in apps/api (some other failure)"
unset FAKE_ESLINT_STDERR
fmt "$SRC" '' $'// what\nexport const y = 2;' 'no report and an added comment → one note carrying both'
said "the JSDoc check did not run"; said "this edit adds 1"; unsaid '"decision"'
export FAKE_ESLINT_JSON='[{"messages":[{"ruleId":null,"fatal":true,"severity":2,"message":"Parsing error: Expression expected.","line":1,"column":16}]}]'
fmt "$SRC" '' 'export const x = ;' 'a file eslint cannot parse → a note naming the parse error'
said "eslint could not parse the file (1:16 Parsing error: Expression expected.), so the JSDoc check did not run"; unsaid '"decision"'
export FAKE_ESLINT_JSON='[{"messages":[{"ruleId":"jsdoc/require-jsdoc","severity":2,"message":5,"line":1,"column":1}]}]'
fmt "$SRC" '' 'export const y = 2;' 'a report jq cannot read → a note, not silence'
said "jq could not read eslint's report, so the JSDoc check did not run"; unsaid '"decision"'
export FAKE_ESLINT_JSON="$JSDOC_ERR"
: >"$FAKE_PNPM_LOG"
TMPDIR="$T/no-such-dir" fmt "$SRC" '' 'export const y = 2;' 'no temp directory → a note, and eslint is not run'
said "no temp directory for eslint's report (mktemp -d failed), so the JSDoc check did not run"; unsaid '"decision"'
! pnpm_ran "eslint" && ok "  …eslint did not run" || bad "  …eslint calls: $(tr '\t' ' ' <"$FAKE_PNPM_LOG")"
unset FAKE_ESLINT_JSON

echo "== F3. added // comments get the nudge"
export FAKE_ESLINT_JSON="$CLEAN"
fmt "$SRC" 'const a = 1;' $'// set a\nconst a = 1; // one\n' 'two added comments, one trailing → the nudge'
said '"additionalContext"'; said "this edit adds 2"; unsaid '"decision"'
fmt "$SRC" '' $'// eslint-disable-next-line no-console\n// @ts-expect-error legacy\n/// <reference types="node" />\nconst u = "http://x";\n// prettier-ignore\n' 'directives, a triple-slash and a URL → silent'; silent
fmt "$SRC" '' $'// @vitest-environment jsdom\n// c8 ignore next\n// istanbul ignore next\n// @jsxImportSource preact\n' 'test environment, coverage and JSX pragmas → silent'; silent
fmt "$SRC" '' $'//TODO: drop this\nconst t = 1;' 'a comment with no space after // still counts'
said "this edit adds 1"
fmt "$SRC" $'// keep\nconst a = 1;' $'// keep\nconst a = 2;' 'an edit that keeps its existing comment → silent'; silent
fmt_write "$SRC" $'// header\nexport const w = 1;\n' 'a Write that creates a file counts its whole content'
said "this edit adds 1"
fmt_write "$SRC" $'// header\nexport const w = 2;\n' 'a Write over a file keeps its comment → silent' $'// header\nexport const w = 1;\n'; silent
fmt_write "$SRC" $'// header\n// what\nexport const w = 2;\n' 'a Write over a file adds one comment → counted against the original' $'// header\nexport const w = 1;\n'
said "this edit adds 1"
export FAKE_ESLINT_JSON="$JSDOC_ERR"
fmt "$SRC" '' $'// what\nexport const z = 3;' 'a jsdoc error and an added comment → one block carrying both'
said '"decision": "block"'; said "jsdoc/require-jsdoc"; said "this edit adds 1"

echo "== F3b. the hook's timeout stops eslint, not only the hook"
mkdir -p "$T/nopgrep"; printf '#!/bin/sh\nexit 2\n' >"$T/nopgrep/pgrep"; chmod +x "$T/nopgrep/pgrep"
for path in "$PATH" "$T/nopgrep:$PATH"; do
  case $path in "$T/nopgrep:"*) how="with no working pgrep" ;; *) how="" ;; esac
  export FAKE_ESLINT_JSON="$JSDOC_ERR" FAKE_ESLINT_HANG="$T/hang.pids"
  rm -rf "$T/hang.pids" "$T/hang.pids.late" "$T/tmpd"; mkdir -p "$T/tmpd"
  jq -n --arg f "$SRC" '{hook_event_name:"PostToolUse",tool_name:"Edit",tool_input:{file_path:$f,old_string:"",new_string:"export const y = 2;"}}' >"$T/hang.json"
  PATH="$path" TMPDIR="$T/tmpd" CLAUDE_PROJECT_DIR="$PROJECT" bash "$HOOKS/format-on-edit.sh" <"$T/hang.json" >"$T/hang.out" 2>&1 &
  hook=$!
  for _ in $(seq 100); do [ -s "$T/hang.pids" ] && break; sleep 0.05; done
  kill -TERM "$hook"; wait "$hook"; RC=$?
  read -r fake child <"$T/hang.pids" || { fake="" child=""; }
  [ "$RC" = 143 ] && [ -n "$fake" ] && ok "format-on-edit(143): a TERM while eslint runs${how:+ $how} → the hook exits" ||
    bad "format-on-edit: a TERM while eslint runs${how:+ $how} got rc $RC, eslint pids '${fake:-}' '${child:-}'"
  for _ in $(seq 40); do
    alive=""; for p in $fake $child; do [ "$(ps -o stat= -p "$p" 2>/dev/null | cut -c1)" = Z ] || ! kill -0 "$p" 2>/dev/null || alive="$alive $p"; done
    [ -z "$alive" ] && break; sleep 0.05
  done
  [ -z "$alive" ] && ok "  …eslint and its child are stopped" || { bad "  …still running:$alive"; kill $alive 2>/dev/null; }
  [ ! -e "$T/hang.pids.late" ] && ok "  …and nothing ran on after the hook" || bad "  …the eslint call ran to its end after the hook exited"
  [ -z "$(ls -A "$T/tmpd")" ] && ok "  …and its temp directory is removed" || bad "  …left behind: $(ls -A "$T/tmpd")"
done
unset FAKE_ESLINT_JSON FAKE_ESLINT_HANG

echo "== F4. paths it leaves alone"
reset
seed "$T/repo" node_modules/pkg/x.ts 'export const n = 1;'
fmt "$T/repo/node_modules/pkg/x.ts" '' '// c' 'a node_modules file → silent'; silent
fmt "$T/other/apps/api/src/x.ts" '' '// c' 'a file outside the project → silent'; silent
pnpm_silent && ok "  …and ran neither prettier nor eslint" || bad "  …pnpm calls: $(tr '\t' ' ' <"$FAKE_PNPM_LOG")"
seed "$T/repo" internal-docs/x.md '# x'
fmt "$T/repo/internal-docs/x.md" '' '// c' 'a markdown file → prettier only, no eslint, no nudge'; silent
pnpm_ran "prettier" && ! pnpm_ran "eslint" && ok "  …prettier ran, eslint did not" || bad "  …pnpm calls: $(tr '\t' ' ' <"$FAKE_PNPM_LOG")"
seed "$T/repo" scripts/x.mjs 'export const s = 1;'
fmt "$T/repo/scripts/x.mjs" '' '// c' 'a file outside any package with an eslint config → silent'; silent
unset FAKE_ESLINT_JSON
reset
