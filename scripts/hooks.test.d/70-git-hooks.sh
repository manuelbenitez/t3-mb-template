#!/usr/bin/env bash
# The git hooks lefthook runs (lefthook.yml): the commit-msg attribution check,
# the pre-push refusal of main, the staged-secret block and eslint on staged
# files. The fake secrets are assembled at run time, so this file never trips
# the check it tests. Sourced by scripts/hooks.test.sh.
# shellcheck shell=bash disable=SC2034,SC2154

expect() { # expect <rc wanted> <label>   — RC and OUT from the last run
  [ "$RC" = "$1" ] && ok "git-hooks($1): $2" || bad "git-hooks: $2 got rc $RC: $(printf '%s' "$OUT" | head -3 | tr '\n' ' ')"
}

msg() { # msg <rc> <label> <message>
  printf '%s\n' "$3" >"$T/msg"
  OUT=$(bash "$ROOT/scripts/commit-msg-check.sh" "$T/msg" 2>&1); RC=$?
  expect "$1" "commit-msg: $2"
}
msg 0 "a plain message passes" $'fix: the login form\n\nBody.'
msg 1 "a Co-Authored-By: Claude line is blocked" $'fix: x\n\nCo-Authored-By: Claude <noreply@anthropic.com>'
msg 1 "a Generated with Claude Code line is blocked" $'fix: x\n\nGenerated with [Claude Code](https://claude.com/claude-code)'
msg 0 "an attribution in a git comment line passes" $'fix: x\n# Co-Authored-By: Claude'

push() { # push <rc> <label> <remote ref>
  OUT=$(printf 'refs/heads/topic abc %s def\n' "$3" | bash "$ROOT/scripts/pre-push-check.sh" 2>&1); RC=$?
  expect "$1" "pre-push: $2"
}
push 1 "a push to main is refused" refs/heads/main
push 0 "a push to a branch passes" refs/heads/feat/thing

long=$(printf 'k%.0s' $(seq 16))
seg=$(printf 'A%.0s' $(seq 24))
secrets() { # secrets <rc> <label> <path> <content>   — staged in the fixture, then the check
  reset
  seed "$T/repo" "$3" "$4"
  git -C "$T/repo" add -- "$3"
  OUT=$(cd "$T/repo" && bash "$ROOT/scripts/staged-secrets.sh" 2>&1); RC=$?
  expect "$1" "staged-secrets: $2"
}
secrets 1 "a credential literal is blocked" apps/api/src/a.ts "const password = \"$long\";"
secrets 1 "a private key is blocked" apps/api/src/key.ts "-----BEGIN RSA PRIVATE ""KEY-----"
secrets 1 "a JWT in a .mts file is blocked" apps/api/src/b.mts "const t = \"eyJ$seg.$seg.$seg\";"
secrets 0 "a value read from the environment passes" apps/api/src/c.ts "const password = process.env.PASSWORD;"
secrets 0 "a literal in a spec (project.secret_exempt) passes" apps/api/src/d.spec.ts "const password = \"$long\";"
secrets 0 "plain code passes" apps/api/src/e.ts 'export const label = "Sign in";'
reset

lint() { # lint <rc> <label> <paths...>   — scripts/eslint-staged.sh from the fixture
  : >"$FAKE_PNPM_LOG"
  local rc=$1 label=$2; shift 2
  OUT=$(cd "$T/repo" && bash "$ROOT/scripts/eslint-staged.sh" "$@" 2>&1); RC=$?
  expect "$rc" "eslint-staged: $label"
}
lint 0 "a file in a package runs eslint there, as a ./ path" apps/api/src/x.ts
pnpm_ran "apps/api${TAB}exec${TAB}eslint${TAB}--no-warn-ignored${TAB}./src/x.ts" && ok "  …in apps/api on ./src/x.ts" || bad "  …but the eslint call was: $(cat "$FAKE_PNPM_LOG")"
lint 0 "a file outside every package is left to CI" scripts/x.sh
pnpm_silent && ok "  …and ran no eslint" || bad "  …but ran: $(cat "$FAKE_PNPM_LOG")"
FAKE_FAIL=eslint lint 1 "an eslint failure blocks the commit" apps/api/src/x.ts
