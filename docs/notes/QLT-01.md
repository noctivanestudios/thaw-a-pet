# QLT-01 notes: Spark server core (code and unit tests; Studio check pending)

Spec rev 39 (R26, R9, R20, §3 Spark, §5). Feature status in `design/features.json` is unchanged:
`game-plan.mjs start QLT-01` refuses because PET-01 and PET-02 are still `todo` in the plan (their
code is in). The lead runs `start` / `done` after the Studio engine tests.

## What exists now

- `src/shared/Logic/SparkLogic.luau` (pure): the roll (one `NextInteger(1, 10000)` draw, first grade
  whose cumulative weight reaches it), letters, income factors, `best` (evolution), `noteBest`
  (album best, never lowered), `countCatch` (`stats.byGrade`) and `repairProfile` (load repair).
- `src/shared/Config/EconomyData.json` `spark`: letters, weights, factors, default 5 (C+).
- Income: `EconomyLogic.petIncome` multiplies by `SparkLogic.factor(sk)` (x1 without a grade), so
  exhibit income, catch Coins (`Rewards.coinsFor`, now with the prize's `sk`) and every panel follow.
- Roll: `Ice.spawnBlock` gives a roll without a grade its one draw from a dedicated `Random` (no other
  input) and sets the block attribute `Spark` (display only). Every block passes there (zone slots,
  Embers, Core Ice, QA). A re-frozen block reuses its prize's roll, so nothing rerolls.
- Records: `Pets` `newRecord` stores `sk` (a grant without one gets C+: Starter Pack, QA default);
  `Pets.noteBest` raises `album[sp].b` on every grant and evolution and logs `SparkBest` when an
  earlier best is beaten; `Rewards.grant` counts `stats.byGrade` and adds the letter to `PetCaught`.
- Evolution: `PetLogic.planEvolve` result `sk` = the best of the three (a missing one counts as C+).
- Save data (additive, `Migrate.CURRENT` stays 2): `Template` types `sk`, `album[sp].b`,
  `stats.byGrade = {}`; `Migrate.sanitize` calls `SparkLogic.repairProfile`.
- Pens: `ExhibitLogic.descriptor` appends `:sk` when the record has a grade (old 5-field descriptors
  still parse), so the pen's income text equals the server's.
- QA (Studio + allowlist): `grantPet(userId, sp, sz?, va?, stars?, grade?)`,
  `thawBlock(userId, classId, rarity?, distance?, grade?)`, `blocks` lists `sk`.
- `tools/sim/lune_env.luau` mounts `src/server` and a RunService stub (not running, not Studio), so
  `Data/Migrate` and the Data, Guard, Ice01 and Purchases specs run offline.

## Decisions taken here (open to override)

- The grade is drawn in `Ice.spawnBlock`, not in `IceLogic.rollClass`, so seeded zone rolls and the
  tests that pin them are unchanged and one code path covers every block kind.
- A record without a grade earns x1 in `petIncome`; profiles never hold one after load (C+).
- On load, `album[sp].b` is filled only when it is missing or invalid; a valid best is never changed.
- `SparkBest` fires only when a catch beats an existing best, not on a species' first pet.

## Evidence

- `node tools/rbx-check.mjs`: PASS (format, selene + luau-lsp 0 errors, Rojo build).
- `lune run tools/sim/run_specs.luau Spark.spec`: 7 passed, 2 skipped (engine). AC1: 1e6 seeded rolls,
  chi-square 3.11 (df 8), 97 S+, every share within 0.15 %, exact bounds, mean x1.027155.
- Offline sweep of all specs: 126 passed after vs 80 before; no test fails that passed before.
- Studio suite after the merge (6193c07): 338 passed, 4 failed, 1 skipped. Causes and fixes:
  - Spark.spec AC3 engine: the remote-name check matched "grade" inside "BuyUpgrade"; it now matches
    whole CamelCase words (spark, grade, sk).
  - ARC-01-AC1 "expected 43, got 44": not a seeded-stream shift (the grade already comes from its own
    `Random` after the seed draw), but catch Coins carry the prize's random grade (R26: income x
    factor, catch Coins = 15 s of income). The test now spawns its blocks with grade C (x1.00), so the
    pre-ARC-01 Coins formula holds exactly, and asserts the record keeps sk 4.
  - PET-02-AC1: the x2.5 star check compared a C+ record with a grade-less "before"; both sides now
    carry the record's grade.
  - EXH-01 engine: the three 1/2/4 Coins/s pets were granted without a grade (C+, x1.03); they are
    now grade C, so 7 Coins/s and 420 per minute stay exact.
  - Studio suite with these fixes (Play, LiveDevData dev store): 343 passed, 0 failed, 1 skipped
    (SHP-01-AC2, placeholder product ids).

## Open

- Old pets earn x1.03 after load (C+, spec §5 and DECISIONS: "Existing pets get C+, the median
  grade"). If old pets must earn exactly as before, the owner has to change that rule (for example
  default C = x1.00); that is `spark.default` plus the specs and comments that pin 5.
- QLT-02: `PetInfo` derives the size bonus from `petIncome(rec) / petIncome(size 1)`; with a grade on
  `rec` the Spark factor would leak into that percentage (that file is outside QLT-01).
- QLT-02 needs: `PetRecord.sk` (replicated with the pets), `album[sp].b`, `stats.byGrade`, the block
  attribute `Spark` and the pen descriptor's 6th field.
- ECO-02 reads `EconomyData.json` `spark` for the sim; if it added its own `spark` block, keep one.
