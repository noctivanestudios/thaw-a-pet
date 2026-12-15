# Codex design review — 2026-12-03 (gpt-6-sol, medium effort, read-only)

Requested by the owner ("кодекс sol medium ... валідація логіки, економік, механік"). Inputs: owner sources in `design/owner-input/`, `design/CORE_LOOP.md`, `design/GAME_SPEC.md` rev 3, `design/features.json`, `EconomyData.json`, the sim and its report, rev 1 code. Codex ran `node tools/sim/economy_sim.mjs --check` (exit 0).

| # | Severity | Finding | Verified by Claude | Resolution |
|---|---|---|---|---|
| 1 | critical | Divine Sun costs 3.6Qa but Coins were capped at 1e15 (1Qa); Sanctuary Core needs heat 150,000 > Aurora Engine 100,000, so ordinary Core blocks (the Divine pool) were unreachable | yes: GAME_SPEC §3 vs §6, EconomyData heaters | rev 4: cap raised to 1e18; the sim now fails if any price reaches the cap |
| 2 | critical | Sim keeps collecting beyond the 500-pet cap; the spec had no way to free space | partly: the sim keeps only the best 14 pets (equivalent to releasing the rest), so pacing is unaffected, but the spec indeed had no release action | rev 4: bulk Release (R7, `PetRelease`, PET-01-AC3); sim comment states the assumption; evolution not simulated (conservative) |
| 3 | major | Sim omits evolution, re-freezes, failed chases, Core Ice, comets and the ×40 speed cap | yes | speed cap and Coins cap added to the sim; the rest stays out of the active-play model and is stated in `docs/ECONOMY_SIM.md`; catch failures are measured in the phone test (CAT-02) |
| 4 | major | Re-freeze / disconnect / expiry could duplicate or reroll a visible prize | yes: R19 said "releases the prize back to the zone pool" | rev 4: R20 prize lifecycle (one id, one terminal outcome, spawn re-rolls only at crack); CAT-01-AC4 |
| 5 | major | Teleport catches and barrier bypass not covered by a precise server rule | yes | rev 4: R21 per-tick displacement and area checks; CAT-01-AC5 |
| 6 | major | Rev 1 code (3 free slots, biome mult, `heat`, schema v1) incompatible with rev 3 | yes, known migration work | scheduled with the systems migration (schema v2 and readers in one tested change) |
| 7 | minor | FTUE said 3 starters fill a 4-slot exhibit by 45 s | yes | rev 4: starters fill 3 of 4 by ~30 s, first shared catch fills slot 4 by ~45 s |
| 8 | minor | Pay-to-win: all passes reach zone 2 in 2.5 min and zone 8 in 4.3 h vs 5.3 min / 8.7 h free | yes, already flagged | stays an owner decision (`design/CORE_LOOP.md` §9) |
| 9 | minor | Spec additions beyond the owner text (500 cap, Ember heat waiver, album bonuses, stamps) affect progression | noted | listed for the owner in `design/DECISIONS.md`; the sim does not depend on them |

Not changed: rev 1 `Biomes.luau` comment ("3,000 studs apart") is being replaced by the connected-world rework in progress.
