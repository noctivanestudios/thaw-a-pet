# thaw-a-pet

Roblox experience built with Rojo. Files on disk are the source of truth; Studio is a live view.

## Layout
- `src/shared` → `ReplicatedStorage.Shared` (server + client)
- `src/server` → `ServerScriptService.Server` (server only)
- `src/client` → `StarterPlayer.StarterPlayerScripts.Client`
- `tests` → `ServerStorage.Tests` (`*.spec.luau` + `TestRunner.luau`)
- `world` → `ServerStorage.WorldBuilders` (optional: map/terrain/lighting builder modules that build `Workspace.World`)
- `Packages` → `ReplicatedStorage.Packages` (Wally; never edit by hand)

## Rules
- Every file starts with `--!strict`. Use `game:GetService`, never `game.Workspace`-style service access.
- The server is authoritative. Validate every RemoteEvent/RemoteFunction argument on the server (type, range, rate, ownership). Never trust client-sent prices, damage, positions or IDs.
- Wrap DataStore calls in `pcall` with retries; save on `PlayerRemoving` and `game:BindToClose`.
- Sync route: Rojo (`default.project.json`; files are the source of truth). Edit scripts only on disk; never edit a script that lives in this repo from Studio or with `multi_edit` (Rojo won't write it back and the next sync overwrites it). Studio-only content (maps, models, UI built in Studio) is edited through the Studio MCP tools. One writer per script.
- Toolchain versions are pinned in `rokit.toml`. Run tools from the repository root (Rokit only resolves them where the manifest lists them).
- Check unfamiliar or recently-changed APIs with `docs_search` / `docs_fetch` before using them.

## World building
- The world is code-built by `world/` (deterministic, one `Random` stream per group). Never hand-edit `Workspace.World`; change the builder and rebuild.
- Decor placement is organic (owner rule): clumps of uneven size with clearings, varied facing and scale; no rows, mirrors, evenly spaced arcs or grids, no unrecognisable blocks. Every decor object is a multi-part Model with a `PropKind` attribute; regular architecture carries `Architectural = "<reason>"`.
- `world/PlacementLint.luau` runs on every build (`World.lint`) and in `tests/World.spec.luau`; any failure is a build error fixed in the generator. Lint passing is not enough: screenshot player-eye and elevated views of every changed area.

## Game design and build plan
If `design/` exists, the game is specified there and built feature by feature:
- `design/GAME_SPEC.md` – the design (source of truth for rules, numbers, systems)
- `design/features.json` – the build plan; change status only with `node tools/game-plan.mjs` (`next`, `start`, `done`, `block`), and requirements only through a spec revision
- `design/PROGRESS.md` – read first when resuming; append a line after each feature
- `design/DECISIONS.md` – interview answers, assumptions, approvals, revisions

## Git workflow (owner rule 2026-12-15)

Remote: `https://github.com/noctivanestudios/thaw-a-pet` (private). History before 2026-12-15 is not on GitHub; it is in the local archive `C:/Noctivane/Backups/thaw-a-pet/2026-12-15/thaw-a-pet-all.bundle` (old commit hashes in docs refer to it).

**Branches**
- `main` — release line. Only fast-forwarded from `stage` after the owner approves a release. Never commit to it directly.
- `stage` — release candidate. Only fast-forwarded from `dev` after a Studio batch passes. Never commit to it directly.
- `dev` — integration. Receives one squashed commit per finished work branch.
- Work branches start from `dev`: `feat/<plan-id>-<slug>`, `fix/<slug>`, `art/<slug>`, `docs/<slug>`. Delete them after the merge.
- Promote with fast-forward pushes: `git push origin origin/dev:stage`, `git push origin origin/stage:main`.

**Commit economy (do not multiply commits)**
- One feature, fix or art change = one commit on `dev`: `git switch dev && git merge --squash <branch> && git commit`. Its docs, HANDOFF/PROGRESS lines, plan status and tests go into that same commit.
- On a work branch, local checkpoints are fine, but squash them before pushing. Never push WIP, checkpoint, "record", "verify" or handoff-only commits.
- Conventional Commits subject (`feat:`, `fix:`, `art:`, `docs:`, `chore:`), body only when the why is not obvious.
- QA evidence (screenshots, videos, contact sheets, logs) stays out of Git, under `C:/Noctivane/Sandbox/thaw-a-pet/`; link the path in the doc. `docs/qa` images and `art/review/` are ignored.

**Identity**
- Every commit's author and committer: `noctivanestudios <363687665+noctivanestudios@users.noreply.github.com>` (set in this repository's Git config).
- No agent attribution anywhere: no `Co-authored-by`, `Signed-off-by` or `Generated with` lines and no AI model or agent names as authors, in commits or PR bodies. Applies to Claude, Codex and every subagent.
- Enforced by `.githooks/commit-msg`, `.githooks/pre-push` (enable once per clone: `git config core.hooksPath .githooks`) and the CI `commit-policy` job (`tools/git/check-commits.sh`). Never bypass them with `--no-verify`.

## Live Rojo sync (owner instruction)

Always keep the owner's active Edit place connected via Rojo to the latest integrated game sources, including concurrent local changes. Identify the actual serving worktree and verify both the server files and Edit session after updates. When working in an isolated branch, merge and check the combined result before syncing. Preserve unrelated edits and a recoverable patch. Never connect the owner to a scratch QA build or switch the owner to Play. Keep QA muted.

Use local Git branches for revisions and recoverable checkpoints. Do not create numbered place files per run or per change. Prefer the existing connection. When an isolated engine test needs a file, use a single reusable QA place in the local temporary directory outside the project and sandbox. Never overwrite an open place. Leave no disposable builds in the project.

## Continuous release work (owner instruction)

Keep working autonomously until every launch feature in `design/features.json` is implemented and verified or the owner explicitly asks you to stop or pause. After each milestone, side request, test or progress report, continue immediately with the next unfinished item. Do not wait for a new message to continue. Record blockers and work on other available items. Keep the existing approval boundaries and definition of done. On resumption, read the latest progress and handoff, check the plan and resume unfinished work.

## Commands
- `rojo serve` – live-sync into Studio (Rojo plugin must be connected)
- `node tools/rbx-check.mjs [--fix]` – StyLua, selene, luau-lsp types, a Luau compile of every file (`tools/compile-check.luau`: compiler limits such as 200 locals per function), Rojo build
- `node tools/rbx-cloud.mjs test` – run `tests/` on Roblox servers via Open Cloud (needs `ROBLOX_API_KEY` + `roblox-kit.json`)
- `wally install` – install packages from `wally.toml`
- `node tools/game-plan.mjs status` – build progress (`validate`, `next`, `guard` before committing plan changes)

## Definition of done
1. `node tools/rbx-check.mjs` passes.
2. Tests pass (Studio: `execute_luau` running `require(game.ServerStorage.Tests.TestRunner).run(game.ServerStorage.Tests)`, or `rbx-cloud test`).
3. For gameplay changes: playtested via Studio MCP (start play, check console output, screenshot).
