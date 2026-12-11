#!/usr/bin/env bash
# What this branch owes before its PR merges, from .claude/review-map.yml: the
# internal-docs and user-docs pages for the changed paths, the review skills
# the map suggests, and whether a lifecycle path changed. Advisory: the PR
# template's "Before merging" list holds the same rules.
#
#   bash scripts/obligations.sh
set -u
cd "$(git rev-parse --show-toplevel)" || exit 1
. .claude/hooks/lib.sh
hook_config || { echo "obligations: cannot read .claude/review-map.yml (node scripts/review-map.mjs check)" >&2; exit 1; }
git rev-parse -q --verify origin/main >/dev/null || { echo "obligations: no origin/main; run git fetch origin main" >&2; exit 1; }
mapfile -t changed < <(git diff --name-only origin/main...HEAD)
[ ${#changed[@]} -gt 0 ] || { echo "Nothing changed against origin/main."; exit 0; }
map_query match "${changed[@]}" | jq -r --arg idocs "$HOOK_CFG_INTERNAL_DOCS_ROOT/" --arg udocs "$HOOK_CFG_USER_DOCS_ROOT/" '
  def lines(p): if length == 0 then "  none" else map("  " + p + .) | join("\n") end;
  "\(.paths | length) path(s) changed against origin/main.",
  "Internal docs to update:", ([.paths[].internal_docs[]?] | unique | lines($idocs)),
  (if $udocs == "/" then empty else
    "User docs to update, or a User-Docs: none line with the reason:", ([.paths[].user_docs[]?] | unique | lines($udocs)) end),
  (if (.skills | length) > 0 then "Review skills the map suggests: " + (.skills | keys | map("/" + .) | join(", ")) else empty end),
  (if any(.paths[]; .lifecycle) then "Lifecycle paths changed: CI runs the suite in `pnpm test`; by hand: bash scripts/lifecycle-suite.sh" else empty end)'
