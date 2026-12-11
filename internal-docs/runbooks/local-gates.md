# Runbook: gates (lefthook, CI and the ruleset)

Every check this repository runs, where it runs, what it costs and how to get past it. CI and the ruleset on `main` gate a change; lefthook catches the fast problems before a commit leaves the machine. No local review is required: gstack `/review` runs when someone asks for it. The agent merges its own PR once `ci-ok` is green.

## Setup

- **lefthook** installs itself: `pnpm install` runs the root `prepare` script (`lefthook install`), which writes `.git/hooks/pre-commit`, `commit-msg` and `pre-push`. The hooks run in every git client, not only in agent sessions.
- **jq**, **node 22+** and **git** on PATH. The edit-time hooks need jq.
- **GitHub:** the repository settings and the `main` ruleset are not copied from the template. `setup.sh` prints the commands; the ruleset is `.github/rulesets/main.json` (`gh api -X POST repos/<owner>/<repo>/rulesets --input .github/rulesets/main.json`), applied after the first `ci-ok` run so GitHub knows the check.

## On a commit: lefthook

`lefthook.yml`. `git commit --no-verify` and `git push --no-verify` skip it; CI still runs.

| Hook       | Check                                                                                                                | Blocks       | Cost        |
| ---------- | -------------------------------------------------------------------------------------------------------------------- | ------------ | ----------- |
| pre-commit | prettier `--write` on the staged files, re-staged                                                                    | no, it fixes | about 1 s   |
| pre-commit | eslint on the staged JS/TS files from each file's own package, the packages in parallel (`scripts/eslint-staged.sh`) | yes          | about 5 s   |
| pre-commit | a credential literal, private key or JWT added in the staged diff (`scripts/staged-secrets.sh`)                      | yes          | under 0.1 s |
| commit-msg | an AI attribution line (`scripts/commit-msg-check.sh`)                                                               | yes          | instant     |
| pre-push   | a push to `main` (`scripts/pre-push-check.sh`)                                                                       | yes          | instant     |

Typecheck and the tests do not run at commit: CI runs them on the PR. By hand: `pnpm typecheck`, `bash scripts/test-changed.sh <paths>`.

The secret check's exemptions (specs, examples, the paths in `project.secret_exempt`) are `secret_exempt_path` in `.claude/hooks/lib.sh`, shared with the edit-time scan below. CI's gitleaks scan is the full one; the local check stops a literal before it leaves the machine.

## While the agent edits

`.claude/settings.json` binds two PostToolUse hooks to Edit and Write:

- `secret-scan.sh` flags a secret literal in the written file (wider patterns than the commit check, a message, never a block).
- `format-on-edit.sh` runs prettier and eslint `--fix` from the file's package. The `jsdoc/*` errors left after the fix come back to the agent as a block naming each one, and an edit that adds `//` comments gets a note to keep only a why, per [conventions/code-style.md](../conventions/code-style.md). When eslint leaves no readable report (not installed, its config failing to load), cannot parse the file, or leaves a report jq cannot read, a note says the JSDoc check did not run and names the command to rerun it. It never blocks on its own failure: eslint at commit and CI's lint are the backstop.

## On a pull request: CI

`.github/workflows/ci.yml` runs on every pull request, on the merge queue and on pushes to `main`:

- `lint` (eslint, then `pnpm lint:ws`: sherif and the `@acme/ui` inventory check, `scripts/check-ui-inventory.mjs`, which fails when a subpath export has no row in [frontend/component-library.md](../frontend/component-library.md)), `format` and `typecheck`.
- `test`: every suite, the API's e2e specs included (the lifecycle suite; by hand, `bash scripts/lifecycle-suite.sh`).
- `gates`: shellcheck over the hook scripts, then `pnpm test:gates` (the hook tests, the review-map tests and `node scripts/review-map.mjs check`).
- `secret-scan`: gitleaks over the commits the event brings (the PR's range, or the pushed range). `.gitleaks.toml` and `.gitleaksignore` hold the allowlist, each entry with its reason.
- `ci-ok`: runs last, whatever happened before it, and passes only when every job above passed. It is the one check the `main` ruleset requires.

## What `main` requires

`.github/rulesets/main.json`: a pull request for every change (no approvals required), the `ci-ok` check, squash merges only, no force push and no deletion. A repository admin can bypass it through a pull request, and GitHub logs it. Repository settings to match: squash merging only, the PR title as the commit title, delete the branch on merge.

## Docs and the review map

The rule that code under `apps/api/src` updates its `internal-docs/` page, and `apps/nextjs/src` or `packages/ui/src` a page under `frontend/`, is a checklist item, not a check: `.github/pull_request_template.md` lists it, and `bash scripts/obligations.sh` prints the pages a branch owes from `.claude/review-map.yml`.

`.claude/review-map.yml`: the `project:` block (the docs roots and pairs, the workspaces, the lifecycle suite, the secret exemptions, the files with rendered blocks), `docs_only` / `never_docs_only`, `lifecycle` (paths whose change runs the lifecycle suite), `skills` and `rules` (path globs → suggested review skills and internal-docs pages). `scripts/review-map.mjs` subcommands: `match <paths>`, `lists`, `config`, `render <file>` (the `<!-- review-map:… -->` blocks in `project.rendered_files`), `check` (every glob matches a tracked file, every page and workspace exists, the rendered blocks are current). After editing: `node scripts/review-map.mjs render CLAUDE.md && node scripts/review-map.mjs render apps/api/CLAUDE.md && node scripts/review-map.mjs check`. `check` reads `git ls-files`, so `git add` the files a new rule globs before checking.

## Ways past, stated honestly

| Way past                               | What it does                                                                            |
| -------------------------------------- | --------------------------------------------------------------------------------------- |
| `--no-verify` on a commit or push      | Skips lefthook. CI still runs every check, and the ruleset still requires `ci-ok`.      |
| A clone where `pnpm install` never ran | No hooks installed. Same backstop.                                                      |
| An admin bypass of the ruleset         | Merges without `ci-ok`, through a pull request; GitHub records it in the rule insights. |
| A docs page left stale                 | Nothing blocks it: the docs rule is a checklist item.                                   |

## Tests

- `bash scripts/hooks.test.sh`: the harness, rows in `scripts/hooks.test.d/*.sh` (60: the JSDoc and comment feedback on edit; 70: the commit-msg, pre-push, staged-secret and eslint scripts). A throwaway tree (a bare remote, a clone, a directory outside it) with a fake `pnpm` that records its calls.
- `node scripts/review-map.test.mjs` and `node scripts/review-map.mjs check`.
- `pnpm test:gates` runs all three. CI runs them too.
- Lint (shellcheck 0.11, pinned in CI): `shellcheck -x -S warning .claude/hooks/*.sh scripts/*.sh scripts/hooks.test.d/*.sh`.

## Changed in the move to lefthook

Deleted: the Claude Code PreToolUse gate (`.claude/hooks/bash-gate.sh` and its stages under `gates/`), `scripts/ai-review.sh` and the `ai-review` status it posted, `scripts/deps-smoke.sh`, the lifecycle and deps-smoke markers, the SessionStart and Stop hooks, the edit nudges, and the tests of all of these. They made every PR wait on a local `/review` and bound only agent sessions. What they checked moved: formatting, lint, secrets and attribution to lefthook; typecheck, the tests, the e2e suite and the full secret scan to CI; the docs rule to the PR checklist; the UI inventory to `pnpm lint:ws`.
