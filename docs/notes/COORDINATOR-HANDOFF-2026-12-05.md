# Coordinator handoff 2026-12-05 (late night) — Thaw a Pet!

Written without a shell: the session's Bash died (session env file bloat, see the memory
`env-file-bloat`). The next session starts here. Read this file, then `docs/notes/STUDIO-QUEUE-2026-12-05.md`,
`docs/notes/ROUND-2026-12-05-BUILD.md`, `design/PROGRESS.md`.

## Goal of the round

Owner: "Закрий ті 50 фіч що лишились в thaw a pet. Спочатку реалізуй їх, а вже потім будемо працювати над
їх поліруванням" (`design/owner-input/2026-12-05-implement-remaining.md`). During the evening the owner
added many requests (all recorded verbatim in `design/owner-input/2026-12-05-*.md`):

| Owner input file | What | State |
|---|---|---|
| `2026-12-05-runner-loops.md` | runners loop in circles | fixed (rev 98), merged |
| `2026-12-05-speed-and-wishlist.md` | more Speed levels; wishlist star on any Bestiary entry | built (revs 100, 101), in Integration 3 |
| `2026-12-05-gamepad-session.md` | owner gamepad session: cursor at the top, menu not discoverable | cursor fixed in Cracks (merged); glyph hints / menu discoverability not built yet |
| `2026-12-05-overheat.md` | wider cracks, hit registration, instant segments < 1 s, the overheat mechanic, power modes, six stats; owner answers (overheat from zone 2, Overdrive mode from Forge, "Overheat Limit", switch any time, one merged save skill) | Cracks rev 105 merged; design 106 merged; power modes 109 merged; overheat meter 114 built (in Integration 4); stats (OVH-03, part C) NOT started |
| `2026-12-05-clouds.md` | varied heights, parallax, size mix, soft underside | built rev 108, in Integration 4 |
| `2026-12-05-comets.md` | comets: better odds + Starfall variant + fall with a BOOM | built rev 110, in Integration 4; comet sounds unverified |
| `2026-12-05-achievements.md` | Field Notes -> achievements (+ zone "??????", general, secrets; Style wardrobe; "?" tiles, no count) | design 111 merged; core built (in Integration 4); UI + Style (ACH-02, STY-01) and Secrets (SEC-01/02) NOT started |
| `2026-12-05-16-players.md` | 16 players instead of 10 | built rev 112 (SRV-01), in Integration 4; dev place MaxPlayers 16 to set in Studio |
| `2026-12-05-runners-z78.md` | Speed makes the player 2x faster than runners in zones 7-8; owner: "Пети тікають швидше" | NOT started (CAT-03-AC9 loop gate fails in Z7-8 until then) |
| `2026-12-05-hud-heat-notes.md` | Heat pill = Coins size, no Notes red badge, Bestiary " \| " | built rev 107, in Integration 4 |
| `2026-12-05-studio-look.md` | seams too wide/out of proportion, head looks broken in focus, Blizzard window flashes, huddle "complete" card with "?", owner does not understand huddles; follow-up: seams must not overlap at bends or cross | "Owner look fixes" agent running (rev 115); the follow-up section of this file is an UNCOMMITTED edit on main |
| `design/POST-RELEASE.md` | pet breeding parked post-release | committed |

Also owner decisions this session: Studio tests run in batches, not per feature (memory
`studio-batch-testing`; batch plan in the queue doc); Overdrive (old ZON-06 meter) replaced by power modes.

## Main

- `main` = 35083d5 (owner docs) on top of f654756 (code). f654756 passed the merge gate: rbx-check PASS,
  validate ok, trace/catch/economy sims PASS, economy_model 28/0, DOM specs 728 passed / 38 failed / 117
  skipped; new vs baseline only the two known `PetBuilder.spec` edge-contact DOM-only failures.
- Uncommitted on main: the "Follow-up" section of `design/owner-input/2026-12-05-studio-look.md`; commit
  it with the screenshot `design/owner-input/img/2026-12-05-seam-bends.png` (copy from the session image
  `...\images\14.png` if it still exists; otherwise commit the text only).
- Spec revision on main: 111 (lines 104, 105, 106, 109, 111 present). Revisions in branches: 100, 101, 103
  (Integration 3), 107 HUD, 108 Clouds, 110 Comets, 112 16 players, 114 overheat meter, 115 Owner look
  fixes. 113 unused. When lower revisions land after higher ones, run `game-plan guard --base <main before
  the lowest new revision>` (LESSONS).
- Plan: 38 done of 97 (more features arrive with Integration 4: OVH-01..05, ACH-01/02, STY-01, SEC-01/02,
  SRV-01, TRC-03).

## Agents that were running when Bash died (their Bash dies too — check each branch's state)

Branches are `worktree-agent-<id>` in `.claude/worktrees/agent-<id>`.

| Agent | Branch id | What | Next |
|---|---|---|---|
| Integration 4 | a464dc66c6718d13b | merging, in order: Integration 3 (ae0e5558b9d042aeb, c6e9981), HUD (a271ac7e3987149e4, 8806259), Overheat meter (a43186dcc4a33786e, ee53888), Achievements core (ad356bffad103ec69, ca51719), Comets (a24f9597137f92864, 9ae4202), Clouds (af06307f62cf6c0ba, a0fb39e), 16 players (a0d7abb2d9f650c06, 2cc6e38); regenerate `docs/ECONOMY_SIM.md`; notes `docs/notes/INTEGRATION-4.md` | check how far it got (`git log` on its branch); finish the remaining merges and the gate; then fast-forward main |
| Studio QA r6 | (no branch; Studio driver) | full suite on main f654756, FIXES-R5, CRACKS-WIDE automatable steps, OVH-02; evidence `C:/Noctivane/Sandbox/thaw-a-pet/studio-2026-12-05-r6/evidence.txt` | read the evidence; stop Play if still running |
| Owner look fixes | a46e591fbc13bab6f | seam width proportional + clean bends + no crossings, head in focus, Blizzard flash, huddle card "?" and plain huddle line; rev 115; notes `docs/notes/OWNER-LOOK-FIXES.md` | check its commits; finish and gate; merge after Integration 4 |

Rojo: `rojo serve default.project.json --port 34880` ran as a background shell of this session (log
`C:/Noctivane/Sandbox/thaw-a-pet/rojo-serve.log`); it ends with the session: restart it and ask the owner
to click Connect in the Rojo plugin (MCP cannot click plugin widgets). Studio id
`294c56eb-4c50-4863-af0a-c160b78be0b1`, place 91425961797923.

## Next steps (in order)

1. Restore the shell (new session, or the owner trims the env file), commit the uncommitted owner-input
   edit, check the three agents above, finish Integration 4 and fast-forward main.
2. Merge Owner look fixes (rev 115) — top priority for the owner: seams thin, in proportion, no overlaps.
3. In parallel after Integration 4 (one agent each, worktrees):
   - Runners Z7-8 faster (owner choice) so CAT-03-AC9 passes in all zones.
   - Achievements UI + Style wardrobe (ACH-02, STY-01; contract in `docs/notes/ACH-01.md`); replace
     `NotesController` (still reads legacy `state.notes`); fix achievement `pine.od` (Overdrive opens in
     Forge, rev 109).
   - Tool stats part C (OVH-03): Upgrades rows Cooling / Overheat Limit / Precision, talents, huddles, Frost
     aura; wire through `Overheat.setStatsSource` (`docs/notes/OVH-01.md`); economy sims.
   - Secrets world props (SEC-01/02; `design/ACHIEVEMENTS.md` spoiler section) on the 16-pen hub.
   - Gamepad: glyph hints only while the gamepad is the last input (Y menu on the rail, B exit, R2/A thaw,
     L1/R1 modes), menu discoverability (owner tried D-pad/R1/L1).
4. Integration 5, then Studio batch A (`STUDIO-QUEUE` batch plan: full suite, every merged feature's notes
   checklist, multiplayer, set dev place MaxPlayers 16, prove comet sounds) and ONE owner session (seams by
   mouse + gamepad, listening tour FEEL step 9, comet BOOM choice). Then close features with
   `node tools/game-plan.mjs done <ID> --evidence ...`.
5. Batch B (overheat matrix per zone/mode, fail/release with 2 clients, stats, PAD-01 with the owner's
   gamepad), batch C (LAUNCH-02 at 16 players, LAUNCH-04, regression), LAUNCH-01 security review,
   LAUNCH-05 report. Owner-blocked: SHP-01 real product ids, LAUNCH-03 store art, publishing.

## Open owner questions (defaults in place)

- Instant rule "< 1 s": applied per layer (Cracks); per line would cut class times 33-48 %. Feel it in batch A.
- 16 players: Core Ice lets at most 14 of 16 close a line; a party of new players waits longer for a first
  block (19.5 s vs 14.6 s); first Legendary within 8 h drops 51 % -> 35 %.
- Overheat: rev 105's slip grace counts as "on the line" (up to 0.5 s free); forged-contact chaos overheats
  only 36-39 % (accepted by R42).
- CORE-08-AC1 examples are wrong for the Fire HD 10 after rev 107 (heat counter moves under Coins).
- Known minor defects for polish: neighbouring block chip tags overlap; green class badge contrast ~1.8:1;
  `docs/notes/POLISH-BACKLOG.md`.

## Working rules that bit this session

- Every SendMessage resume of a background agent appends to the session env file; with ~10 agents this
  killed Bash. Brief agents fully at spawn; avoid follow-up messages; prefer one new agent over many resumes.
- Hold merges to main while a Studio agent drives Play (Rojo syncs main).
- Commits: Conventional Commits, no Co-Authored-By trailer, never `git add -A`, no push.

## Update 2026-12-06 (coordinator session 2)

- Integration 4 finished: gate PASS (DOM 806/38/127, only the two known PetBuilder failures; economy_sim PASS,
  economy_model 32/0; catch_sim fails only the known CAT-03-AC9 cells). Main = 7dda8cd = Integration 4 +
  owner docs + rev 123 (branch `coord-tells`: cut chevron removed, new-species reveal card turns 0.35 s into
  the show). Rojo serving main on 34880 (log `Sandbox/thaw-a-pet/rojo-serve.log`); owner must click Connect.
- Studio QA r6 died without evidence.txt (screenshots only); its Play was stopped. "Owner look fixes" had
  never committed; re-spawned.
- New owner inputs: `2026-12-05-beam-and-modes.md` (seam gaps, beam flicker, constant beam width, mode
  selector bottom centre, bigger, no 1/2), `2026-12-05-studio-look.md` Follow-up 2 (fewer, longer seams),
  `2026-12-05-variant-visual-only.md`, `2026-12-05-chase-tell-reveal-turn.md` (done in rev 123; Notes badge
  already gone in rev 107).
- Agents running (worktrees from Integration 4), spec revisions reserved: 115 owner look fixes (+ longer
  seams), 116 runners Z7-8, 117 achievements UI + Style (ACH-02, STY-01, pine.od), 118 tool stats OVH-03,
  119 secrets SEC-01/02, 120 gamepad glyphs/menu, 121 beam and mode selector, 122 variants visual only.
  Each writes its notes file and runs the merge gate in build/<name>/. Next: Integration 5 of all eight
  (`game-plan guard --base` per LESSONS; regenerate docs/ECONOMY_SIM.md once at the end), then Studio batch A.

## Owner limit 2026-12-06: at most 5 agents at once

Paused (WIP commits, not gated; resume with a new agent that continues the branch): secrets SEC
`worktree-agent-a528e16f229e5b8aa` (1c0e1ea), tool stats OVH-03 `worktree-agent-a8979dd4918e2bc17` (7bf308c;
its sim sub-agent was stopped too), gamepad PAD-02 `worktree-agent-af04d480c09ef2fed` (f6dcb31: code and
spec rev 120 committed; notes/gate not done). Running (5): owner look fixes 115, runners 116, achievements
UI 117, beam and modes 121, variants 122. Start a paused one each time a running one finishes.

Queue for the next free slot (in order): 1) false overheat (`design/owner-input/2026-12-06-overheat-kickout.md`, owner-critical), 2) tool stats OVH-03 resume, 3) gamepad PAD-02 finish, 4) secrets resume.

Queue update 2026-12-06 (next free slots, in order): 1) Heat is access only (`design/owner-input/2026-12-06-heat-access-synergy.md` point 1, spec rev 124, economy sims), 2) false overheat, 3) OVH-03 resume, 4) PAD-02 finish, 5) secrets resume. Synergy naming/card/timing went to the owner-look agent (rev 115). Rev 123 on main also has: Net note, no heater opens note, reach slack by walk speed.

Update: achievements UI + Style finished (branch worktree-agent-a173817230a8943f7, rev 117, gate PASS; pen decor STY-01-AC1 not done, needs world/). Mode selector cherry-picked to main (0c95670 = ee1c206 from the beam branch). Heat-access + false overheat agent started (rev 124). Thaw feel agent (rev 125) waits for Integration 5.
