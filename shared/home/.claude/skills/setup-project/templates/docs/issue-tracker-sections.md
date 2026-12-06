
## Specs and tickets

- **Spec** (`/to-spec`): an issue labelled `spec`, never `ready-for-agent`, since a spec is not grabbable work.
- **Ticket** (`/to-tickets`): an issue labelled `ready-for-agent`, a native sub-issue of its spec. Blocking edges are native dependencies; keep a `## Blocked by` section in the body too.
- **Frontier**: the spec's open sub-issues labelled `ready-for-agent` with `issue_dependencies_summary.blocked_by == 0`.
- **Done**: tick the ticket's acceptance boxes in its body, then `gh issue close <n> --comment "Done in <sha> on <branch>"`.
- **Post-merge check** (only verifiable once deployed): a sub-issue of the spec labelled `ready-for-human`.
- The spec closes when its last sub-issue closes, never through `Closes #` in a PR.

## Roadmap

- **Roadmap**: one issue, labelled `roadmap` and pinned, with a `## <phase>` section per phase, in order. Each section is the phase's goals in order, as a checklist, one line each and no detail: the detail is decided when a goal is taken, in its grilling and spec.
- **Goal**: a vertical slice a person can see working, sized to one spec and one PR. A goal that waits on an open decision says so on its line (`needs: …`); that decision is worked out first, with `/wayfinder`.
- **Next goal**: the first unticked line, top to bottom across phases, with no spec linked (a linked spec is a goal already in flight) and whose `needs` are resolved, unless the user names another.
- **Spec created**: the goal's line links it, `- [ ] <goal> · #<spec>`.
- **Shipped**: once the goal's PR is merged (its body says `Part of #<spec>`), the line is ticked, `- [x] <goal> · #<spec>`, even while the spec stays open for its post-merge checks. GitHub ticks nothing on its own.
- **Edit the roadmap**: `gh issue view <roadmap> --json body -q .body`, change the line, then `gh issue edit <roadmap> --body-file <file>`.

## Work found along the way

A bug or a missing piece found while working (by you, an implementer, a review) is fixed on the current branch, in the same session: its own commit with the evidence in the body, verified by the gate and at runtime like any change, and named in the PR's summary. Fixing it here is cheaper than a ticket: the session already holds the context a fresh one would have to rebuild.

Two kinds become an issue instead, `gh issue create --label needs-triage --label <bug|enhancement>` with a body that starts `Found while working on #<n>.` followed by the evidence, and `/triage` takes it from there:

- **A decision only the user can make** (a design trade-off, something the grilling ruled out of scope): ask first; their answer either brings it into the branch or makes it the issue.
- **A goal of its own**: work sized like a roadmap line, or in an area the branch does not touch, that would turn the PR into two.
