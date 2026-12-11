#!/usr/bin/env bash
# Pre-commit (lefthook): eslint on the staged JS/TS files, each run from its own
# package, since every package has its own eslint config; the packages run in
# parallel. A file outside such a package (scripts/, the root) is left to
# `pnpm lint` in CI.
#   bash scripts/eslint-staged.sh <repo-relative paths>
set -u
cd "$(git rev-parse --show-toplevel)" || exit 2
tmp=$(mktemp -d) || exit 2
trap 'rm -rf "$tmp"' EXIT
pids=() pkgs=()
for pkg in $(printf '%s\n' "$@" | grep -oE '^(apps|packages|tooling)/[^/]+' | sort -u); do
  ls "$pkg"/eslint.config.* >/dev/null 2>&1 || continue
  # ./ keeps a file named like an option (--fix-type=x.ts) from being read as one.
  mapfile -t files < <(printf '%s\n' "$@" | grep -E "^$pkg/" | sed "s#^$pkg/#./#")
  (cd "$pkg" && pnpm exec eslint --no-warn-ignored "${files[@]}") >"$tmp/${pkg//\//_}.log" 2>&1 &
  pids+=("$!") pkgs+=("$pkg")
done
rc=0
for i in "${!pids[@]}"; do
  wait "${pids[$i]}" && ok=1 || ok=0
  log="$tmp/${pkgs[$i]//\//_}.log"
  [ -s "$log" ] && cat "$log" >&2
  if [ "$ok" = 0 ]; then
    rc=1
    echo "❌ eslint failed in ${pkgs[$i]}. Fix it, or apply the automatic fixes: pnpm -C ${pkgs[$i]} exec eslint --fix <files>" >&2
  fi
done
exit $rc
