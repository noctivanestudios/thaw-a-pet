# ANA-01 • First session in Studio

13 December 2026 · Rojo `90ba9a29` · [Timed event log and observations](results.json)

One new schema-v7 profile on the existing muted local 0/0 scratch place, Studio dev mock. The desktop viewport was 1967 × 1124. The same player kept the same profile throughout. Starter Heat was 10 and net radius was 7. No gear, currency, pet, time or stage shortcuts. No live purchases, external writes, server settings or account actions.

## ANA-01-AC1

The acceptance criterion in `design/features.json` requires a fresh journey through the second biome, Core Ice, trade and a test receipt. These rows follow the groups in `tools/sim/analytics_journey.luau`. They check the Studio server logs from gameplay. Other achievements, earned income and discoveries can appear between the expected events. The offline Lune fixture did not run inside Studio.

| Stage | Result | Observed in order |
| --- | --- | --- |
| 1. First ice | Pass | Spawned +0.0 s, IceTargeted +47.7, TraceStarted +53.6, TraceCompleted +65.0. |
| 2. First catch | Pass | NewSpecies moss_bun, Catch +15, PetCaught C, FirstPet +68.5. Title and achievement also logged. |
| 3. Second catch | Pass | NewSpecies reedling, Catch +16, PetCaught A, Milestone +20 and SecondPet +99.4. |
| 4. Escape | Pass | After catching lilynewt and sproutling, let a common runner escape. One CatchRefrozen with fields far,common. |
| 5. Purchase upgrade | Pass | Insufficient funds at 51. Later paid 100 from 474, then FirstUpgrade +267.4 and HeaterBought heatgun tier 2. |
| 6. Second biome | Pass | Amber gate 4/4, Zone sink 1,000 from 1,007, ZoneUnlocked amber, SecondZone +483.2. The character crossed to Z −659 at +487.0. |
| 7. Core Ice | Pass | CoreIceJoined, CoreIce +2,000, NewSpecies glowball_scarab, Catch +463, PetCaught rare C+, CoreIceRewarded, CoreIceEnd cracked. 836 reports across 21 lines, 100% share and 104.712 s from rise. [Result](r354reward.jpg) |
| 8. Trade | Untested | Requires two live participants. This Play session had only one. No synthetic trade, partner or event. |
| 9. QA receipt | Pass with separate recorder | One [Coin Pouch](r354items.jpg) and one PurchaseConfirmed after the coinsS retry. A separate coinsM recorder run verified IAP before PurchaseConfirmed, with no callbacks on failure or redelivery. |

**Partial overall.** All eight onboarding steps appeared exactly once in order. Trade and a single uninterrupted all-nine-stage sequence still need paired coverage. The second biome timestamp uses the server log relative to handoff. The same-second Spawned entry differs from the handoff attribute by less than one millisecond. This measures application emissions in Studio. Live AnalyticsService ingestion was outside scope.

## Reproduction and interpretation

- Follow the [first pointer](r354tap1.jpg) using scoped Studio virtual mouse input, dragging on [the projected seams](r354thaw1.jpg). Coordinates came from BeamQA. Walk and chase with Humanoid MoveTo and PathfindingService. Use the same method for the second catch. The first approach stalled at a pen wall and required a route retry. The character and analytics session stayed intact.
- [First catch](r354first.jpg) fell in the 61–180 s bucket. This is an assisted diagnostic run including tool latency, a route retry and screenshots. It does not estimate unaided onboarding speed. The first and second chases logged about 3.48 and 3.38 seconds respectively.
- Click Skip on [the tour](r354tour.jpg), try [Heat Gun](r354heater.jpg), and close the panel. Use BeamQA pointer driving for further thaws and normal chases for the third and fourth discoveries. Let the next runner refreeze. Visit the collector, buy Heat Gun through Upgrades and wait for 1,000 more earned coins.
- Walk to the [Amber gate](r354gate.jpg). Confirm the client reports an enabled prompt and 4/4 species. Use `ZonesQA:Invoke("prompt", "amber")` for real InputHoldBegin and InputHoldEnd on the barrier. The sign is cropped in the camera capture. The measurements include the prompt text, hold duration and server debit.
- Return to the crater. After the unattended natural event expired, use `coreIce("spawn", 1)` to start a separate event. The first BeamQA enter attempt from 16.3 studs failed. Move to 10.3 studs and run `tools/studio/core-pair.luau` with side 1 on the single client to [trace Core Ice](r354core.jpg). Progress comes from real RenderStepped pointer samples and server work.
- The natural Core rose at +300.3 s and expired untouched after 180.17 s. Its CoreIceEnd had zero participants and outcome faded. The separate QA-triggered event produced one end for one participant with outcome cracked.
- Run `PlayerData.failNextSaveForQA`, then `Purchases.simulateReceiptForQA` three times with one fixed synthetic ID and offer coinsS. The failed save returned `NotProcessedYet` and left zero grants, zero pending and no purchase event. Retry and duplicate both returned `PurchaseGranted` with one recorded purchase, one voucher, no outstanding grants and the same 2,470 coins. Open Items to check the replicated voucher.
- `src/server/Analytics.luau` calls the backend directly in `Analytics.voucher`, so the default Studio console lacks a voucher line. After the main log cutoff, attach an in-memory recorder using `Analytics.setBackend`, repeat with a distinct ID and coinsM, and restore the default backend. The three attempts produced cumulative event counts 0, 2 and 2. The voucher event recorded a balance of 2 because the profile still owned the first item. There was no Marketplace prompt.

## Diagnostics and cleanup

The server reached ready with 51 systems. Studio reported no require cycle. ConfigService reads were unavailable for KillSwitch, LiveOps and Suspicion in this scratch session. Both contexts logged an asset-type mismatch for 203785492. The two PlayerData save warnings were deliberate. Client assistant diagnostics came from an inspection before character readiness, the first out-of-range Core entry attempt, and Studio resetting the camera to Custom. The evidence file lists the exact warnings with the player name replaced.

Only the existing isolated scratch place entered Play. The two local audio guard scripts remained enabled. Client and server each had zero game audio sources at the checks. Both sessions were in Edit at teardown. The scratch source and editor-buffer comparisons matched 667/667 served scripts with only the two expected guard scripts extra. No place or preference was saved.
