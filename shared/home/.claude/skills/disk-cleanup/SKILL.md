---
name: disk-cleanup
description: Find what is filling the Mac's disk (Xcode, simulators, OrbStack, plugin caches, Claude worktrees, game engines), say what is safe to delete, and clean it up once the user picks.
disable-model-invocation: true
---

Free disk space on this Mac. Talk to the user in their language. Nothing is deleted before the user picks it; nothing that holds work existing nowhere else is deleted without saying so plainly.

## 1. Measure

**Start by telling the user where the disk stands:** total size, used and free, with the free share as a percentage (`df -k /`; keep the free figure in KB for the final report). Then the usual suspects, sizes with `du -sh` (in the background when slow):

- **Xcode:** `~/Library/Developer/Xcode/DerivedData` (rebuilt on the next build), `~/Library/Developer/Xcode/iOS DeviceSupport` (one folder per iOS version; Xcode copies it again the next time a phone is connected by cable), `~/Library/Developer/CoreSimulator/Devices` (`xcrun simctl delete unavailable` drops devices of runtimes no longer installed).
- **OrbStack / Docker:** `orb` / `docker system df`: images and stopped containers come back with a pull; **volumes hold data** (local databases) that does not.
- **Claude Code:** `~/.claude/plugins/cache/*/*/` (every installed version of a plugin is kept; only the newest is used), and the worktrees under every repo's `.claude/worktrees/`.
- **Game engines:** `/Users/Shared/Epic Games` (uninstall from the Epic Games Launcher, never by hand), Unreal projects' `Intermediate/`, `Saved/`, `DerivedDataCache/`.
- **Caches:** `~/Library/Caches`, `~/.bun/install/cache`, `~/.npm`.
- Anything else large: `du -xh -d 2 ~ 2>/dev/null | sort -h | tail -25`.

## 2. Worktrees: check before proposing

For each worktree (`git worktree list` in each repo under `~/Developer`): uncommitted changes (`git status --porcelain`), commits that exist only there (`git rev-list HEAD --not --remotes --branches --exclude=<its branch>`), and whether a Claude session still uses it (`mcp__ccd_session_mgmt__list_sessions` when available, matching `cwd`). Group them: **safe** (archived or no session, nothing unpushed), **work only here** (say what would be lost), **open session** (all pushed), **in use today** (never touched).

Note: bun clones `node_modules` files on APFS, so a worktree's folder size overstates what deleting it frees. Say so.

## 3. Propose

One table, biggest first: what, size, what deleting it costs (rebuilt automatically, re-downloaded, or lost for good). Ask which to delete (AskUserQuestion, multi-select).

## 4. Clean

Delete only what was picked, the least destructive way that frees the space: `git worktree remove` (then `git branch -D` only for branches whose work is pushed or that the user chose to lose), `xcrun simctl delete`, `docker system prune` without `--volumes` unless volumes were picked, the vendor's uninstaller for apps. Leave OrbStack as running or stopped as it was.

## 5. Report

Measure again (`df -k /`) and close with a short report:

- **Before → after:** free space at the start and now, each with its share of the disk.
- **Freed:** the difference, in GB.
- **What was deleted:** one line per item picked, with the size it showed in step 3; and what was left as it was.

When the freed space is much less than the sizes suggested (APFS clones, purgeable space not yet released, Trash not emptied), say so and why instead of claiming the full amount.
