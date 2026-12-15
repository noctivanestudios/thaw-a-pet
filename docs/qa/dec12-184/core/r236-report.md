# R236 · Three local clients · 3d7553e4

Mock test accounts only, PlaceId and GameId 0, no LiveDevData. All 617 scripts and editor buffers verified. No owner Play. See r236-cothaw.json, r236-core.json and r236-catch.json.

## Grotto helper defect

CoThawEngine via QA.runTests with three idle players, seven repeats. Four full passes. Core test passed seven times. ZON-07-AC1 failed runs 3, 5 and 6 at CoThawEngine.spec line 292, “expected true, got false”. No 450 ms drift. All failures were single-line first layers on face 3. A held that line and B had no other free line. Server IceLogic.rollClass with Grotto Titan seed 93 rolled Rare. Layout reproduction follows.

| Seed | Lines by layer | First shape |
|---:|---:|---|
| 966583309 | 1, 3 | Heart, 11 points |
| 670360096 | 1, 1 | Heart, 11 points |
| 772825375 | 1, 3 | Triangle, 4 points |

## Core Ice

Server QA ready for all, soon with 20 s lead. Fresh eligible players at X ±12 and Z −72, observer at Z −49. Two clients drove opposite faces 2 and 4 with tools/studio/core-pair.luau through BeamQA at about 15 fps, no time override. One “Core Ice rising” toast and Soon chip per peer. Live at +20.197 s. First work started one 300.000 s deadline. Progress changed 423 times including endpoints, no decreases and minimum measured interior interval 0.250071 s. Actual event ran 135.594 s, one CoreIceEnd value 136 fields 2,cracked. All three clients observed three IceBreak arrivals and 24/24 lit ring segments. Maximum sampled chip fill was 99%, 100%, 99.9% for the two tracers and watcher. No claim of full sampled bars on all peers. Both displayed Core Warmth 4:50 after the reward.

| Client | Own share | Core coins | Total wallet | Pets | Cores joined |
|---|---:|---:|---:|---:|---:|
| Player1 | 57.074% | 228 | 250 | 1 | 1 |
| Player3 | 42.926% | 171 | 216 | 1 | 1 |
| Player2 observer | 0 | 0 | 0 | 0 | 0 |

At 1967×1124 and top inset 58, no projected seam points intersected either status chip. At 687×660 the Roblox guest client logged a CreatorType error and returned zero inset. HudTop used the full viewport and centered the strip at y=330. The opaque weather chip covered 46/493 first-layer samples and the reactor center at (410,340). On layer 3 the Core clock intersected 25/544 samples, 24 on a second pass. PlayerGui.GetGuiObjectsAtPosition confirmed an opaque Core chip over the projected point (579.92,331.11). Both clients had 13/13 reactor parts in frame with nonzero visibility. Chrrxs captures returned only a 24-pixel placeholder. No window activation. Visual proof uses runtime projections, GUI hit testing and sampled properties.

## Catch and teardown

The watcher ran CatchEngine asynchronously and passed 13/13. The 450 ms sample had unchanged profile counts and a false idle flag. Follow-up confirmed no runner, parked prize, reservation or attempt, movement zero, unchanged zero wallet and pet count. ConfigService warnings, forced re-freeze warnings, Roblox guest/CoreGui errors and 135 “AnalyticsService: You have sent too many events.” errors appeared in the retained logs. Analytics evidence is local payload logging only.

Zero game sources and zero playing on all peers before shutdown. Teardown left no multiplayer group, both sessions in Edit, original guard 1053756795 and all scratch sources and buffers matching. No saves.
