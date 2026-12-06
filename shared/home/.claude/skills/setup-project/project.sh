#!/usr/bin/env bash
# The deterministic half of /setup-project. Every subcommand is idempotent: it adds what
# is missing and never overwrites what a repo already has.
#
#   project.sh scaffold <dir> --stack bun|next|expo [--app <path>]
#   project.sh overlay  <dir> --name <name> [--description <text>] [--neon] [--ui]
#                             [--monorepo] [--env-file <path>]
#   project.sh github   <dir>
#   project.sh verify   <dir> [--neon]
set -euo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
tpl="$here/templates"
cmd="${1:-}"
dir="$(cd "${2:?usage: project.sh <command> <dir> ...}" && pwd)"
shift 2

stack="" app="" name="" description="" neon="" ui="" monorepo="" envfile=""
while [ $# -gt 0 ]; do
  case "$1" in
    --stack) stack="$2"; shift ;;
    --app) app="$2"; shift ;;
    --name) name="$2"; shift ;;
    --description) description="$2"; shift ;;
    --neon) neon=1 ;;
    --ui) ui=1 ;;
    --monorepo) monorepo=1 ;;
    --env-file) envfile="$2"; shift ;;
    *) echo "unknown option $1" >&2; exit 2 ;;
  esac
  shift
done

say() { echo "  $*"; }
# Copy a template to the repo unless the repo already has that file.
place() {
  if [ -e "$dir/$2" ]; then say "kept $2"; return; fi
  mkdir -p "$(dirname "$dir/$2")"
  cp "$tpl/$1" "$dir/$2"
  say "added $2"
}
# Append the lines of $2 that file $1 lacks.
add_lines() {
  touch "$1"
  [ ! -s "$1" ] || [ -z "$(tail -c 1 "$1")" ] || echo >>"$1"
  while IFS= read -r line; do
    grep -qxF -- "$line" "$1" || echo "$line" >>"$1"
  done <<<"$2"
}
esc() { sed -e 's/[&|\\]/\\&/g' <<<"$1"; } # for a sed replacement with | as delimiter
json_edit() { # json_edit <file> <jq filter> [jq args...]
  local f="$1" filter="$2" tmp
  shift 2
  tmp="$(mktemp)"
  jq "$@" "$filter" "$f" >"$tmp" && mv "$tmp" "$f"
}

scaffold() {
  local target="$dir${app:+/$app}" tmp
  if [ -f "$target/package.json" ]; then
    say "$target already has an app: nothing to scaffold"
    return
  fi
  tmp="$(mktemp -d)"
  # The framework is always generated in an empty folder, then copied over what the repo
  # already has: no generator ever sees a non-empty folder.
  case "$stack" in
    bun)
      mkdir "$tmp/app"
      (cd "$tmp/app" && bun init -y >/dev/null 2>&1)
      rm -f "$tmp/app/index.ts"
      mkdir -p "$tmp/app/src"
      cat >"$tmp/app/src/server.ts" <<'EOF'
// The app's entry point. Vercel's Bun runtime detects src/server.ts and serves public/ from its CDN.
export default {
  fetch(req: Request): Response {
    const { pathname } = new URL(req.url);
    if (pathname === "/health") return Response.json({ ok: true });
    return new Response("Coming soon", { headers: { "content-type": "text/plain" } });
  },
};
EOF
      json_edit "$tmp/app/package.json" '.scripts.dev = "bun --hot src/server.ts" | del(.module)'
      ;;
    next) (cd "$tmp" && bunx create-next-app@latest app --ts --app --use-bun --skip-install --disable-git --yes >/dev/null) ;;
    expo)
      (cd "$tmp" && bunx create-expo-app@latest app --yes --no-install >/dev/null)
      json_edit "$tmp/app/package.json" '.scripts.dev //= "expo start"'
      ;;
    *) echo "--stack must be bun, next or expo" >&2; exit 2 ;;
  esac
  # One AGENTS.md per repo, written by overlay; a generator's own agent files would compete.
  rm -rf "$tmp/app/CLAUDE.md" "$tmp/app/AGENTS.md" "$tmp/app/.cursor" "$tmp/app/.git" "$tmp/app/node_modules"
  mkdir -p "$target"
  if [ -f "$tmp/app/.gitignore" ]; then
    add_lines "$target/.gitignore" "$(grep -vE '^\s*(#|$)' "$tmp/app/.gitignore")"
    rm "$tmp/app/.gitignore"
  fi
  # Not the temp folder's name: a workspace app is named after its folder, the repo root by overlay.
  json_edit "$tmp/app/package.json" 'if $app == "" then del(.name) else .name = ($app | split("/") | last) end' --arg app "$app"
  rsync -a --ignore-existing "$tmp/app/" "$target/"
  rm -rf "$tmp"
  say "scaffolded $stack in ${app:-the repo root}"
}

overlay() {
  [ -n "$name" ] || { echo "overlay needs --name" >&2; exit 2; }
  envfile="${envfile:-.env.local}"

  # package.json: the contract every repo exposes (check, fix, test, dev). Existing
  # scripts win; only missing ones are added.
  # `dev` only for a monorepo root this run creates: an app brings its own from scaffold.
  local fresh=""
  [ -f "$dir/package.json" ] || { echo '{}' >"$dir/package.json"; fresh=1; }
  json_edit "$dir/package.json" '
    if $fresh == "1" then .name = $name | .private = true | .type = "module" else . end
    | if $mono == "1" then .workspaces //= ["apps/*", "packages/*"] else . end
    | .scripts.check //= "bun lint --no-script && bun fmt --check --no-script && bun check --no-script"
    | .scripts.fix //= "bun lint --fix --no-script && bun fmt --no-script"
    | .scripts.test //= "bun test"
    | if $mono == "1" and $fresh == "1" then .scripts.dev //= "bun run --filter \u0027*\u0027 dev" else . end' \
    --arg name "$(tr '[:upper:] ' '[:lower:]-' <<<"$name")" --arg mono "$monorepo" --arg fresh "$fresh"
  say "package.json has check, fix and test"

  add_lines "$dir/.gitignore" "node_modules
.env*
.vercel
.DS_Store
*.tsbuildinfo
.claude/settings.local.json
.claude/worktrees"
  say ".gitignore covers env files, worktrees and build output"
  if [ -n "$neon" ] || [ -f "$dir/$envfile" ]; then
    add_lines "$dir/.worktreeinclude" "$envfile"
    say ".worktreeinclude copies $envfile into new worktrees"
  fi

  # Claude Code: the harness plugin, and no project-level copies of what it provides.
  mkdir -p "$dir/.claude"
  [ -f "$dir/.claude/settings.json" ] || echo '{}' >"$dir/.claude/settings.json"
  json_edit "$dir/.claude/settings.json" '
    .extraKnownMarketplaces.harness = {source: {source: "github", repo: "kvnwolf/harness"}, autoUpdate: true}
    | .enabledPlugins["kvnwolf@harness"] = true
    | .enabledPlugins["mattpocock-skills@claude-plugins-official"] = true
    | if .hooks then
        .hooks |= (with_entries(.value |= map(select(
            [.hooks[]?.command] | map(test("\\.claude/hooks/(worktree-create|worktree-remove|neon-branch|sync-root)\\.sh|^bun run fix$")) | any | not
          ))) | with_entries(select(.value | length > 0)))
        | if .hooks == {} then del(.hooks) else . end
      else . end'
  say ".claude/settings.json enables kvnwolf@harness"
  local legacy
  for legacy in .claude/hooks/worktree-create.sh .claude/hooks/worktree-remove.sh .claude/hooks/neon-branch.sh \
    .claude/hooks/sync-root.sh .claude/skills/work .claude/skills/continue-roadmap; do
    if [ -e "$dir/$legacy" ]; then
      rm -rf "${dir:?}/$legacy"
      say "removed $legacy (the plugin provides it)"
    fi
  done
  rmdir "$dir/.claude/hooks" "$dir/.claude/skills" 2>/dev/null || true

  place github/ci.yml .github/workflows/ci.yml
  [ -z "$neon" ] || place github/neon-preview-cleanup.yml .github/workflows/neon-preview-cleanup.yml

  if [ ! -e "$dir/AGENTS.md" ]; then
    local d="$description"
    [ -n "$d" ] || d='{{DESCRIPTION}}'
    sed -e "s|{{NAME}}|$(esc "$name")|g" -e "s|{{DESCRIPTION}}|$(esc "$d")|g" "$tpl/AGENTS.md" >"$dir/AGENTS.md"
    if [ -n "$ui$neon" ]; then
      printf '\n## Rules that are easy to break\n\n' >>"$dir/AGENTS.md"
      [ -z "$ui" ] || cat "$tpl/agents-design.md" >>"$dir/AGENTS.md"
      [ -z "$neon" ] || cat "$tpl/agents-neon.md" >>"$dir/AGENTS.md"
    fi
    say "added AGENTS.md (fill in what verify lists as {{...}})"
  else
    say "kept AGENTS.md"
  fi
  if [ -n "$ui" ] && [ ! -e "$dir/DESIGN.md" ]; then
    sed -e "s|{{NAME}}|$(esc "$name")|g" "$tpl/DESIGN.md" >"$dir/DESIGN.md"
    say "added DESIGN.md (fill in its Overview)"
  fi

  local tracker="$dir/docs/agents/issue-tracker.md" heading
  if [ -f "$tracker" ]; then
    # Matt's setup writes the file; each of our sections it lacks goes at its end.
    while IFS= read -r heading; do
      if grep -qxF "$heading" "$tracker"; then
        say "kept ${heading#\#\# } in docs/agents/issue-tracker.md"
      else
        printf '\n' >>"$tracker"
        awk -v h="$heading" '$0 == h {on = 1} on && /^## / && $0 != h {exit} on' "$tpl/docs/issue-tracker-sections.md" >>"$tracker"
        say "added ${heading#\#\# } to docs/agents/issue-tracker.md"
      fi
    done < <(grep '^## ' "$tpl/docs/issue-tracker-sections.md")
  else
    say "no docs/agents/issue-tracker.md yet: run /setup-matt-pocock-skills, then overlay again"
  fi
}

github() {
  cd "$dir"
  local repo
  repo="$(gh repo view --json nameWithOwner -q .nameWithOwner)"
  gh repo edit "$repo" --enable-squash-merge --enable-merge-commit=false --enable-rebase-merge=false --delete-branch-on-merge >/dev/null
  say "$repo: squash-merge only, branches deleted on merge"
  while IFS=$'\t' read -r label color desc; do
    gh label create "$label" --color "$color" --description "$desc" --force >/dev/null
  done <<'EOF'
needs-triage	FBCA04	Maintainer needs to evaluate this issue
needs-info	D4C5F9	Waiting on reporter for more information
ready-for-agent	0E8A16	Fully specified, ready for an AFK agent
ready-for-human	1D76DB	Requires human implementation
wontfix	FFFFFF	This will not be worked on
spec	5319E7	A spec from /to-spec; its tickets are sub-issues
roadmap	4D7A5C	The ordered goals of every phase
EOF
  say "labels: the five triage labels, spec and roadmap"
}

verify() {
  local fails=0 envf
  ok() { echo "  ✔ $1"; }
  no() { echo "  ✘ $1"; fails=$((fails + 1)); }
  check() { if eval "$2" >/dev/null 2>&1; then ok "$1"; else no "$1"; fi; }
  cd "$dir"
  for s in check fix test; do check "package.json script: $s" "jq -e '.scripts.$s' package.json"; done
  check "plugin kvnwolf@harness enabled in .claude/settings.json" "jq -e '.enabledPlugins[\"kvnwolf@harness\"] == true and .extraKnownMarketplaces.harness.source.repo == \"kvnwolf/harness\"' .claude/settings.json"
  # Installed for the main checkout: its worktrees share it.
  local main
  main="$(git worktree list --porcelain | sed -n '1s/^worktree //p')"
  check "plugin installed for this project (claude plugin install kvnwolf@harness --scope project)" \
    "jq -e --arg p '$main' '.plugins[\"kvnwolf@harness\"][]? | select(.projectPath == \$p)' ~/.claude/plugins/installed_plugins.json"
  check "no project-level worktree hooks (the plugin owns them)" "! jq -e '.hooks.WorktreeCreate or .hooks.WorktreeRemove' .claude/settings.json"
  check "no legacy copies of the plugin's hooks and skills" "[ ! -e .claude/hooks/worktree-create.sh ] && [ ! -e .claude/skills/work ] && [ ! -e .claude/skills/continue-roadmap ]"
  check "AGENTS.md, with no {{placeholders}} left" "[ -f AGENTS.md ] && ! grep -q '{{' AGENTS.md"
  check "docs/agents: issue-tracker.md, triage-labels.md, domain.md" "[ -f docs/agents/issue-tracker.md ] && [ -f docs/agents/triage-labels.md ] && [ -f docs/agents/domain.md ]"
  check "issue tracker doc has Roadmap and Work found along the way" "grep -q '^## Roadmap' docs/agents/issue-tracker.md && grep -q '^## Work found along the way' docs/agents/issue-tracker.md"
  check "CI runs the gate (.github/workflows/ci.yml runs bun run check)" "grep -q 'bun run check' .github/workflows/ci.yml"
  check ".gitignore ignores env files and worktrees" "grep -qE '^\\.env' .gitignore && grep -q '^.claude/worktrees' .gitignore"
  [ ! -f DESIGN.md ] || check "DESIGN.md has no {{placeholders}} left" "! grep -q '{{' DESIGN.md"
  envf="$(grep -lE '^(NEON_PROJECT_ID=|DATABASE_URL=.*neon\.tech)' $(grep -vE '^\s*(#|$)' .worktreeinclude 2>/dev/null) .env.local 2>/dev/null | head -1 || true)"
  if [ -n "$neon$envf" ]; then
    check "Neon: .worktreeinclude lists the env file" "[ -n '$envf' ] && grep -qxF '$envf' .worktreeinclude"
    check "Neon: preview branches deleted on PR close (neon-preview-cleanup.yml)" "[ -f .github/workflows/neon-preview-cleanup.yml ]"
    check "Neon: GitHub has NEON_API_KEY and NEON_PROJECT_ID" "gh secret list | grep -q NEON_API_KEY && gh variable list | grep -q NEON_PROJECT_ID"
  fi
  if gh repo view >/dev/null 2>&1; then
    check "GitHub: squash-merge only, branch deleted on merge" "gh repo view --json squashMergeAllowed,mergeCommitAllowed,rebaseMergeAllowed,deleteBranchOnMerge -q '.squashMergeAllowed and (.mergeCommitAllowed|not) and (.rebaseMergeAllowed|not) and .deleteBranchOnMerge' | grep -qx true"
    check "GitHub: labels (triage, spec, roadmap)" "[ \"\$(gh label list --limit 200 --json name -q '[.[].name | select(IN(\"needs-triage\",\"needs-info\",\"ready-for-agent\",\"ready-for-human\",\"wontfix\",\"spec\",\"roadmap\"))] | length')\" = 7 ]"
  else
    no "GitHub: no repository for this checkout yet"
  fi
  echo
  if [ "$fails" = 0 ]; then echo "  All green."; else echo "  $fails to fix."; fi
  [ "$fails" = 0 ]
}

case "$cmd" in
  scaffold | overlay | github | verify) "$cmd" ;;
  *) echo "usage: project.sh scaffold|overlay|github|verify <dir> ..." >&2; exit 2 ;;
esac
