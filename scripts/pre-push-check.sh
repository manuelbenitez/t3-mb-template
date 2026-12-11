#!/usr/bin/env bash
# pre-push (lefthook): never push to main; changes land by PR (a hard rule in
# CLAUDE.md). git passes "<local ref> <local sha> <remote ref> <remote sha>"
# lines on stdin. Break-glass for the owner only: git push --no-verify.
while read -r _ _ remote_ref _; do
  if [ "$remote_ref" = refs/heads/main ]; then
    echo "❌ Never push to main: push a branch and open a PR." >&2
    exit 1
  fi
done
exit 0
