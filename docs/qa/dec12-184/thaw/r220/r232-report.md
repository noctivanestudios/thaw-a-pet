# Thaw a Pet! · 4c1493b8 · Studio scratch QA · 2026-12-13

Local file 0/0 with mock profiles. ScratchSilence and silent RbxCharacterSounds were enabled. 62 guarded playback roles, zero constructor attempts. No game audio sources or playback in either runtime. Both sessions matched 615/615 scripts and editor buffers before and after. StudioDeviceSimulatorService changed the scratch client from desktop 1967×1124 to iPhone 7 landscape 666×374 (Touch), then back to default desktop. Captures show only the game area at MCP output size. Play stopped. No saves.

## First-thaw hand

| Natural Heat 10 target | Immediately after successful BeamQA.enter | Unsynced frames | First sync | First trace hand + chip |
|---|---|---:|---:|---:|
| First | Previous click chip and hand hidden | 4 | 69 ms | 82 ms |
| Second, after exit and QA move | Previous click chip and hand hidden | 4 | 71 ms | 84 ms |

Both started with “Click the ice to start thawing” visible. FtueQA.state showed neither hand nor chip immediately on focus and before sync. With the starter tool, BeamQA.aim 10% along the first segment and heat=true produced 1.974% overall progress after 167 ms. Chip and hand retired at 183 ms and stayed hidden through frame 90. A different target received the correct hint. The timing here is from the second pass. The README links the retained first-pass guide captures.

## Heater tier 7 · OVH-04 AC3

QA.setUpgrade heater 7 (10,000 Heat), QA.unlockAll, QA.teleport to open ground, QA.thawBlock at 9 studs. Inputs were BeamQA.enter followed by BeamQA.drive after sync, confirmation and settling. No hardware input. Entries show active Heartbeat seconds to client completion, excluding setup, idle gaps and server reward latency. Meter counts use FocusActions.Root.OverheatBar.Visible. Every grant was checked from server QA.state. QA blocks grant directly.

| Screen | Fixture | Band | Species | Seconds | Meter frames | Pets / freed |
|---|---|---|---|---:|---:|---:|
| Desktop | Birch small | shatter | reedling | 0.032 | 0/2 | +1 / +1 |
| Desktop | Birch medium | brittle | birch_fawn | 1.115 | 0/67 | +1 / +1 |
| Desktop | Birch large | brittle | mosscoat_badger | 2.714 | 0/163 | +1 / +1 |
| Desktop | Amber small | brittle | quarry_shrew | 1.581 | 95/95 | +1 / +1 |
| Desktop | Amber medium | brittle | glowball_scarab | 5.066 | 304/304 | +1 / +1 |
| Desktop | Amber large | fair | quarry_shrew | 15.380 | 923/923 | +1 / +1 |
| Phone | Birch small | shatter | reedling | 0.033 | 0/2 | +1 / +1 |
| Phone | Birch medium | brittle | barkquill | 1.499 | 0/90 | +1 / +1 |
| Phone | Birch large | brittle | hootlet | 2.298 | 0/138 | +1 / +1 |
| Phone | Amber small | brittle | cheeky_gopher | 1.365 | 82/82 | +1 / +1 |
| Phone | Amber medium | brittle | glowball_scarab | 2.015 | 121/121 | +1 / +1 |
| Phone | Amber large | fair | tunnel_ferret | 15.297 | 918/918 | +1 / +1 |

Shatter completed at the center on frame 2 on both screens. Brittle used a continuous sweep through the fitted vertices per layer with a 10-frame initial dwell on each line. On desktop Birch Medium, a preliminary midpoint-only probe covered 10.17%, then the full sweep finished it. Fair Amber Large needed repeated passes, reaching 91.28% desktop and 90.76% phone before the final sweep. Counts include retries. Amber alone showed the working meter UI on every sampled frame under the current specification. Static screenshots do not establish sub-frame animation quality.

The first discarded Birch Small QA fixture at (10, 1.72, −321) near Cluster21.Hero.Trunk exposed a sight issue after automatic step-aside. Center press reached client completion, server rejected sight, and the block resynced to zero. A ray from the settled avatar head hit the trunk. This custom spawn is outside the clean six-case matrix. Recheck against naturally generated terrain before generalizing.

Two additional natural small blocks continued through actual breakout, running and catch, with repeated server QA.teleport following the runner at about 80 ms intervals. Desktop Birch Mossbun shatter had zero meter frames, observed ring 0.97 and pet count 13→14. Phone Amber Wiggle Grub brittle showed the meter 83/83 frames, observed ring 0.99 and pet count 12→13 after two assisted follow periods. See r232-catch-birch and r232-catch-amber.

## Suites and logs

ForestProfilesArt 1 passed. Cnt02 15 passed, 1 skipped with “needs the sources (the offline runner)”. No game errors. A startup probe ran before character spawn and logged “AssistantCommand:2: attempt to index nil with 'HumanoidRootPart'” once on each side. It succeeded after spawn. Warnings were asset 203785492 type mismatch on both sides, 3 server ConfigService failures for LiveOps, Suspicion and KillSwitch, and 2 client MCP camera restoration warnings. No multiplayer session launched.
