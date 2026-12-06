# {{NAME}}

{{DESCRIPTION}}

## Working here

- **The owner writes no code.** He decides the design, watches the result and gives feedback; agents write, test and ship everything. Never hand him a code task: ask decisions, show results.
- **Language:** talk to the owner in his language (Spanish). Everything written to the repo and to GitHub (code, comments, docs, issues, PRs, commits) is English.
- **Simplest thing that works.** No speculative features, no abstraction with one user.

## Stack

{{STACK}}

## Commands

- `bun run dev` — start the app locally.
- `bun run check` — the gate: lint, format and types. CI runs it with `bun run test`; run both before a PR.
- `bun run fix` — apply safe fixes and formatting (a Claude Code hook runs it after every edit).
- `bun run test` — the tests.

## Conventions

- **Commits:** semantic (`feat:`, `fix:`, `docs:`, `chore:`…), English, imperative, lowercase subject.
- **Workflow:** `/kvnwolf:work` drives a goal from grilling to merge; `/kvnwolf:continue-roadmap` takes the next goal off the roadmap issue. PRs are squash-merged after Greptile reaches 5/5.
