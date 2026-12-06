---
name: setup-project
description: Set up a new or existing repo for Kevin's harness — framework scaffold, the kvnwolf plugin, AGENTS.md, DESIGN.md, CI, Neon worktree and preview wiring, GitHub labels and roadmap — and verify it with a checklist. Idempotent: run it again in any repo to bring it up to the current templates.
disable-model-invocation: true
---

Set up the repo in the current directory (or `$ARGUMENTS`, a path or a name for a new one) so `/kvnwolf:work` and `/kvnwolf:continue-roadmap` work there. Talk to the user in their language; everything written to the repo and GitHub is English.

The deterministic work is `${CLAUDE_SKILL_DIR}/project.sh`: it copies the templates in `${CLAUDE_SKILL_DIR}/templates/` and only ever adds what is missing. Never write those files by hand, and never copy them from another repo: to change what every repo gets, change the template here, then run this skill again in each repo. Your own writing is limited to the `{{...}}` placeholders and the questions below.

## 1. Ask

Read the repo first: `package.json`, `AGENTS.md`, `.claude/`, `.github/workflows/`, `apps/`, the env files (keys only, never values), `gh repo view`. Then ask in one AskUserQuestion only what the repo does not already answer:

- **Name and one-line description.**
- **Shape:** a single app, or a monorepo (`apps/*`, `packages/*`).
- **Stack** of each new app: `bun` (a `Bun.serve` app on Vercel's Bun runtime), `next` or `expo`. An existing app is never re-scaffolded.
- **UI:** does a person look at it? (adds `DESIGN.md`)
- **Services:** Neon (database branches per worktree and per preview), Vercel.
- **Visibility** of a new GitHub repo: private (default) or public.

## 2. Scaffold

Only where there is no app yet:

```bash
bash "${CLAUDE_SKILL_DIR}/project.sh" scaffold <dir> --stack <bun|next|expo> [--app apps/<name>]
```

The framework is generated in a temp folder and copied over what the repo has, without overwriting any file. A new folder gets `git init -b main` first.

## 3. Overlay

```bash
bash "${CLAUDE_SKILL_DIR}/project.sh" overlay <dir> --name "<Name>" --description "<one line>" [--monorepo] [--ui] [--neon] [--env-file <path of the env file the app reads>]
```

It adds the `check`/`fix`/`test`/`dev` scripts the plugin relies on, `.gitignore` lines, `.worktreeinclude`, `.claude/settings.json` with the `harness` marketplace and the `kvnwolf` plugin (and removes project copies of the plugin's hooks and skills), `ci.yml`, `neon-preview-cleanup.yml` with `--neon`, `AGENTS.md` and `DESIGN.md` from the templates. Read its output: every line says what it added or kept.

A repo migrating to the plugin may have project-specific content inside the old `.claude/skills/work/` (extra steps, scripts). Before overlay removes it, move what is specific to this repo into `docs/agents/work.md` (headings named after `/kvnwolf:work`'s steps) and scripts next to the doc that uses them.

Then fill every `{{...}}` the files still carry: `{{STACK}}` in `AGENTS.md` (the stack as it is, one line per piece, with why when it is not obvious), `{{DESCRIPTION}}` if not given, `{{DESIGN_OVERVIEW}}` in `DESIGN.md` (the mood in two or three sentences, from what the user said; nothing else is decided yet).

## 4. GitHub

A repo with no remote: `gh repo create <owner>/<name> --private|--public --source <dir>` (no push yet). Then:

```bash
bash "${CLAUDE_SKILL_DIR}/project.sh" github <dir>
```

Squash-merge only, branches deleted on merge, the five triage labels plus `spec` and `roadmap`.

**Roadmap.** When the repo has no open `roadmap` issue and the user wants one, write it with them: a `## <phase>` section per phase, each a checklist of goals (vertical slices a person can see working, one line each). `gh issue create --label roadmap`, then `gh issue pin`.

## 5. Matt's skills

When `docs/agents/issue-tracker.md` is missing, say: run `/setup-matt-pocock-skills`. Hand step: it cannot be invoked by the model. Recommend GitHub as the tracker, the default label names, single-context domain docs. When it is done, run the overlay again: it appends _Specs and tickets_, _Roadmap_ and _Work found along the way_ to the tracker doc.

## 6. Services

What only the user can do (connecting Vercel to the repo, the Vercel–Neon integration with preview branching, a Neon API key, the AI Gateway key) goes in one `mattpocock-skills:wizard`. Set what you can yourself: `gh secret set NEON_API_KEY`, `gh variable set NEON_PROJECT_ID`, `vercel link`, `vercel env pull <env file>`.

Install the plugin for this checkout: `claude plugin install kvnwolf@harness --scope project`. Tell the user to restart the session so the plugin's hooks and skills load.

## 7. Verify

```bash
bash "${CLAUDE_SKILL_DIR}/project.sh" verify <dir> [--neon]
```

Fix every ✘ (the overlay again, a placeholder, a wizard step) until it prints `All green.`; one that cannot be fixed now goes to the user with the reason. Run `bun install` and `bun run check`; the gate must pass. Commit as `chore: set up the <name> repository` (an existing repo: `chore: move to the kvnwolf harness`) and push, through a PR when the repo already has a `main` others rely on.
