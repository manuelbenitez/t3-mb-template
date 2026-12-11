#!/usr/bin/env bash
# Pre-commit (lefthook): block a commit whose staged diff ADDS a credential
# literal, a private key or a JWT in source. A credential is a value of 12+
# characters with no whitespace; lines that read config or are documented
# examples are skipped, and the exemption list (project.secret_exempt in
# .claude/review-map.yml, read by secret_exempt_path) is shared with the
# edit-time scan in .claude/hooks/secret-scan.sh. CI runs gitleaks over every
# PR; this catches a secret before it leaves the machine.
set -u
cd "$(git rev-parse --show-toplevel)" || exit 2
. .claude/hooks/lib.sh
scan=()
while IFS= read -r -d '' f; do secret_exempt_path "$f" || scan+=("$f"); done < <(
  git diff --cached --name-only -z --diff-filter=ACMR
)
[ ${#scan[@]} -eq 0 ] && exit 0
# Added lines only, as "path<TAB>line<TAB>text" rows.
rows=$(git -c diff.noprefix=false -c diff.mnemonicPrefix=false diff --cached -U0 --no-color --no-ext-diff --diff-filter=ACMR -- "${scan[@]}" |
  awk '
    /^\+\+\+ "?b\// { p = substr($0, 5); sub(/^"/, "", p); sub(/"$/, "", p); sub(/^b\//, "", p); next }
    /^--- / || /^-/ { next }
    /^@@ / { match($0, /\+[0-9]+/); n = substr($0, RSTART + 1, RLENGTH - 1) + 0; next }
    /^\+/ { printf "%s\t%d\t%s\n", p, n, substr($0, 2); n++; next }
    /^ / { n++ }')
[ -n "$rows" ] || exit 0
TEXT=$'^[^\t]*\t[0-9]+\t.*' # the text field of a row
CRED="(password|passwd|api_key|apikey|secret|client_secret|token|private_key)[[:space:]]*[:=][[:space:]]*[\"'][^\"'[:space:]]{12,}[\"']"
# Read from config, documented as an example, or a truncated Swagger example.
CRED_SKIP="process\\.env|config\\.|\\$\\{|example|@ApiProperty|placeholder|\\.\\.\\.[\"']|…[\"']"
hits=''
h=$(printf '%s\n' "$rows" | grep -iE "$TEXT$CRED" | grep -viE "$CRED_SKIP" || true)
[ -n "$h" ] && hits+="credential literal:"$'\n'"$h"$'\n'
h=$(printf '%s\n' "$rows" | grep -E "${TEXT}BEGIN (RSA |EC |OPENSSH )?PRIVATE KEY" || true)
[ -n "$h" ] && hits+="private key:"$'\n'"$h"$'\n'
h=$(printf '%s\n' "$rows" | grep -E $'^[^\t]*\\.(ts|tsx|mts|cts|js|jsx|mjs|cjs)\t' |
  grep -E "${TEXT}eyJ[A-Za-z0-9_-]{20,}\\.[A-Za-z0-9_-]{20,}\\.[A-Za-z0-9_-]{20,}" || true)
[ -n "$h" ] && hits+="JWT literal in source:"$'\n'"$h"$'\n'
[ -z "$hits" ] && exit 0
{
  echo "❌ The staged diff adds what looks like a secret. Move it to an env var (.env, never committed; add the name to .env.example), restage and commit again:"
  printf '%s' "$hits" | awk -F'\t' 'NF < 3 { print; next } { printf "  %s:%s  %s\n", $1, $2, $3 }'
} >&2
exit 1
