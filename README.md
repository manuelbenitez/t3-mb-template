# t3-mb-template

A production-ready full-stack monorepo template with an agentic workflow built in: git hooks on every commit and push, one CI check that gates every PR, and edit-time hooks for Claude Code. Clone it, run one script, start writing business logic.

**Stack:** Next.js 16 · React 19 · NestJS 12 · MongoDB/Mongoose 9 · shadcn/ui · Tailwind 4 · zod 4 · Vitest · pnpm · Turborepo

---

## Quick Start

```bash
git clone https://github.com/manuelbenitez/t3-mb-template.git my-project
cd my-project
./setup.sh
pnpm dev
```

`setup.sh` is interactive. It asks 6 questions and handles everything:

| Prompt            | What it does                                                    |
| ----------------- | --------------------------------------------------------------- |
| Org name          | Replaces `@acme` across the entire codebase                     |
| Project name      | Sets the root `package.json` name                               |
| GitHub repository | Filled into the repository settings commands printed at the end |
| MongoDB URI       | Written to `.env`                                               |
| JWT secret        | Auto-generates with `openssl rand -base64 32` if you skip       |
| Frontend URL      | Sets the CORS origin on the API                                 |

After setup: `pnpm dev` starts both apps in parallel. `pnpm install` installed the git hooks (see the agentic workflow below).

---

## What's Included

### Apps

|               | Port | Description                       |
| ------------- | ---- | --------------------------------- |
| `apps/nextjs` | 3000 | Next.js 16 + React 19 + shadcn/ui |
| `apps/api`    | 3001 | NestJS + JWT auth + MongoDB       |

### Packages

|                       | Description                            |
| --------------------- | -------------------------------------- |
| `packages/ui`         | shadcn/ui component library            |
| `packages/validators` | Shared zod schemas (used in both apps) |
| `packages/api-client` | Typed fetch wrapper for the API        |

### Tooling

Shared configs in `tooling/` — TypeScript, ESLint, Prettier, Tailwind 4.

---

## Auth

Wired up out of the box. No configuration needed.

```
POST /api/auth/register   { name, email, password }  →  { access_token, user }
POST /api/auth/login      { email, password }         →  { access_token, user }
GET  /api/auth/session    Authorization: Bearer ...   →  { user }
```

- JWT stored in `localStorage`, injected automatically by `api-client`
- Every route requires a valid token: `JwtAuthGuard` is global (`APP_GUARD`). Opt out with `@Public()` on a handler or a whole controller
- `@Roles("admin")` restricts a route by role (global `RolesGuard`); roles live in `ROLES` in `user.schema.ts` (`user`, `admin`), new accounts get `user`
- `@GetUser()` param decorator to access the current user in controllers
- Suspended or paused accounts get 403 even with a valid token
- The API refuses to boot unless `JWT_SECRET` is at least 32 characters and not the `.env.example` placeholder
- Passwords hashed with bcrypt (10 rounds)

**Swagger UI** at `http://localhost:3001/api/docs` when the API is running.

---

## Agentic workflow (Claude Code)

The repo ships git hooks, a CI rollup and a review map that make agent sessions safe to run on it. CI and the ruleset on `main` gate a change; the agent merges its own PR once `ci-ok` is green.

| When           | What runs                                                                                                                            |
| -------------- | ------------------------------------------------------------------------------------------------------------------------------------ |
| `git commit`   | lefthook: prettier and eslint on the staged files, a block on an added secret, a block on AI attribution lines                       |
| `git push`     | lefthook: never to `main`                                                                                                            |
| A pull request | CI: lint, format, typecheck, every test suite (the API e2e included), the hook tests and gitleaks, rolled into the one `ci-ok` check |
| Merging        | The `main` ruleset (`.github/rulesets/main.json`): a PR, `ci-ok`, squash only                                                        |
| Editing a file | Claude Code hooks: prettier + eslint fix, missing JSDoc handed back to the agent, a note on added `//` comments, a secret scan       |

`pnpm install` installs the git hooks. `bash scripts/obligations.sh` prints the `internal-docs/` pages a branch owes, and the PR template's "Before merging" list carries the rest. gstack's `/review` is there when you want a review; nothing requires it.

Everything project-specific (workspaces, which paths need which docs, the lifecycle suite, the secret exemptions) is the `project:` block of `.claude/review-map.yml`. The full reference, with every check's trigger, cost and way past, is [`internal-docs/runbooks/local-gates.md`](internal-docs/runbooks/local-gates.md). `CLAUDE.md` files at the root and in each app tell sessions the rules.

---

## Project Structure

```
t3-mb-template/
├── apps/
│   ├── nextjs/                  Next.js frontend
│   │   └── src/
│   │       ├── app/             Pages (login, register, dashboard)
│   │       ├── hooks/           useLogin, useRegister, useLogout, useCurrentUser
│   │       ├── lib/             api.ts (client init), query-client.ts
│   │       └── env.ts           t3-env validated environment variables
│   └── api/                     NestJS backend
│       └── src/
│           ├── auth/            JWT auth (controller, service, strategy, global guards, roles)
│           ├── users/           Users (schema, service, controller)
│           ├── config/          Boot-time env validation
│           ├── testing/         Test app factory (in-memory MongoDB)
│           └── common/          HttpExceptionFilter (global error formatter)
├── packages/
│   ├── ui/                      shadcn/ui components
│   ├── validators/              Zod schemas shared between frontend and backend
│   └── api-client/              Type-safe fetch client (no React dependencies)
├── tooling/                     Shared ESLint, Prettier, TypeScript, Tailwind configs
├── internal-docs/               Engineering docs (architecture, frontend, runbooks)
├── .claude/                     Edit-time hooks, settings and the review map
├── scripts/                     The git-hook scripts, the by-hand suites and their tests
├── CLAUDE.md                    Rules for Claude Code sessions (also per app)
├── .env.example                 Documented environment template
└── setup.sh                     First-run setup script
```

---

## Adding a Feature

Typical pattern for a new resource (e.g. `posts`):

**1. API** — create `apps/api/src/posts/`

```
posts.module.ts
posts.controller.ts   ← routes
posts.service.ts      ← business logic
schemas/
  post.schema.ts      ← Mongoose schema
dto/
  create-post.dto.ts  ← class-validator DTOs
```

**2. Validators** — add to `packages/validators/src/posts.ts`

```ts
export const createPostSchema = z.object({
  title: z.string().min(1),
  body: z.string(),
});
export type CreatePostInput = z.infer<typeof createPostSchema>;
```

**3. API client** — add to `packages/api-client/src/`

```ts
export function createPostsClient(client: ApiClient) {
  return {
    create: (data: CreatePostInput) => client.post<Post>("/api/posts", data),
    list: () => client.get<Post[]>("/api/posts"),
  };
}
```

**4. Frontend** — add page + react-query hook in `apps/nextjs/src/`

**5. Docs and map** — add a page under `internal-docs/`, and a rule in `.claude/review-map.yml` pointing `apps/api/src/posts/**` at it. `bash scripts/obligations.sh` then names the page for a branch that touches the module.

---

## Environment Variables

Copy `.env.example` to `.env` (or let `setup.sh` do it):

```bash
# Database
MONGODB_URI=mongodb://localhost:27017/myapp

# Auth
JWT_SECRET=                      # openssl rand -base64 32

# API
PORT=3001
FRONTEND_URL=http://localhost:3000
APP_NAME=My App

# Next.js
NEXT_PUBLIC_API_URL=http://localhost:3001   # no /api suffix
NODE_ENV=development
```

---

## Scripts

| Command           | Description                              |
| ----------------- | ---------------------------------------- |
| `pnpm dev`        | Start Next.js + API in parallel          |
| `pnpm dev:next`   | Next.js only (port 3000)                 |
| `pnpm dev:api`    | API only (port 3001)                     |
| `pnpm build`      | Build all packages                       |
| `pnpm typecheck`  | Type-check all workspaces                |
| `pnpm test`       | Run every workspace's tests (Vitest)     |
| `pnpm test:gates` | The hook tests and the review-map checks |
| `pnpm lint`       | Lint all workspaces                      |
| `pnpm format`     | Format with Prettier                     |
| `pnpm ui-add`     | Add a shadcn/ui component                |

---

## Per-Client Workflow

This repo is designed to be used as a template. For each new client project:

```bash
# Option A: GitHub template UI
# → Settings → check "Template repository"
# → Use this template → create new private repo

# Option B: manual clone
git clone git@github.com:you/t3-mb-template.git client-name
cd client-name
git remote set-url origin git@github.com:you/client-name.git
./setup.sh
```

Each project is independent — changes in one don't affect the others.

### GitHub repo settings (once per new repo)

Repo settings are not copied from a template, so set these on every new repo. `setup.sh` prints the commands with your repo filled in.

| Setting                              | Why                                                                                                     | How                                                                                                                                                                                       |
| ------------------------------------ | ------------------------------------------------------------------------------------------------------- | ----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Auto-delete head branches            | Merged branches disappear, and a stacked PR is retargeted to `main` when the branch under it is deleted | `gh api -X PATCH repos/OWNER/REPO -F delete_branch_on_merge=true`                                                                                                                         |
| Dependabot alerts + security updates | `.github/dependabot.yml` covers version updates; security fixes are a separate switch                   | `gh api -X PUT repos/OWNER/REPO/vulnerability-alerts && gh api -X PUT repos/OWNER/REPO/automated-security-fixes`                                                                          |
| Secret scanning + push protection    | A leaked key is caught on GitHub too, not only by the commit hook                                       | Settings → Code security (on by default for public repos)                                                                                                                                 |
| Squash merges only                   | One commit per PR on `main`, titled by the PR                                                           | `gh api -X PATCH repos/OWNER/REPO -F allow_merge_commit=false -F allow_rebase_merge=false -f squash_merge_commit_title=COMMIT_OR_PR_TITLE -f squash_merge_commit_message=COMMIT_MESSAGES` |
| The `main` ruleset                   | A PR and the `ci-ok` check for every change, squash only, no force push or deletion                     | After the first `ci-ok` run: `gh api -X POST repos/OWNER/REPO/rulesets --input .github/rulesets/main.json` (private repos need a paid plan for rulesets)                                  |

---

## Requirements

- Node.js 24 LTS (`.nvmrc`; 22.22.3+ or 24.15+ works, the floor `eslint-plugin-jsdoc` sets)
- pnpm >= 10.19
- MongoDB (local or Atlas); tests use an in-memory server
- For the agentic workflow: Claude Code, `jq`, `gh` (gstack optional, for `/review`)
