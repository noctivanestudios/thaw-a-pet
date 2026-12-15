# R256 · Profile v7 review routing and duplicate detection · 2026-12-13

**Blocking finding.** One duplicate transfer counted twice for its recipient on `8b3f3b65`. Both copies were frozen, but the receiver accrued two cases and reached Watch. The 95 passing engine cases do not cover this interaction.

## High · SAFE-07-AC3 duplicate signal and case

Reproduced once in one seeded run, with three negative Studio guests in the same 0/0 Mock server. A = −2, B = −1, C = −3. No real accounts, live data or outside delivery were involved.

1. Enable the Studio-only Suspicion test mode with effects and no store port. Confirm the mode is memory. Connect an isolated memory AdminAudit port to AdminInbox. Use TradeEngine's QA setup for each pair (requests and paid trading enabled for test guests, six studs apart, reset test pacing).
2. Grant A a normal Birchling Fawn. Keep a deep copy at hop zero. Trade A → B with the actual Trade invite, respond, offer, ready and double confirm methods. Wait for settlement and verify that B alone holds hop one.
3. Install the original hop-zero record under its original UID in C's Mock profile. Sync the test inventory. Trade C → A while B holds the other copy. Both ledgers say committed. PetReg.transfer identified A → B and C → A from the actual ledger records.
4. Expect one incident, with both copies contained. Instead, the receiver A recorded two pet.dupe signals and two cases, score 49.99, tier watch. B and C recorded zero signals. Both active holders had a pet.dupe freeze under c1. The audit then showed a second attempt against *each* holder under c2 refused with “already under review”. The case mismatch matters for review processing even though both copies remained contained.

Likely source in this build — `PetRegistry.note` detects the other guest at line 100 and also queues the same hop at line 111. The conflict callback reports at line 60. Both paths reach `AdminInbox` line 351 where the signal is counted. Regression should prove that the same UID and transfer produce one signal and one case without suppressing a separate transfer. This setup neither exercised an offline duplicate holder nor verified a published admin case view.

## Other results

| Scope | Result | Measured evidence |
| --- | --- | --- |
| SAFE-06-AC2 freeze after pending saves | Pass | In Trade.env.onStep at pendingSaved, both active records **and** both LastSavedData records carried the trade ID. The offered pet was trade locked. Sent a valid review via PlayerData.sendReview to A and kept execution at this point for 470 ms. The original copy remained unfrozen, both pending IDs remained and AdminInbox handled count was zero. After the committed decision and both applications, B alone owned the pet with one hop and the correct staff case. Resending to A resulted in one handled message, one B audit application, no A review ID and one B review ID. |
| SAFE-06-AC3 offline Mock | Pass for the session gap | A one-use wrapper on the **Mock** StartSessionAsync method delayed C's reload after session release. Before sending, PlayerData and the Mock active-session table contained no C profile. Mock GetAsync returned the pet with no Session. Sent the same message twice through PlayerData.sendReview, then used the original load and inbox paths. One application and one review ID persisted across another reload. The wrapper restored the original method. This verifies a closed profile in the same server, not separate jobs. |
| SAFE-06-AC4 release text | Partial | On B, PetsQA release and a repeated selection both said “Under review” with zero selected. Evolve still showed “Locked pets can't evolve. Unlock it first.” This is misleading for a staff hold. |
| SAFE-06-AC4 trade picker | Runtime pass, screenshot pending | Roblox VirtualInput clicked B's Mine1 in the actual trade window. The matching UID had Interactable false, visible 107.5 × 107.5 grey overlay, transparency 0.38, lock loop 12.5 × 13.75 and body 20 × 13.75. Guest captures returned placeholders or “Failed to load texture rbxtemp://237”. |
| SAFE-07-AC2 and related suites | Pass | QA.runTests via the active server ran Freeze 4, PetReg 5, TradeJournal 32, Data 15, Catalog 11 and PetAnim 28. No failures or skips. No dedicated Provenance.spec was present. |
| Forge Kilncoil | Runtime pass | Catalog and PetAnim passed the flyer, Titan and articulated drum checks. Its collection tile, larger detail and trade preview each contained 40 parts with six spindles and three rudder components. The name fit. No pixel-level assessment. |

## Isolation and diagnostics

The original scratch matched 640/640 managed sources and editor buffers before and after the run, including six unrelated served hashes previously documented in R255. Rojo files and the owner place were untouched. All three clients and server reported zero playing or game audio sources. The server had zero errors and four warnings. Each guest reported one warning and ten Roblox CoreGui errors, all “GetBlockedUserIds can not be called for guests!” Warning text was not retained. The temporary multiplayer group stopped, both existing instances returned in Edit inventory and the restored silent guard source and editor hashes were 1053756795. No new place or persistent data. See [machine-readable results](results.json) for the ordered probes. Only QA documentation changed on this branch. Static build, full discovery, published services and independent review remain outside this targeted run.
