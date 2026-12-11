#!/usr/bin/env bash
# Regression harness for the hooks: the edit-time format hook in .claude/hooks
# and the git hooks lefthook runs (lefthook.yml -> scripts/). This file holds the
# fixtures and the drivers; the rows live in scripts/hooks.test.d/*.sh, sourced
# in name order (60-format-on-edit.sh: the JSDoc and comment feedback on edit;
# 70-git-hooks.sh: the commit-msg, pre-push, staged-secret and eslint scripts).
#
# Runs in a throwaway tree under mktemp (a clone of a bare remote and a
# directory outside it) with a fake pnpm on PATH that records its calls and
# fails on demand, so it never runs a real eslint and never touches this
# repository.
#
#   bash scripts/hooks.test.sh
# shellcheck disable=SC2034  # the drivers' results are read by the row files
set -u
unset HOOK_CFG_LOADED "${!HOOK_CFG_@}"
ROOT=$(cd "$(dirname "$0")/.." && pwd)
HOOKS="$ROOT/.claude/hooks"
command -v jq >/dev/null || { echo "jq is required" >&2; exit 1; }
T=$(cd "$(mktemp -d)" && pwd -P)
trap 'rm -rf "$T"' EXIT
TAB=$'\t'
fails=0
ok() { printf 'ok    %s\n' "$1"; }
bad() { printf 'FAIL  %s\n' "$1"; fails=$((fails + 1)); }

# --- fake tools ---------------------------------------------------------------
mkdir -p "$T/bin" "$T/elsewhere"
cat >"$T/bin/pnpm" <<'SH'
#!/usr/bin/env bash
# Fake pnpm: records the directory it ran in and its argv (tab-separated),
# writes FAKE_ESLINT_JSON on an eslint call (its --format json report) to the
# --output-file it names, or stdout, prints FAKE_ESLINT_STDERR on stderr and
# FAKE_PNPM_STDOUT on stdout for any call (pnpm's own lines), and
# fails when any argument is listed in FAKE_FAIL (e.g. FAKE_FAIL="typecheck vitest").
# FAKE_UMASK_LOG=<file>: an eslint call writes its umask there.
{ printf '%s' "$PWD"; printf '\t%s' "$@"; printf '\n'; } >>"${FAKE_PNPM_LOG:-/dev/null}"
[ -z "${FAKE_PNPM_STDOUT:-}" ] || printf '%s\n' "$FAKE_PNPM_STDOUT"
case " $* " in *" eslint "*)
  [ -z "${FAKE_UMASK_LOG:-}" ] || umask >"$FAKE_UMASK_LOG"
  out=/dev/stdout prev=""
  for a in "$@"; do [ "$prev" = --output-file ] && out=$a; prev=$a; done
  [ -z "${FAKE_ESLINT_JSON:-}" ] || printf '%s\n' "$FAKE_ESLINT_JSON" >"$out"
  [ -z "${FAKE_ESLINT_STDERR:-}" ] || printf '%s\n' "$FAKE_ESLINT_STDERR" >&2 ;;
esac
for a in "$@"; do
  case " ${FAKE_FAIL:-} " in *" $a "*) echo "fake pnpm: $a failed" >&2; exit 1 ;; esac
done
exit 0
SH
chmod +x "$T/bin/"*

# --- repositories -------------------------------------------------------------
g() { git -c user.email=t@t -c user.name=t -c commit.gpgsign=false "$@"; }
seed() { mkdir -p "$1/$(dirname "$2")"; printf '%s\n' "${3:-// $2}" >"$1/$2"; }
git init -q --bare "$T/remote.git"
git clone -q "$T/remote.git" "$T/repo" 2>/dev/null
seed "$T/repo" package.json '{"name":"fixture","private":true,"packageManager":"pnpm@10.19.0"}'
seed "$T/repo" apps/api/package.json '{"name":"@acme/api"}'
seed "$T/repo" apps/api/src/x.ts 'export const x = 1;'
seed "$T/repo" apps/api/eslint.config.mjs 'export default [];'
# What the secret check reads: the fixture's own copy of the hook library, the
# map's reader and this project's map.
mkdir -p "$T/repo/scripts" "$T/repo/.claude/hooks"
cp "$ROOT/scripts/review-map.mjs" "$T/repo/scripts/"
cp "$HOOKS/lib.sh" "$T/repo/.claude/hooks/"
cp "$ROOT/.claude/review-map.yml" "$T/repo/.claude/"
g -C "$T/repo" add -A && g -C "$T/repo" commit -q -m base
git -C "$T/repo" push -q origin HEAD:main 2>/dev/null
g -C "$T/repo" checkout -q -b feat
seed "$T/other" apps/api/src/x.ts 'export const x = 1;'
export PATH="$T/bin:$PATH" FAKE_PNPM_LOG="$T/pnpm.log"
PROJECT="$T/repo" # the session root
cd "$T/elsewhere" || exit 1 # never a repo: a hook that reads its own PWD lands nowhere
reset() { git -C "$T/repo" reset -q --hard && git -C "$T/repo" clean -fdq; : >"$FAKE_PNPM_LOG"; }
pnpm_ran() { grep -q -- "$1" "$FAKE_PNPM_LOG"; } # some recorded call matches (basic regex)
pnpm_silent() { [ ! -s "$FAKE_PNPM_LOG" ]; }

# --- drivers ------------------------------------------------------------------
OUT="" RC=""
silent() { [ -z "$OUT" ] && ok "  …and said nothing" || bad "  …but printed: $(printf '%s' "$OUT" | head -3 | tr '\n' ' ')"; }
said() { case $OUT in *"$1"*) ok "  …and said: $1" ;; *) bad "  …but did not say: $1 (said: $(printf '%s' "$OUT" | head -6 | tr '\n' ' '))" ;; esac; }
unsaid() { case $OUT in *"$1"*) bad "  …but said: $1" ;; *) ok "  …and did not say: $1" ;; esac; }

# --- rows ---------------------------------------------------------------------
for rows in "$ROOT"/scripts/hooks.test.d/*.sh; do
  [ -f "$rows" ] || continue
  # shellcheck disable=SC1090
  . "$rows"
done

echo
[ "$fails" = 0 ] && echo "all passed" || echo "$fails FAILED"
exit $((fails > 0))
