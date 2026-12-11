## What and why

<!-- One paragraph: the problem, the change, the outcome. -->

## How it was verified

<!-- Commands run and what they showed. -->

## Before merging

- [ ] CI is green: `ci-ok` passed (lint, format, typecheck, the tests, the hook tests, gitleaks)
- [ ] The `internal-docs/` pages for the touched code are updated in this PR (`bash scripts/obligations.sh` names them)
- [ ] No secret, credential or real personal data in the diff; new env vars are named in `.env.example`
- [ ] Auth or users changed: `bash scripts/lifecycle-suite.sh` passed locally, or CI's `test` job covered it
- [ ] Squash merge; the branch is deleted on merge
