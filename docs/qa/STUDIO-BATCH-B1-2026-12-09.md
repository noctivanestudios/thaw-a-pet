# Studio batch B1 (ICE-06, COR-01, COR-02, SOC-02) and Step 0: 2026-12-09

Branch integration-10 at 4336f62, Studio place 91425961797923 (Local Server with 1-3 clients, desktop), world BUILD_VERSION 27, lint failures 0.
Media and drivers: `C:/Noctivane/Sandbox/thaw-a-pet/batch-b1/` (`step0/*.jpg`, `driver.lua`). Phone, gamepad and Device Simulator ACs: phone deferred by owner (2026-12-08).
Tools: primary Studio MCP for Step 0 and the solo screenshots, Roblox QA MCP (`multiplayer_playtest`, `eval_server_runtime`, `eval_client_runtime`, `set_network_profile`) for the multi-client runs; never both at once. No place save, publish, DataStore or settings change.

## Result

| Feature | Result | Reason |
| --- | --- | --- |
| ICE-06 | closed (`game-plan done`) | AC1 proven by engine test and by hand (numbers below) |
| COR-01 | open | AC1 "a player who only watched gets nothing" failed in 1 of 6 watcher trials (finding F1, unreproduced) |
| COR-02 | open | depends on COR-01; every COR-02 AC itself has evidence (below) |
| SOC-02 | open | AC3: comet_whoosh has no sound inside its band, comet_impact is proven but `verified` is still false in code (silent); visual AC not judged |

## Step 0

| Check | Result |
| --- | --- |
| World rebuild to v27 (`World.ensure`), PlacementLint | v27 built (the call reported "Target is not reachable" but the build had completed; re-query confirmed), lint failures 0 |
| Play smoke | client loads, HUD, Pets panel and Bestiary open, console clean (`step0/smoke-*.jpg`) |
| Full test suite in Studio | per spec through `QA runTests` (a single full run exceeds the 30 s script limit, QA.luau:722). Arc01 now passes; Seams and Beam rev 149 colour compare still fail as known; engine specs: see "Defect F3" for why the official runner shows false failures after a previous test |
| Engine specs in a clean state (catchStop before each test) | Ice06Engine 5 pass 0 fail 1 (F2), Ice02 8/0, CoThawEngine 2/2 (ZON-07, COR-01), OverheatEngine 5/5, CoreIceEngine 1/1, Soc02 13/13 incl. 3 engine tests |
| Offline specs (lune) | CoreIce.spec 11/0, CoThaw.spec 10/0, Soc02.spec 10/0 (3 engine tests skip offline as designed) |

## ICE-06

| AC | Result | Evidence |
| --- | --- | --- |
| ICE-06-AC1 (engine, playtest) | PASS | Ice06Engine AC1 test passes. By hand: second player refused `reserved` on held Small and Medium Birch blocks, ring reads "Small: Player1 is thawing" in the held colour; 8 s idle releases (RESERVE_TIMEOUT 8), the refilled melt reset in 6.07 s; leave_client released the block (`releases.left` 0 to 1) and the second player took it from a reset melt; death 0.66 s, respawn 0.51 s, zone teleport 0.39 s; co-thaw Grotto Titan "Titan: Player1 + Player2", helper death/zone/overheat counted (died=1, zone=1, overheat=1); 300 ms latency (QA network profile): stale refusal never left a stuck ring; press from 32 studs gives the reserved pulse (ring 5.0 vs steady 2.5) and no too-far toast; re-freeze windows 270 s (Divine Titan), 192 s (Transcendent Titan), 90 s (Small Common) and the block gone and its prize discarded at expiry |

## COR-01 (stays open)

| AC | Result | Evidence |
| --- | --- | --- |
| COR-01-AC1 (engine) | PASS in clean state | CoThawEngine COR-01 test passes with catchStop between tests (it fails in the official runner order: F3) |
| COR-01-AC1 (playtest) | FAIL (1 of 6 watcher trials) | Two players on different faces (faces 3 and 2) both rewarded once (shares 0.39 and 0.61, Coins 1.57e9 and 1.14e9); watcher in focus without heat got nothing (event 1, 2); watcher in court not focused got nothing in events 6, 7, 8 (late arrival too); in event 5 the same kind of watcher was rewarded (F1) |
| COR-01-AC2 (playtest) | PASS | Solo trace of all 21 lines: event completes in about 155 s with the scripted beam, reward pet (no chase: `Catch.active` false) with its reveal card, toasts "Core Ice reward! +3B" then "Core Crew 8/25", Core Warmth chip; full collection: "Core Ice: Collection full, Coins only." and no reveal |

Other checklist items: chip "Soon" then "Now" then count-down to the next clock; fade after about 3 min idle (CoreIceEnd once, outcome `faded`, ring removed and coils restored 4.1 s later); the badge while traced reads "Core: <name>" without a rarity row (the untouched badge text was not captured).

## COR-02 (open only through COR-01)

| AC | Result | Evidence |
| --- | --- | --- |
| COR-02-AC1 (unit) | PASS | CoreIce.spec 11/0 offline (lune); LineCounts "7,7,7" for n0 1 and 3 in Studio; the burst n equals the melters (1, 2) and the factor follows (0.536 for n 1, 0.297 for n 2) |
| COR-02-AC2 (unit) | PASS | CoreIce.spec and CoThaw.spec offline; Studio: share 0.39 and 0.61 give different Coins, coins = 200 x 1e7 x clamp(share x n, 0.5, 1.5) = 3e9 for share 0.84 n 2 (floor from the best zone, Sanctum 1e7) |
| COR-02-AC3 (unit) | PASS | CoreIce.spec; Studio: `Ice.speedFor` 1.2000 with Warmth and 1.0000 without (ratio 1.200), chip counts down and disappears after 0:01, warmth is a player-keyed table never saved |
| COR-02-AC4 (engine) | PASS in clean state | CoreIceEngine passes; hand: one "Core Ice rising" toast (also after a respawn mid-announcement), chip "Soon", progress changes at most 4 per 1 s window with min gap 0.250 s (20 s uninterrupted window, 67 changes), monotonic, chip bar never stepped back (485 samples), CoreIceEnd logged once (`cracked` participants 1 or 2, `faded` participants 1) |
| COR-02-AC5 (playtest) | PASS | 2 players plus a watcher: bursts at layers 1 and 2 (n 2), ring 0 to 24 lit and coils step 1, 2, 3 without going back, chip bar fills with the progress, own shares, Warmth on each tracer's HUD and none on the watcher, chip row rectangles do not overlap; leaving mid-event (leave_client) did not stall, lastEnd participants 1 and no reward for the leaver; Low effects: no light, no pulse, ring and 288 shell chunks stay |

## SOC-02 (open)

| AC | Result | Evidence |
| --- | --- | --- |
| SOC-02-AC1 (engine, playtest) | PASS | Soc02 AC1 engine test passes; one comet block, first trace reserves it and the second client is refused (badge "Large: Player2 is thawing"), claim toast "Player2 claimed the comet!" on the other client, a natural comet faded at age 180.77 s with one "faded" announcement |
| SOC-02-AC2 (unit, engine) | PASS | Soc02.spec odds, rests, Starfall 1 in 10, Bestiary lines and CometClaimed engine test pass |
| SOC-02-AC3 (unit, engine, playtest, visual) | PARTIAL | Two clients saw the same path from (-342,380,-449) to (-93,0,-552) for 2.58 and 2.60 s and the impact 0.016 s apart (server 1796775309.199); no comet block before the impact (0, 0, then 1); CometFx gone 3.02 to 3.07 s later; three comets in a row never more than 1 CometFx and none left; shake only near (roll 0.0033 at 24 studs, 0 at 270 studs and 0 with Camera shake off); Low effects: no head light, no flash light, sparks 40 to 0, debris 36 to 12, smoke 12 to 4. Not done: Reduced Motion (a Roblox accessibility setting, cannot be toggled by script; the unit test covers it), sound audible, visual judgement. The attempt to screenshot the fall in solo Play was blocked by the "While you were away" modal and the fall lasting 2.6 s, so no shots went to the visual-review subagent |

Comet sounds (IsLoaded, TimeLength measured in a client 2026-12-09; recorded in `docs/ASSET_LOG.md`; `SoundBank` untouched): comet_impact 9113551995 4.56 s (in band 1-5), 9117876319 5.13 s (out), 9125404320 2.96 s (in); comet_whoosh 9114428748 5.44 s, 9114428742 5.79 s, 137984723690096 5.17 s: all above the 1.5-3.5 s band, so no whoosh passes. Nobody listened to them.

## Findings

| ID | Severity | Finding | Reproduction |
| --- | --- | --- | --- |
| F1 | High if real, unreproduced | A player who stood in the Core Ice court without focus was rewarded (share 0.16, 100 Coins and a pet, n 2, title coreBreaker) in one event; 5 later runs with the same conditions (watcher near from the start, late arrival, aborted earlier block, in focus without heat) gave nothing | Server `qa coreIce spawn`, client A traces all lines, watcher teleported next to the block. The server log of that run is gone; keep `CoreIce.share.work` and the watcher client's BeamQA state logged in a re-run |
| F2 | Low | Ice06Engine "leaving mid-trace" asserts `m.sight[p] ~= nil` after begin + update (spec line 321) but `setReservation` clears `block.sight`; the test fails, every later assert in it passes | `QA runTests` Ice06Engine on a player owning no block |
| F3 | Low (test hygiene) | After a spec that cracks a block the tester is busy with a chase, so the next engine spec refuses `begin` with "busy": CoThawEngine COR-01 fails after ZON-07, OverheatEngine fails 5 of 5, ZON-07 fails on a second run. They pass with `catchStop` between tests | `QA runTests` CoThawEngine twice in a row |
| F4 | Low | Core reward Coins can be one short: share 1.000 and n 1 gave 1,999,999,999 (HUD "+1.9B" instead of "+2B") | solo Core Ice trace, read `coreIce state` rewards |
| F5 | Medium (owner rule) | The comet head and the impact flash are Ball parts; the owner's 2026-12-08 rule is no balls, circles or ovals in world models (the shockwave is a cylinder disc) | read `src/client/Effects/CometFall.luau` Head and Flash |
| F6 | Low | `Soc02` engine tests skip with "a comet is out" while a natural comet exists | wait until it fades or remove its block |
| F7 | Info | Core Warmth chip vanishes at 0:01 instead of showing 0:00 | watch the chip |
| F8 | Info | Solo Core Ice trace took about 155 s with the scripted beam (step 0.012 to 0.016 per frame), the checklist expects about 75 s of melt plus moves; the melt time itself was not isolated | `driver.lua` |

## Not tested

Real-player pacing of the beam, Reduced Motion, listening to the sounds, six-view Starfall look, trade of a Starfall pet, 667x375 views (deferred), rejoin without Warmth (code only: the table is not saved), Overheat stats in a Core fade, DataStore saves.

## Commits

See `git log` on integration-10 (plan closure ICE-06, ASSET_LOG sound measurements, this report).
