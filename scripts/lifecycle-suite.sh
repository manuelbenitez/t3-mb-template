#!/usr/bin/env bash
# The lifecycle suite (project.lifecycle_suite in .claude/review-map.yml; by
# default the API's e2e specs), by hand before pushing a change to a path the
# map marks lifecycle. CI runs the same specs in `pnpm test`. Each spec starts
# an in-memory Mongo whose dbpath lives under /tmp, so it checks the free space
# first and points TMPDIR at a private directory it removes on exit.
#
#   bash scripts/lifecycle-suite.sh
set -u
die() { printf '%s\n' "$@" >&2; exit 1; }
TOP=$(git rev-parse --show-toplevel 2>/dev/null) || die "lifecycle-suite: run it from inside a checkout."
cd "$TOP" || exit 1
. .claude/hooks/lib.sh
hook_config || die "lifecycle-suite: cannot read .claude/review-map.yml (node scripts/review-map.mjs check)."
AVAIL_KB=$(df --output=avail /tmp 2>/dev/null | tail -1 | tr -d ' ')
case $AVAIL_KB in
  ''|*[!0-9]*) die "lifecycle-suite: cannot read the free space under /tmp (df --output=avail /tmp)." ;;
esac
[ "$AVAIL_KB" -ge 4194304 ] ||
  die "lifecycle-suite: only $((AVAIL_KB / 1024)) MiB free under /tmp; the suite's in-memory Mongo dbpaths need 4 GiB. Free some space under /tmp, then retry."
WORK=$(mktemp -d /tmp/lifecycle-suite.XXXXXX) || die "lifecycle-suite: cannot create a directory under /tmp."
trap 'rm -rf "$WORK"' EXIT
trap 'exit 130' INT TERM
export TMPDIR=$WORK
export NODE_OPTIONS="${NODE_OPTIONS:+$NODE_OPTIONS }--max-old-space-size=4096"
echo "lifecycle-suite: HEAD $(git rev-parse --short HEAD): $HOOK_CFG_LIFECYCLE_SUITE (dbpaths under $WORK)"
T0=$SECONDS
bash -c "$HOOK_CFG_LIFECYCLE_SUITE"
RC=$?
echo "lifecycle-suite: $([ "$RC" -eq 0 ] && echo passed || echo "failed (rc=$RC)") in $((SECONDS - T0))s"
exit "$RC"
