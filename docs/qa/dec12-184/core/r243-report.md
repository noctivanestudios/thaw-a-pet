# R243 · 4aadcfeb · 13 Dec 2026

The single local mock scratch session ran with three scoped Studio test peers. Mock data, client marker, character replacement and temporary unconditional scratch mute were checked before joins. The owner stayed in Edit. Both places matched all 623 managed scripts and editor buffers. At teardown all group members were gone, zero game audio sources or playing audio were observed, and the original guard was restored with matching scratch hashes.

| Check | Result | Evidence |
|---|---|---|
| SRV-01 first join | Pass | Three assigned pens 1, 6, 2. Server and clients measured 0 studs horizontal error, +0.72 Y, facing dot 1. Camera heading dot 1 before movement. |
| Pen 6 respawn | Pass | Death and one replacement in 5.376s at same assigned pen, 0 horizontal error, original HandoffAt. A QA freshJoin also chose pen 6. |
| Automated engine | Pass | SpawnAttempts 3/3, Reveal 4/4, GreatIceEngine 2/2. |
| SCAR-06 pair | Pass | QA access and residency on two mock accounts. Actual 45s announcement and 292.949s clear by BeamQA pointer replay on two clients, 8 lines in each of three layers. Player3 left focus at 9:24 and returned at 9:18. One invariant deadline across 86 samples. Observed 127, 156, 187 lit elements on both clients and none on observer. |
| Forbidden position | Pass within observed case | Locked Player2 at pen 6 requested the active Great Ice. Server rejected it with “too far”. No helper, work, reward or Great status. Locked standing in court was untested. |
| Work and reward | Pass | Player1 tier 1 closed 12 lines over 1,603 reports, 54.18% share, 2,600,568,000 share Coins. Player3 tier 12 closed 12 lines over 1,414 reports, 45.82%, 2,199,432,000 share Coins. Both matched pre-reward income calculations. The reveal amount is the separate Catch grant, 29.16B Mythic Golden Monkey and 11.664B Legendary Cloud Crane. Both records Radiant. |
| R35 | Partial | The sanctum clock had no open rare tier both before and after the two rare grants. The lobby legendary tier was open both immediately before and after. No RareSpawn or RareRested during payout. This does not test whether an already open sanctum clock stays open. |
| Radiant presentation | Pass, runtime observations | 1967×1124 and 687×660. Hidden for 15 and 12 frames, then visible for 30 and 29. Zero mixed, early, clipped, wrong gradient, overlap or TextFits failures. Swatch FFF7E6 → D2A452 at 65°. Observer drew no card. Multiplayer screenshots unavailable, so compact visual replay is separate. |

Detailed data in r243-spawn.json and r243-great.json. The server logged four warnings, zero errors. Each client logged one warning and 10 Roblox CoreGui guest errors. Distinct messages included “ContentId: rbxassetid://203785492 failed due to: Asset type does not match requested type”, “ConfigService: Failed to load config” for KillSwitch, Suspicion and LiveOps, and “GetBlockedUserIds can not be called for guests!”. No gameplay exceptions observed.
