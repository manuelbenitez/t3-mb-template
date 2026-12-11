#!/usr/bin/env bash
# Shared by the edit-time hooks (.claude/hooks/) and the scripts under scripts/
# that read the project: block of .claude/review-map.yml. Sourcing only defines
# functions.
#
#   map_query SUB ARGS…    node scripts/review-map.mjs SUB ARGS… (HOOK_REVIEW_MAP_SCRIPT overrides)
#   hook_config            load the project: block of the review map into HOOK_CFG_* (once, exported)
#   cfg_lines NAME         a list or map HOOK_CFG_<NAME> as one entry per line
#   secret_exempt_path P   0 when the path matches project.secret_exempt

HOOK_LIB_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)

# The map is read only through scripts/review-map.mjs, next to the hooks that
# are running (a branch editing the hooks or the map judges itself). A `match`
# answer that is not whole JSON fails like an unreadable map, so no caller
# reads a cut-off answer as "no paths matched".
map_query() {
  local out
  if [ "${1:-}" != match ]; then node "${HOOK_REVIEW_MAP_SCRIPT:-$HOOK_LIB_DIR/../../scripts/review-map.mjs}" "$@"; return; fi
  out=$(node "${HOOK_REVIEW_MAP_SCRIPT:-$HOOK_LIB_DIR/../../scripts/review-map.mjs}" "$@") || return
  printf '%s' "$out" | jq -e '.paths | type == "object"' >/dev/null 2>&1 ||
    { echo "review map: the match answer is not whole JSON" >&2; return 3; }
  printf '%s\n' "$out"
}

# The project: block of .claude/review-map.yml, read once per hook run and
# exported, so a script that calls it twice starts node once. Returns 1 when
# the map cannot be read.
# Keyed to the map it came from: a child that reads another map (the hook
# harness, REVIEW_MAP_TOP) reloads instead of trusting an inherited export.
hook_config() {
  local out src="${HOOK_REVIEW_MAP_SCRIPT:-}|${REVIEW_MAP_TOP:-}|$HOOK_LIB_DIR"
  [ "${HOOK_CFG_LOADED:-}" = "$src" ] && return 0
  out=$(map_query config 2>/dev/null) || return 1
  eval "$out" || return 1
  # shellcheck disable=SC2046  # one word per variable name
  export HOOK_CFG_LOADED="$src" $(printf '%s\n' "$out" | grep -oE '^HOOK_CFG_[A-Z_]+=' | tr -d =)
}

cfg_lines() { local v="HOOK_CFG_$1"; [ -n "${!v:-}" ] && printf '%s\n' "${!v}"; }

# The one exemption list (project.secret_exempt), shared by secret-scan.sh
# (on edit, absolute paths) and scripts/staged-secrets.sh (at commit, repo-relative).
secret_exempt_path() {
  local pat
  hook_config || return 1
  while IFS= read -r pat; do
    # shellcheck disable=SC2053  # the pattern is meant to glob
    [ -n "$pat" ] && [[ $1 == $pat ]] && return 0
  done < <(cfg_lines SECRET_EXEMPT)
  return 1
}
