# ICE-06 — shared biome blocks with reservation

ICE-06 agent, 2026-12-08, branch `worktree-agent-a3ba013adfbc2a2d9` from main 613fffc, offline (no
Studio; another agent owns it). Spec revision 138 (R5, §4 Ice, §8 Zone mechanics). The owner was asleep
and said no approvals are needed: every call below is "decided while the owner was away, revisit"
(`design/DECISIONS.md`). Status: `in_progress` until the Studio checklist below has run.

ICE-06-AC1: two players; A starts tracing a block, B tries the same block → B is rejected with
"reserved"; the ring shows A's name; 8 s idle or A leaving releases it.

## What existed before this branch

Most of R5 was built by earlier revisions (rev 24, 69, 93, 106) inside `Systems/Ice`:

- `TraceBegin` takes the reservation with the trace face (rev 69); `canTrace` refused another player's
  block with `reserved`; `TraceUpdate` from anyone but the holder (or a co-thaw helper) was refused
  `reserved`. One reservation per player (`leaveOthers`).
- Attributes `ReservedBy` / `ReservedName`; IceController's chip badge read "<Class>: <Name> is thawing"
  for everyone but the holder, helpers' names after it (rev 93).
- Releases: 8 s without progress or a focus report (the focused client reports every 2 s, renewing it for
  at most 120 s without progress), leaving the server, a server correction (R13/R21), an overheat (rev
  106). Each release reset the melt.
- Client: BeamController refused a press on a held block with the toast "Someone else is thawing that
  block."; FtueController, Keen nose and the target pick skip held blocks.
- Rate limits: `TraceBegin` 6/s burst 10, `TraceUpdate` 15/s burst 35 (Guard); arguments validated.

## What this branch built

| Piece | Where |
|---|---|
| The reservation rules as one pure module: refusal, clocks (start, renew, progress), the release verdict, the out-of-zone test, the name ring text, the density floor | `src/shared/Logic/ReserveLogic.luau` (new) |
| Releases on the holder's death, respawn (a new character) and leaving the block's zone, checked by a 1 s sweep (`Ice.sweep`, callable by the engine specs); release counts by reason (`Ice.releases()`, QA `traceState.releases`) | `src/server/Systems/Ice.luau` |
| A held block that takes no helpers refuses `TraceBegin` with `reserved` before the reach and Heat checks (before, a B standing 20 studs away was told "too far", a B without the Heat "Not enough Heat") | `Systems/Ice` `onBegin` |
| `ReservedName` is set before `ReservedBy`, and the client also listens to `ReservedName` (the ring never shows an empty name) | `Systems/Ice` `setReservation`, `IceController` |
| The name ring: the chip badge's outline turns heat orange (2.5 px) while someone else holds the block | `IceController.updateBadge` |
| The refusal cue: pressing a held block pulses the ring (5 px to 2.5 px over 0.3 s; Reduced Motion: a white flash) and plays `ui_reject` once per 0.4 s; no toast. A begin the server refuses `reserved` (lost race) pulses it too and leaves focus; HudController shows no toast for `reserved` on the trace remotes | `IceController.refuse`, `BeamController.refuseReserved`, `HudController` |
| QA: `IceQA:Invoke("badge", blockId)` returns the chip badge's text, ring colour, width and whether it is the name ring | `IceController.qaHook` |
| Specs: two stand-in players on the pure rules (offline) and two real players on the server (Studio) | `tests/Ice06.spec.luau`, `tests/Ice06Engine.spec.luau` |

No remote changed (names, arguments, rate limits), so `Guard.spec` is unchanged.

## Release rules (R5, rev 138)

Checked by `Ice.sweep` once a second (`ReserveLogic.verdict`, first match wins), plus the event paths:

| Reason | When | Path |
|---|---|---|
| `left` | the holder left the server | PlayerRemoving at once; sweep as a fallback |
| `died` | no character, no root, or Health 0 | sweep (within 1 s) |
| `respawned` | the holder's character is not the one that took the reservation | sweep |
| `zone` | the block stands in a zone and the holder is in another zone or the lobby, beyond the keep reach (16 studs + slack). A border passage is neither, and ice in no zone (an Ember at the base) never releases this way | sweep |
| `idle` | 8 s without progress or an accepted focus report; idle reports renew it only while the last progress is within 120 s | sweep |
| `moved` | a server correction (R13 locked zone, R21 return) | `Movement.onReturned` at once |
| `switched` | the holder began another block | `leaveOthers` at once |
| overheat | the holder's tool overheated (rev 106) | `overheated` at once (not counted) |

A crack is not a release: the block itself ends (`cracked`, removed after 2.5 s), nobody can begin it
(`stale`) and the holder holds nothing (`Ice.attemptOf` nil). Walking beyond the trace range inside the
zone ends Thaw focus on the client (BeamController), so no report renews it and `idle` releases it 8 s
later; coming back within 8 s keeps the progress (the reading of R5's "walking beyond the trace range"
chosen here, see DECISIONS). Co-thaw helpers and Core Ice tracers still leave after 8 s without a report
(rev 93); a helper's death is not checked separately.

## Density (§4 Ice, R1, rev 112)

Unchanged rules, numbers documented:

- A zone keeps 30 slots, one more per player above 10 in it, at most 36 (`IceSpawnLogic.slotsFor`).
- A reserved block keeps its slot and counts toward its class cap (it stands); a cracked slot refills 6 s
  later (Snowfall 4.5 s, Core 60 s).
- One reservation per player, so a zone with n players keeps at least `slotsFor(n) - n` shared blocks
  nobody holds (`ReserveLogic.freeFloor`): 30 alone, 28 with the AC's 2 players, 20 at 10, and 20 at every
  crowd from 10 to 16 (each player above 10 brings a slot). Classes the player lacks the Heat for and
  blocks in a refill wait come off that number.
- Measured (`node tools/sim/crowd_sim.mjs --check`, 40 seeds, every player in Birch; it models R5: a
  player walks to the nearest free thawable block, a block taken on arrival is a lost race): geared
  players are never starved (0.0 % starved time) from 1 to 20 players; blocks per player-minute 3.70
  alone, 3.36 at 10, 3.30 at 16 (rev 112 slots); lost races per block 0.26 at 10, 0.38 at 16. A fresh
  player joining 15 geared farmers taps a block after a median 5.4 s (P90 14.0 s). Check PASSED.

## Decisions (owner away, revisit)

1. Death, respawn and leaving the zone release at once (within the 1 s sweep), not after 8 s.
2. "Walking beyond the trace range" keeps the 8 s grace inside the zone (focus ends on the client; a
   player who steps back and returns keeps the progress). Only leaving the zone (another zone or the
   lobby, beyond reach) releases at once, so a holder tracing from a zone's edge is never released.
3. `reserved` is told before reach and Heat on a block that takes no helpers.
4. The refusal cue is on the block (ring pulse + reject sound), no toast: the owner's minimal-text rule
   and the rev 106 cooldown ring's pattern. The ring is the existing chip badge with an orange outline,
   not a new 3D marker (no unrequested world marker; the chip already names the holder).
5. The 120 s focus hold (rev 24, owner) is kept: a player in Thaw focus holds the block up to 120 s
   without progress. The task's "8 s without beam contact" is read as R5's 8 s without progress or a
   report.

## Evidence (offline)

- `node tools/rbx-check.mjs`: PASS (format ok, 0 errors, 0 warnings, rojo build ok).
- `lune run tools/sim/run_specs.luau --dom Ice06.spec`: passed 7, failed 0 (two stand-in players: A
  reserves and B is refused `reserved`; the ring B sees names A, A's own chip keeps the heat badge; 8 s
  idle, reports and melt renewing, the 120 s cap; left, died, respawned, zone; the away rule; a crack ends
  the block and a released block goes to B; the density floor for 0-16 players).
- Focused Ice / Trace specs (`Ice06 Ice06Engine Ice02 CoThaw CoThawEngine Thaw Focus IceSpawn IceSpread
  Guard ThawRejects Beam Ice01 Players16 TracePath Overheat OverheatEngine QA Soc02`): passed 140,
  failed 1, skipped 25. The failure is `QA.spec` (fails to load offline: `ServerPackages`), in
  `dom-baseline-625f26a.txt`. Before the change the 12-spec subset passed 64 / 0 / 15.
- Every spec offline (`--dom`, all `tests/*.spec.luau`): passed 909, failed 38, skipped 134 (Integration
  8: 902 / 38 / 132; +7 Ice06, +2 skipped Ice06Engine). New vs `dom-baseline-625f26a.txt`: only the two
  known `PetBuilder.spec` edge-contact failures Integration 8 already listed.
- `lune run tools/sim/trace_sim.luau --check`: PASS every gate (88 PASS lines, 0 FAIL; it reads
  `Ice.RESERVE_TIMEOUT` and `Ice.HOLD_MAX` from the source, kept as literals).
- `node tools/sim/crowd_sim.mjs --check`: check PASSED (numbers above).
- `node tools/game-plan.mjs validate`: ok, 102 features; `guard --base 613fffc`: ok, 131 -> 138.
- Engine specs `Ice06Engine.spec` (2 tests) skip offline: they need Play (below).

## Studio checklist (coordinator; desktop, 2 clients)

Setup: Test → Clients and Servers → Local Server with 2 players, desktop window (1080p). Call the first
client A and the second B. Both stand in Birch near the same zone block; A's and B's Heat cover it.

1. **Engine specs.** Server: `game.ServerStorage.QA:Invoke("runTests", <A's UserId>, "Ice06Engine")`.
   Expect 2 passed: `ICE-06-AC1 engine` (needs both players with characters) and the solo test (respawn,
   leaving the zone for the lobby, crack). Also rerun `Ice02`, `CoThawEngine`, `OverheatEngine` with the
   same call: no new failures. If the solo test fails at `areaAt(z...)` or its begin, the zone arrival
   spot is blocked: note it, move the test's block, do not weaken the assertion.
2. **AC1 by hand.** A clicks a block and traces a few strokes. On B's screen the chip badge reads
   "<Class>: <A's display name> is thawing" with an orange outline (screenshot from B, 8-15 studs).
   Client check on B: `PlayerScripts.IceQA:Invoke("badge", <blockId>)` → `held = true`, width 2.5.
   A's own chip shows the heat badge, no orange outline.
3. **Refusal cue.** B clicks the same block, then mashes it (5 clicks in a second): no toast, no camera
   move, no focus; the ring pulses and the reject sound plays (at most every 0.4 s). Server console: no
   `ActionRejected TraceBegin reserved` line (the client refused locally). Capture a short video or a
   contact sheet of the pulse.
4. **Race.** Both click the same free block in the same moment (count down). One gets focus; the other
   sees the ring pulse and leaves focus at once, no toast (server console shows one `ActionRejected
   TraceBegin reserved` for the loser).
5. **8 s idle.** A presses Exit (leaves focus) and stands still. Within 8-9 s the orange outline on B's
   chip goes and the block's progress resets on both screens. `QA:Invoke("traceState", <A's UserId>)` →
   `releases.idle` grew by 1. Repeat with A staying in focus without heating: the block stays A's (the 2 s
   focus reports) until 120 s after A's last melt.
6. **A leaves.** A in focus with progress; close A's client. B's chip loses the outline at once; B clicks
   and takes the block from a whole (reset) melt. `releases.left` + 1.
7. **A dies / respawns.** A in focus with progress; A resets the character (Esc → Reset). Within 1 s the
   outline goes on B's screen; `releases.died` + 1. With a scripted respawn
   (`A:LoadCharacterAsync()` from the server command bar): `respawned` (or `died`) + 1.
8. **A leaves the zone.** A in focus with progress; A walks back to the lobby through the gate. B sees the
   outline go when A is beyond 16 studs and in the lobby (not while A still stands in the gate passage:
   then the 8 s rule releases it). `releases.zone` + 1.
9. **Completion.** A traces the block to the crack: the pet runs from A; B cannot click the block (it is
   gone); the slot refills about 6 s later with a new block.
10. **Co-thaw still works.** In Grotto (Titan, Helpers on): B presses A's block and joins as a helper
    (no ring pulse, no refusal); the ring reads "Titan: A + B".

Record the results (pass/fail, screenshots, console lines) here and then
`node tools/game-plan.mjs done ICE-06 --evidence "ICE-06-AC1=..."`.

## Review fixes (2026-12-08, branch fix/i9-ice-review)

The reviewer's findings on rev 138 and rev 136, fixed offline (no Studio; decided while the owner was away,
revisit; `design/DECISIONS.md` "Integration 9 review of ICE-06 and rev 136"):

| Finding | Fix |
|---|---|
| Medium 1: the 1 s loop ran `Ice.sweep()` then `refillAll()` unprotected | each under its own `pcall` (warned); inside the sweep every block runs under its own `pcall` (`sweepBlock`), so one block's error spares the others' releases |
| Medium 2: re-frozen blocks expired after a literal 90 s | `EconomyLogic.refreezeSeconds` (EconomyData `refreeze`): max(90 s, 2.5 x the expected no-kit time); spec rev 139; `docs/notes/ECONOMY-PASS-136.md` "Re-freeze window" |
| Low 1: an overheat release was not counted | `overheated` releases through `release(block, "overheat")` |
| Low 2: `releaseFor` could release a cracked block | `not block.cracked` guard (as `leaveOthers` and PlayerRemoving) |
| Low 3: a leaver's line-of-sight entries stayed | `Ice.playerLeft` (the PlayerRemoving handler) clears `block.sight[player]` on every block; `canSee` stores no entry for a player who has left |
| Low 4: helpers and Core Ice tracers had only the 8 s rule | the sweep drops them for the holder's reasons too (`ReserveLogic.presence`: left, died, respawned, zone; each cursor keeps its `body`); counted in `Ice.helperDrops()` (QA `traceState.helperDrops`) |
| Low 5: `TraceLogic.instant` with no tool allowed instant layers | fails closed (no tool, no instant layer); TracePath/Beam specs and trace_sim's chaos and ICE-07 states carry an explicit tool |
| Low 6: `overheat.instantFrom` unchecked at load | `OverheatLogic.instantFromOf`: not a finite number above 0 falls back to `math.huge` (no instant layers) with a warning; Overheat.spec covers it |
| Low 7: a late TraceBegin refusal could end a later focus; the ring kept its pulse-start colours | Guard's `reject` payload carries `blockId` for TraceBegin (Guard.on `echo`; no remote signature change); BeamController exits and pulses only the matching focus; `IceController.refuse` redraws the ring from the attributes when the pulse ends |
| Low 8: a distant press on a held block said "too far" | `BeamController.enter` checks the reservation before the reach |
| Low 9: `any` in ReserveLogic's API | generic `Hold<P>` (`reservedBy: P?`, `refusal<P>(hold, who: P)`) |

### Studio checklist for the review fixes (desktop; 1 client unless noted)

11. **Engine specs.** Play solo, `QA runTests` with `Ice06Engine.spec`: the four "review engine (solo)"
    tests pass (a block removed while held; one failing block spares the sweep, with one
    `[Ice] sweep of block ... failed` warning; leaving mid-trace through `Ice.playerLeft`; a Core Ice
    tracer who respawns or goes idle; death). The death test kills and reloads the QA character: run it last.
12. **Helper death (2 clients, Grotto Titan, Helpers on).** B joins A's block as a helper, then resets
    (Esc → Reset): within 1 s "+ B" leaves the ring on A's screen; `traceState.helperDrops.died` (or
    `respawned`) + 1; A keeps the reservation and the progress.
13. **Helper leaves the zone.** B helping, B walks back to the lobby: B leaves the block once beyond 16
    studs in the lobby; `helperDrops.zone` + 1.
14. **Overheat release counted.** Overheat on a zone 2+ block: `traceState.releases.overheat` + 1.
15. **Stale refusal (2 clients).** B presses A's held block and, before the refusal arrives, presses a free
    block (a 300 ms simulated latency helps): B's focus on the free block stays; only the held block's
    ring pulses. Client: the `reject` Notify payload has `blockId`.
16. **Distant press.** B presses A's held block from 30 studs: the name ring pulses, no "too far" toast.
17. **Ring after the pulse.** B presses A's block while A's reservation is about to time out (A idle ~7.5
    s): when the pulse ends the ring shows the current state (no orange outline once released).
18. **Re-freeze window.** Let a Titan-class pet get away (QA: a Divine or Transcendent of a Titan-minimum
    species, Thaw Speed 0): the marker's countdown starts at 270 s (Divine) or 192 s (Transcendent); a
    Small Common re-freeze still shows 90 s; the block is thawable to the end of the countdown and is
    discarded right after it.

## Open issues

- Studio not run: the engine specs, the ring's look at distance, the pulse feel and the reject sound are
  unverified; the review fixes' checklist (11-18) is pending.
- The phone view of the ring (667x375) goes to the deferred phone list (owner, 2026-12-08: desktop
  first, `design/owner-input/2026-12-08-sounds-loadouts-forge-rail.md`).
