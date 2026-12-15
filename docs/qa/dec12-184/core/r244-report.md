# R244 · bfd45ec9 · 13 December 2026

Both Edit places matched 624/624 managed sources and 624/624 editor buffers. Only the dedicated scratch 0/0 single-player Studio fixture entered Play. Its active local mute marker and silent character replacement were confirmed, 62 audio roles produced zero source calls, and the game reported mock data. No production data, file saves to either place, or owner Play. All captures are game area only. Data in r244-evidence.json.

## Engine tests

47 passed, zero failed, one skipped through the server QA runTests hook. PenSpawnEngine 1, SpawnAttempts 4, Movement 6, Rar01 11, CoreIceEngine 3, CrownedSlimeArt 1, Cnt02 15, EventPace 6. Cnt02 trade-preview and badge tests passed. The static world star badge check skipped with “needs the sources (the offline runner)”. No real player kick or service outage was induced.

## Join and release

PenSpawnEngine ran before any movement. Initial and reloaded characters were at pen 1, horizontal error 0 studs, +0.72 Y, facing dot 1.000. Solo camera horizontal heading dot 0.426, looking past the avatar toward the bending trail. The three R243 clients each had camera and body heading dots of 1.000. The initial view is unobstructed in r244-fresh.png. The profile had no pets or releases, and YOUR PEN was disabled. After the single server grant, freed=1, pets=1, and the label enabled. From the heartwood it was far beyond the 320-stud range. After returning to the pen by QA teleport with a fixed comparison viewpoint, the label was on screen 49.3 studs away and TextFits was true in r244-pen.png.

## Great Ice

A solo tier 1 heater traced the real seams with tools/studio/core-pair.luau, side 2, eventKind great, via BeamQA pointer samples. This was assisted input. QA provided access, court positioning, residence time, and the announcement. No work, grants or clock were fast-forwarded. Announcement reached one eligible client, rise followed 45.28 seconds later, three layers had eight lines each. No deadline on untouched ice. All 73 credited samples shared deadline 1797172068.188488. The server observed one player crack in 212.089 seconds. R244-mid shows the lit flower and active trace under the tree with 8:15 on the HUD. The ambient gold lighting reduces contrast, though the blossom, leaves and cold seam edges are legible.

All five tiers in sanctum and lobby were explicitly opened via QA 10 seconds before the crack. All ten remained open immediately after. No RareSpawn or RareRested during payout. Combined with the R243 grants under closed sanctum clocks, both cases behaved as exempt. Runtime probes cannot exclude a read of a clock that has no side effects. Analytics recorded GreatIceRise, one 2.4B GreatIce reward, GreatIceReward and GreatIceEnd. First real release was one Legendary Radiant Shieldhorn. Its +10.9B catch value on the card was separate from the event reward.

## Card visuals

| Evidence | Method | Display | Hidden / shown frames |
|---|---|---|---|
| r244-real.png | Actual Shieldhorn grant | Desktop 1967×1124 | 51 / 112 |
| r244-compact.png | Exact R243 Golden Monkey receipt | Galaxy A06 705×338 | 60 / 117 |
| r244-transcendent.png | Synthetic Seraph Owl using the same receipt with species changed | Galaxy A06 | 75 / 121 |
| r244-phone.png | Exact R243 Cloud Crane receipt | iPhone 17 Pro 750×381 | 50 / 112 |
| r244-tablet.png | Exact R243 Golden Monkey receipt | iPad 10th generation 1179×819 | 60 / 118 |

Replay used the active client RevealController.show through a disposable local bridge. The Studio simulator's viewport dimensions are above. The exported MCP screenshots have different pixel dimensions. No further releases, pet changes or balance changes occurred. Zero hidden/shown mismatches, text overflow, row overlaps, gradient mismatches or card clipping. The A06 Transcendent label measured 115×20 in 153×26 px, Radiant 64×20 in 111×26, beside a 20×20 swatch. The sampled gradient ran FFF7E6 to D2A452 at 65°. Hardware touch behavior and a sustained full server were outside this run.

## Diagnostics and restoration

A pre-spawn QA read ran before the character loaded and logged “AssistantCommand:2: attempt to index nil with 'HumanoidRootPart'”. Retrying after the handoff succeeded. Studio logged one Assistant camera reset to Custom and the known asset type mismatch for 203785492. The mock server warned when ConfigService was unavailable for KillSwitch, LiveOps and Suspicion. No game exception observed. Exact messages are in the evidence JSON. Both server and client counted zero game audio sources and zero playing sounds. Device returned to default 1967×1124 keyboard/mouse, temporary hooks were removed, Play stopped, both places in Edit, scratch source, buffer and guard rechecked.
