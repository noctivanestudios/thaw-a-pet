# Studio QA G1: engine spec sweep, 2026-12-10

Scope: batch G1 of `docs/notes/FEATURE-STATUS-2026-12-10.md` (Studio plan). Code: worktree `integration-10`, head 6bf1925, Rojo 34880 connected (Studio copy of `PetMetaEngine.spec` is byte-identical to the file, 22188 bytes). Studio place "Thaw a Pet!" 91425961797923, Edit -> Play, 1 client (NoctivaneDev 12094198501, the QA allowlist account). No source edits, no save, no publish. Play stopped at the end.

## Method

- Play 1: `ServerStorage.QA:Invoke("runTests", uid, "<Spec>.spec")` per spec, `catchStop` before each, `weather clear 3600` before the exact-coin specs. Rar01 ran first on the fresh Play.
- Per-test names and counts come from the `runTests` result table (`passed / failed / skipped`, one row per test). `skipped` rows are tests that called `t.skip`; they are not counted as passed.
- Two specs cannot finish through `runTests`: a single non-yielding thread is killed after about 26 s (`ServerScriptService.Server.Systems.QA:728: Script timeout: exhausted allowed execution time`, same limit as in the 12-09 batch reports). `World.spec` (its body runs `World.buildDetached()` first, 7.7 s, then 52 tests) and `PetAnim.spec`. For these I ran the same spec module from `execute_luau` with a copy of the TestRunner `expect`/`skip` semantics, running each test immediately inside `t.test` (the spec destroys its world at the end, so tests cannot be deferred) and calling `task.wait()` after each so each test gets its own time slice. This is not the project's TestRunner; the results are marked "yielding harness".
- Fresh-Play re-run of the one failure (PetMetaEngine) was done on Play 2.

## Spec results

| Spec | passed / failed / skipped | Notes |
|---|---|---|
| Rar01.spec (first, fresh Play) | 11 / 0 / 0 | |
| BestiaryResearch.spec | 9 / 0 / 0 | |
| AchievementsEngine.spec | 4 / 0 / 0 | |
| Qlt03.spec | 3 / 0 / 0 | |
| Qlt03Engine.spec | 1 / 0 / 0 | |
| Wth02.spec | 6 / 0 / 0 | |
| TradeEngine.spec | 0 / 0 / 13 | all skipped: "needs a Studio test server with 2 players" |
| TradeJournal.spec | 23 / 0 / 0 | |
| Slick.spec | 4 / 0 / 0 | |
| Activity.spec | 4 / 0 / 0 | |
| ZoneGate.spec | 8 / 0 / 0 | |
| Style.spec | 5 / 0 / 0 | |
| SecretsEngine.spec | 5 / 0 / 0 | |
| SeamMechanics.spec | 7 / 0 / 0 | |
| Power.spec | 17 / 0 / 0 | |
| PowerEngine.spec | 7 / 0 / 0 | |
| Vents.spec | 4 / 0 / 0 | |
| Escape.spec | 10 / 0 / 1 | skipped: "rev 45 + 2026-12-04: the live CatchController draws no edge arrow" (client-side, not a G1 AC) |
| CatchEngine.spec | 12 / 0 / 0 | |
| PetFollow.spec | 2 / 0 / 0 | |
| QuickFollow.spec | 5 / 0 / 0 | |
| Ovh03.spec | 11 / 0 / 3 | skipped: AC1 "stats fixed at attempt start", AC4 Frost aura ring, AC4 engine (A, B, C players) |
| PetMeta.spec | 20 / 0 / 0 | |
| PetMetaEngine.spec | Play 1: 4 / 1 / 0; Play 2 first run: 4 / 1 / 0; Play 2 re-run: 5 / 0 / 0 | see F-1 |
| Heartwood.spec | 16 / 0 / 0 | |
| GreatIceEngine.spec | 2 / 0 / 0 | |
| PetBuilder.spec | 26 / 0 / 0 | |
| PetAnim.spec (yielding harness) | 15 / 0 / 0 | |
| World.spec, 8 SCAR/ZON-08 tests (yielding harness) | 7 / 1 / 0 | see F-2; the other 44 World tests were not run |

## Acceptance criteria

| AC | Result | Spec and tests | Counts |
|---|---|---|---|
| ACH-01-AC3 | PASS | AchievementsEngine: "ACH-01-AC3 engine: Coins, title, decor and Income Rush tiers complete once (rev 151: no Ember)"; "ACH-01-AC3 engine: a Wallet refusal leaves the row one short; a rejoin completes nothing again" | spec 4/0/0 |
| ZON-03-AC2 | PASS | AchievementsEngine: "ZON-03-AC2 engine: a version 3 profile loads as version 4; partial counts continue, paid once" | spec 4/0/0 |
| TRD-02-AC2 | NOT RUN | TradeEngine: "TRD-02-AC2 engine: B leaves during the countdown ..." skipped, needs 2 players | 0/0/13 |
| QLT-03-AC1 | NOT RUN | TradeEngine: "TRD-01-AC1 + QLT-03-AC1 engine ..." and "crash after the decision, then both reload ... (QLT-03-AC1 run 2)" skipped, need 2 players. TradeJournal.spec (pure crash matrix, 23/0/0) passes but is not the engine AC | 0/0/13 |
| QLT-03-AC2 | PASS | Qlt03: "QLT-03-AC2 pure (rev 128): no offer grants a pet, so no grade is sold"; Qlt03Engine: "QLT-03-AC2 engine: a Starter Pack or Thaw Charge receipt grants no pet and no grade" | Qlt03 3/0/0, Qlt03Engine 1/0/0 |
| WTH-02-AC1 | PASS | Wth02: "WTH-02-AC1 engine: a zone slot refills 4.5 s (Snowfall) and 6 s (Clear) after the crack" | spec 6/0/0 |
| WTH-02-AC2 | PASS | Wth02: "WTH-02-AC2 engine: Ice.speedFor, thaw time and catch Coins per weather" (+ unit "thaw speed per weather inside x40; Blizzard catch Coins inside x6") | spec 6/0/0 |
| WTH-02-AC3 | PASS | Wth02: "WTH-02-AC3 engine: 2,000 shared rolls per weather; a variant survives the change" (+ unit "Aurora Night doubles the variant share") | spec 6/0/0 |
| RAR-01-AC2 | PASS | Rar01: "RAR-01-AC2 engine: QA rare open/roll in Coral, then 50 refills; exempt blocks start no rest" | spec 11/0/0 |
| RAR-01-AC3 | PASS | Rar01: "RAR-01-AC3 engine: no zone's first fill held a Legendary-or-rarer block" (+ unit "a first-fill roll never holds a Legendary-or-rarer prize") | spec 11/0/0 |
| RAR-01-AC6 | PASS | Rar01: "RAR-01-AC6 engine: RareSpawn per rare shared spawn, RareRested per zone and tier"; "RAR-01-AC6 unit: the Bestiary rest line; Common to Epic unchanged; tables sum to 100.00 %"; BestiaryResearch 9/0/0 | Rar01 11/0/0 |
| ZON-08-AC1 | PASS | Slick: "ZON-08-AC1 layout: 3-5 sheets 30-60 across, clear of path, landmark, gates and sides", "ZON-08-AC1 hooks: on() covers the lobes, blocks() keeps block footprints off sheets" (4/0/0); World.spec "ZON-08-AC1 Polar slick sheets: 3-5, 30-60 across, in the field, no decor or block on them" (yielding harness, OK) | Slick 4/0/0 |
| EXH-02-AC2 | PASS | Activity (tags RV150-ACn, no EXH-02 tag): "RV150-AC4 engine: a catch starts active play; the exhibit accrues at the factor", "RV150-AC2 the HUD chip: plain text, only while active play runs", "RV150-AC1 activity data and the pure rule" (x1.25, 180 s window). The 180 s end of a real session was not waited out; the window end is covered by the unit assertions (`running(1180,1180)` false) | spec 4/0/0 |
| ZON-10-AC2 | PASS | ZoneGate (tags RV150-ACn): "RV150-AC3 ZoneLogic: species after the order, before the price; nothing changes", "RV150-AC5 server: a short gate is refused 'species' before range, nothing spent; logged once". Console showed `ZoneGateBlocked amber,species,4`, then the unlock | spec 8/0/0 |
| STY-01-AC2 | PASS | Style: "STY-01-AC2 engine: StyleEquip through its Guard pipeline; bad calls rejected and logged" (+ "rules", "a look only recolours") | spec 5/0/0 |
| SEC-01-AC2 | PASS | SecretsEngine: "SEC-01-AC2 engine: anchors in ServerStorage only; no secret marker in the Workspace", "... a prompt from 30 studs by script is refused; in range it finds once", "... a server move onto a place does not count in the flag window; standing on counts", "... a night prompt by day is refused (skipped at night)", "... chain steps count in order only, SecretStep once per step" | spec 5/0/0 |
| ZON-05-AC2 | PASS | SeamMechanics: "ZON-05-AC2 shell: an honest hand (Twin Beam too) never melts an inner line while the shell stands"; "ZON-05-AC2 / ZON-09-AC2 engine: inner and unlit lines are refused (shell, rite); nothing advances". Console: `[ZON-05] honest hand, shell vs plain: worst 0 %, most added 0 s` | spec 7/0/0 |
| ZON-09-AC2 | PASS | SeamMechanics: "ZON-05-AC2 / ZON-09-AC2 engine: inner and unlit lines are refused (shell, rite); nothing advances" | spec 7/0/0 |
| ZON-06-AC3 | PASS | Vents 4/0/0 (all four "ZON-06-AC3: ..."); PowerEngine "ZON-06-AC3 engine: 4-6 vents in the Forge only; Warm within 14 studs thaws x1.2" (7/0/0); Power "ZON-06-AC3: a block within 14 studs (horizontal) of a vent is warm" (17/0/0). Console: `[ZON-06] warm share of the Forge floor: 3.8 %` | see left |
| ZON-02-AC4 | PASS | Escape: "ZON-02-AC4 Diggers burrow within 10 studs: hidden 0.8 s, up 6 studs on an open line" | spec 10/0/1 (skip unrelated) |
| CAT-04-AC3 | NOT PROVEN (stale spec) | CatchEngine "CAT-03 10 runners steered by raycasts on zone 1: < 1 ms per tick, never inside a part or up a prop" passed, console `[CAT-03] 10 runners with raycasts: 0.483 ms per tick`; "rev 73 a Vaulter jumps a fence and a block on zone 1 with raycasts, never a tall wall" passed. The AC (rev 112) says 16 runners, under 1.6 ms per tick; the spec still uses 10 runners and 1 ms (`CatchEngine.spec.luau` lines 624-666, `while #runners < 10`). 0.048 ms per runner is inside the 0.1 ms per-runner budget but 16 runners were not measured | CatchEngine 12/0/0 |
| FOL-05-AC4 | PASS | QuickFollow: "FOL-05-AC4 server swap: the new pet takes the follower's place; refusals change nothing"; PetFollow: "FOL-01-AC2 engine: PetFollow through its pipeline with 1, then 2 follow slots". Console showed the `ActionRejected PetFollow ... swap/trade/args` rejects | QuickFollow 5/0/0, PetFollow 2/0/0 |
| OVH-03-AC2 | PASS | Ovh03: "OVH-03-AC2 BuyUpgrade rules: next level only, max 7, zone n + 1, the EconomyData.tool price", "OVH-03-AC2 save data ...", "OVH-03-AC2 engine: BuyUpgrade spends through Wallet with sink Tool, sku <row><n>, saves". Console: `economy sink Coins 840 -> 19000 (Tool/cooling1)` | spec 11/0/3 (skips are AC1/AC4) |
| HDL-01-AC6 | PASS | PetMeta: "HDL-01-AC6 Put on base plans: on show stays, stored first, free slots, then the weakest earners"; PetMetaEngine: "HDL-01-AC2/AC4/AC6 engine: reveal at half, complete, HuddleBase, HuddleFollow and refusals" (passed on all three runs) | PetMeta 20/0/0; PetMetaEngine see F-1 |
| SCAR-04-AC4 | PASS | Heartwood: "SCAR-04-AC4 server: a closed player is back in the Scar at once and refused by R21", "SCAR-04-AC4 server: an open player stays in the Heartwood and passes R21". Console: `[zones] returned NoctivaneDev from the closed part inner` | spec 16/0/0 |
| SCAR-04-AC5 | PASS | Heartwood: "SCAR-04-AC5 server: the target's discovery opens it once, one toast, one event, Need". Console: `HeartwoodOpened value=103 fields=147,5`, `the Heartwood opened ... at 103 / 103 of 147` | spec 16/0/0 |
| SCAR-06-AC5 | PARTIAL | GreatIceEngine: "SCAR-06-AC5/AC6 engine: announcement, rise, a burst, monotonic progress, sink, one end" passed. The AC names 1 and 3 test players; only 1 client ran (the toast-to-open-Heartwood-players-only part with 3 players was not exercised; console `0 eligible, 0 told`) | spec 2/0/0 |
| SCAR-06-AC6 | PASS | same test (the sink path: `GreatIceEnd ... sunk`, `sunk after 2 s; next gap drawn`) | spec 2/0/0 |
| SCAR-02 (engine ACs AC1, AC3) | PASS (yielding harness) | World.spec "rev 147: the Radiant Scar's part 1 is the star-core's crater under 8 hanging star shards" (asserts the crater, the 8 SunRay shards, `parts <= 313`, lights == 1). AC2 (unit) is inside the same test; AC4 is visual (G7) | 1 of 8 run, OK |
| SCAR-03 (engine AC1) | PARTIAL (yielding harness) | World.spec "2026-12-09: the Polar face round the Scar's gate is infected in the wall itself" passed. The test was rewritten for the face layer: it asserts `#infected >= 12`, `parts <= WallCreep.MAX_PARTS`, face plane, no Neon/light, topmost >= wall height - 1, near area > 2x far area. It does not assert the AC text's "35-60 patches", "104 parts" or the two hex tones. The AC text is stale against the test | 1 of 8 run, OK |
| BST-00-AC5 | PASS | PetBuilder.spec 26/0/0 in Studio (all 26 tests listed OK, incl. "every catalogue and shelved species builds within 40 parts", "every species is symmetric left to right ..."); PetAnim.spec 15/0/0 (yielding harness; "ANM-01-AC1 every species has one family; every plan maps as the §7 table lists" and the rest). The AC also needs "the plan count pin is replaced" and "no te..." (text truncated in `features.json` output I read); those were not checked separately | PetBuilder 26/0/0, PetAnim 15/0/0 |

## Findings

| ID | Severity | Finding | Reproduction |
|---|---|---|---|
| F-1 | Low | `PetMetaEngine.spec` "TAL-01-AC3 engine: talents on show narrow the lines, speed the net, pay more Coins after the x6 cap, raise the collector cap; ExhibitRemove drops them within 1 s" fails on the first run after Play starts and passes when run again in the same Play. Failed on Play 1 and on fresh Play 2 (reproduced), passed on the immediate re-run both times. Exact message: `ServerStorage.TestsSubset.PetMetaEngine.spec:60: expected incomeBoost true, got incomeBoost false`. Line 60 is the `body(e, profile, Bonuses)` call inside `withProfile`, so the failing check is inside the test body; the likely check is `t.expect(near(on.incomeBoost, before.incomeBoost * (1 + vIncome))).toBe(true)` (spec line 185), which suggests the first `Bonuses.recompute` after join has not applied the Income talent yet or the measured `before` already includes something. I did not confirm which assertion. Not a G1 AC (TAL-01-AC3 is G2/other); HDL-01-AC6 in the same spec passes | Play, `QA runTests 12094198501 PetMetaEngine.spec`, run twice |
| F-2 | Low | `World.spec` "2026-12-09: the Scar's gold reaches every wall and corner, and climbs the side walls as stains" fails: `expected WN true EN true WS true ES true, got WN false EN false WS true ES true` (yielding harness, Play 2; the north corners WN and EN have no gold). Not a SCAR-02/03 AC but a World test that fails in Studio on this head | Play, load `ServerStorage.Tests.World.spec` and run that test |
| F-3 | Info | `World.spec` and `PetAnim.spec` cannot be run by `QA runTests` (script timeout at `QA.luau:728` after about 26 s of non-yielding work); the offline `lune run tools/sim/run_specs.luau World.spec` fails to load (`lune_env:213: service CollectionService is not emulated offline`). So World.spec has no standard runner at all today. Fix options: yield between tests in `TestRunner.run` (for example `task.wait()` after each test when `RunService:IsRunning()`) or run the spec per test | `QA runTests 12094198501 World.spec` |
| F-4 | Info | `CatchEngine.spec` is stale against CAT-04-AC3 (10 runners, 1 ms; AC says 16 runners, 1.6 ms) | see table |
| F-5 | Info | `features.json` ACs ZON-10-AC2 and EXH-02-AC2 have no spec test carrying their id (tests are tagged RV150-AC3/AC5 and RV150-AC2/AC4); evidence lines should cite the test names above | see table |

## Not tested

- TRD-02-AC2 and QLT-03-AC1 engine runs (need a 2-player Studio test server; G6).
- SCAR-06-AC5 with 3 test players; Ovh03 AC4 Frost aura engine (A, B, C) and AC1 attempt-start stat test (skipped by the spec).
- The 180 s end of an active-play window in real time (EXH-02-AC2); only the pure rule and the engine accrual test ran.
- 44 of the 52 `World.spec` tests (only the SCAR/ZON-08 ones ran).
- CAT-04-AC3 at 16 runners.
- Visual and playtest ACs (SCAR-02-AC4, SCAR-03-AC2, chips, UI): not in G1.

## Time

About 55 minutes wall clock (plan: 30). The overrun is the World.spec and PetAnim.spec timeout work-around and the fresh-Play re-run.
