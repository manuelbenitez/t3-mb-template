# Project

A full-stack monorepo: `apps/api` (NestJS 12 + MongoDB), `apps/nextjs` (Next.js 16 portal), `packages/ui` (shadcn/ui), `packages/validators` (shared zod schemas), `packages/api-client` (typed fetch client), `tooling/` (eslint, prettier, tailwind, tsconfig).

## Posture

- Boring by default: minimal scope, reversible changes, right-sized to the product's stage.
- Fail closed: config without a default, routes guarded unless marked `@Public()`, gates that block when they cannot tell.
- Replace this section with the product's own standing context (stage, market, constraints) once there is one.

## Hard rules

- pnpm only (`packageManager` in `package.json`; the one lockfile is `pnpm-lock.yaml`). Versions go through the `catalog:` in `pnpm-workspace.yaml`; overrides live there too, never in `package.json`.
- All work on branches, landed by a squash-merged PR; never push to `main` (lefthook's pre-push hook refuses it, and the ruleset in `.github/rulesets/main.json` requires a PR and the `ci-ok` check). The agent merges its own PR once `ci-ok` is green; no AI reviewer gates this repo.
- No AI attribution lines in commits (lefthook's commit-msg hook, `scripts/commit-msg-check.sh`, blocks them).
- Secrets live in `.env` (never committed) and the deploy platform; never in code or docs. A new variable is validated in `apps/api/src/config/env.validation.ts` and named in `.env.example`.
- Read config with `ConfigService.getOrThrow`; never a fallback default for a secret.

## Docs are part of the change

Code under `apps/api/src` updates its `internal-docs/` page in the same PR; code under `apps/nextjs/src` or `packages/ui/src` updates a page under `internal-docs/frontend/`. `bash scripts/obligations.sh` names the page from `.claude/review-map.yml`, and the PR template's "Before merging" list carries the rule; no check enforces it. Index: `internal-docs/README.md`.

## Code style

- Names and structure carry the meaning. No comment that narrates what the next line does.
- JSDoc on every module-level declaration (function, component, hook, class, method, const, type): a summary, `@param`, `@returns`, `@throws {Type}`; no `{types}` on params or returns. ESLint enforces it in the TypeScript of the apps and shared packages (not `packages/ui` or `tooling/`), except `@throws` in an async function and the tags of an abstract method or an overloaded class method, which it cannot see (an overloaded function's block is checked against its first signature, so put the widest first); the on-edit hook hands back what is missing.
- A `//` comment only for a why the code can't say: an ordering, an outside constraint, a workaround. Details: `internal-docs/conventions/code-style.md`.

## What gates a change

CI and the ruleset on `main` gate a change; lefthook catches the fast problems before a commit leaves the machine. Every check, its trigger, remedy and cost: `internal-docs/runbooks/local-gates.md`.

- On a commit, lefthook (`lefthook.yml`; `pnpm install` installs it): prettier and eslint (with the JSDoc rules) on the staged files, and a block on a staged secret (`scripts/staged-secrets.sh`). The commit-msg hook blocks AI attribution lines; the pre-push hook refuses `main`. Skip once with `--no-verify`.
- On a PR, CI (`.github/workflows/ci.yml`), rolled into one `ci-ok` check: lint, format, typecheck, the tests (the API's e2e specs included), the hook tests and the review map (`pnpm test:gates`), and gitleaks.
- On edit, two Claude Code hooks (`.claude/settings.json`; they need `jq`): a secret scan, and prettier plus eslint `--fix` with the JSDoc and `//` comment feedback.
- `.github/pull_request_template.md` ends with a "Before merging" list. `gh pr create --body-file` skips the template, so a PR body the agent writes ends with that list.
- `bash scripts/obligations.sh` prints the docs pages a branch owes. Everything project-specific (workspaces, docs pairs, the lifecycle suite, the secret exemptions) is the `project:` block of `.claude/review-map.yml`.

## Skills: touch X, run Y

gstack: `/review` when asked, `/investigate` for debugging, `/careful` around destructive commands. Review skills attached to paths are rendered from `.claude/review-map.yml` (`node scripts/review-map.mjs render CLAUDE.md`); they are suggestions, never required. Edit the map, not the table.

<!-- review-map:skills -->

| Skill  | Touch                               | When                                                                                 |
| ------ | ----------------------------------- | ------------------------------------------------------------------------------------ |
| `/cso` | auth, guards, users, env validation | authentication, sessions, secrets, permissions, anything an attacker would try first |

<!-- /review-map:skills -->

## Maps

- `internal-docs/README.md`: the engineering docs index.
- `apps/api/CLAUDE.md`: backend guide and the path-to-page map. `apps/nextjs/CLAUDE.md`: the portal. `packages/ui/CLAUDE.md`: the component library.
- `lefthook.yml`: the git hooks; `.claude/hooks/`: the edit-time hooks; `.claude/review-map.yml`: the path → docs → skills map; `scripts/`: the git-hook scripts, the by-hand suites and the hook tests (`pnpm test:gates`).
