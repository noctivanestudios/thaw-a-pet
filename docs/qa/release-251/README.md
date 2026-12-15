# R250–252 · Release verification on local Studio profiles

The owner place stayed in Edit. Both existing windows matched all 629 managed source texts and editor buffers before each run. Only the local place had the two expected silence scripts. Solo Play ran on the local 0/0 scratch with LiveDevData unset, ProfileStore.Mock and no real purchases or prompts. The guard blocked all 62 sound roles. The closing client and server samples contained zero game audio sources and zero playing sources. Each run ended in Edit, with all managed scratch sources and buffers still matching.

[Recorded test results, profile differences and UI samples](results.json) omit personal display names. All tests below used the Studio QA runner and a named local QA profile unless indicated. Supplemental server probes ran in disposable Play scripts so that they shared the game's module state. The probes were destroyed after each check.

## Release criteria

| Gate | Verdict | Evidence |
|---|---|---|
| ZON-03 AC1 | Current rules pass, historical examples stale | R250 Achievements.spec 20/20. The 61 rows include 36 carried IDs. Current Birch, Polar and Sanctuary note values are 20, 24B and 720B. Pine uses five night species with legacy four-species credit. |
| ZON-03 AC2 | Pass at server reward boundary | R250 AchievementsEngine 5/5. The version 3 fixture actually migrates to version 6 despite the test title. Birch 3/5 completes on the second catch. The suite checks prior completion, refusal, migration and no direct remote completion. Supplemental checks below. Fixture isolation is tracked separately. |
| ZON-03 AC3 | Current ID and amount check passed | `node --test --test-name-pattern=ZON-03-AC3 tools/sim/economy_model.test.mjs` passed 1/1. The 36 IDs match, with current totals 60 / 1,680 / 52K / 2.4M / 190M / 5.5B / 144B / 4.32T. The older AC totals are obsolete. The prior standard simulation is in [joint204](../dec12-184/thaw/joint204.md). No full economy rerun in this audit. |
| SHP-03 AC1 | Solo pass, independent recipient pending | R250 ShopEngine 4 passed, 1 two-player skip. VouchersEngine 9/9. Live client observations below. |
| OVH-05 AC1–2 | Existing three-player engine evidence | [R235](../dec12-184/skills/r235-multi.json) recorded 8/8 OverheatEngine with zero reported drift, including both OVH-05 cases. The test file was unchanged between 983b3a2e and a5856ae0. |
| SAFE-01 | Solo checks pass on R252, full gate pending | See the security table. Four tests require two named players and the final gate reports those missing cases. |

### R250 server rewards and Festival

Under a reset mock profile with test zones unlocked, the probe called Rewards.grant on server-created Titan and shell prize inputs, Pets.evolve on three 1-star pets, and Exhibit.autoFill to reach 4/4. These checks begin after the crack. Each target row fired AchievementDone once in its first batch, with one grouped toast per batch. Amber Geode and Birch Stump were granted. Coral shell paid 13,000 and Amber star2 paid 560. Repeating each action produced no duplicate completion, reward or toast. The reset snapshot was clean.

The server QA hook granted two mock Festival vouchers. Vouchers.use spent them, leaving 2 → 1 → 0 in stock. Their effects expired at t₀ + 900 and t₀ + 1,800 seconds. Coin multipliers were 1 → 2 → 2 and exhibit multipliers 1.03 → 2.06 → 2.06. The starting 3% was residue from the achievement suite, traced below. The live HUD showed the expected shortened display name and 14:58 then 29:56. Both labels fit. The effect was reset. Prior [shop518](../dec12-184/shop518-tests-complete.json) likewise skipped the second-player extension check.

### Scope of OVH-05 evidence

R235 verified helper-only drop, a four-second cooldown, takeover after the owner overheated, independent capacities and no early shared burst. Three Core tracers with a tier 12 heater used all three mode requests. Five simulated seconds of off-line samples went through the real server trace handlers with a replenished test bank. The block stayed fair with Normal speed, no meter and no off-line credit. Valid partial work was counted without qualifying for a reward. Prior phone and desktop Core captures showed no mode strip at starter Heat. No simultaneous tier-12 HUD comparison was available.

## Achievement fixture isolation

In each repetition, reset the solo mock, let it settle, run AchievementsEngine.spec, then compare the profile recursively after more than the five-second achievement sweep. Ignore clock-only changes in lastSeen, collector.lastAt and stats.playSeconds. Each suite returned 5/5, even when its cleanup left state behind.

| Build | Observed behavior |
|---|---|
| R250 a5856ae0 | With pets and album empty, three completed Coral huddles remained at +0.7 s. The next sweep granted gen.huddle and petBed. Exhibit income stayed at 1.03. |
| R251 8091cd41 | Huddles and achievement residue cleared. At +6.317 s, income remained 1.03. Album.bonus was 0.03, with zone5:coral and zone10:coral claimed. A separate +5.55 s comparison also detected ftue.firstPetAt and ftue.step. |
| R252 f76ecaaf | Three post-sweep runs restored huddles, milestones, FTUE and exhibit multiplier 1.00. Two of three still changed collector.stored. Run three went from 0 to 1.0010779 at +5.550 s, while run two stayed at 0. The first recorded only changed paths. |

**Open QA issue, medium.** The collector can accrue against the temporary exhibit during the one-second income tick. Preserve the collector with the fixture and refresh the replicated balance after cleanup. This affects isolation between tests. No production profile was exercised.

## Guard and contract regression

| Build | Suite | Passed | Failed | Skipped |
|---|---|---:|---:|---:|
| 8091cd41 | Guard | 6 | 0 | 0 |
| 8091cd41 | SecurityContract in Play | 7 | 0 | 15 |
| 8091cd41 | SecurityContract using Lune DOM | 22 | 0 | 0 |
| 8091cd41 | SecurityFuzz solo | 7 | 7 | 0 |
| f76ecaaf | SecurityFuzz solo | 9 | 5 | 0 |

`lune run tools/sim/run_specs.luau --dom SecurityContract.spec` covered the source-read and unregistered-Guard tests that skip in Play. R251's two unexpected solo failures were `expected 35, got 36` and `expected , got HuddleBase arg1 nil: 1 client notices` followed by similar huddle notice mismatches. The independent contract checks already expected a notice. Both failures cleared in R252.

As specified by the [SAFE-01 test brief](../../reviews/SAFE-01-tests-brief.md), the full solo run intentionally reports failures when a second QA participant is missing. Four cases returned `ServerStorage.TestsSubset.SecurityFuzz.spec:732: name both QA participants in an isolated two-player run`. The completeness check returned `expected , got functions, fixtures, trade, floodOther`. Only one local scratch window was available. No additional Studio process was started. The two-player trade correction remains unverified.

### Runtime diagnostics

The local configuration service was unavailable and asset 203785492 reported a type mismatch. The rejection tests deliberately triggered the unpaid Birch milestone warning, voucher price warning and a failed mock save. A first direct QA read on R250 had no game-side profile in the command context. Repeating it in a temporary server script returned the actual loaded state. No managed source was changed in Studio.
