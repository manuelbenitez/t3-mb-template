#!/usr/bin/env bash
# commit-msg (lefthook): no AI attribution lines in a commit message (a hard
# rule in CLAUDE.md): Co-Authored-By: Claude, "Generated with Claude Code", an
# Anthropic noreply address or a Claude session link.
#   bash scripts/commit-msg-check.sh <message file>
f=${1:?usage: commit-msg-check.sh <message file>}
if grep -v '^#' "$f" | grep -qiE 'co-authored-by:\s*claude|generated with \[?claude code\]?|noreply@anthropic\.com|claude\.ai/code/session'; then
  echo "❌ The commit message carries an AI attribution line (Co-Authored-By: Claude, \"Generated with Claude Code\" or a session link). Remove it and commit again." >&2
  exit 1
fi
