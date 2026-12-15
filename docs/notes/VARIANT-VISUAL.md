# Variants are visual only (spec rev 122, 2026-12-05)

Owner input: `design/owner-input/2026-12-05-variant-visual-only.md` ("варіація пета не має впливати на те
скільки він приносить доходу. лише візуально"). Decisions: `design/DECISIONS.md` "spec revision 122".
Offline only (no Studio in this round).

## What changed

- `EconomyData.json` `variants` has no `income` field (were Normal 1, Frost 1.5, Golden 3, Crystal 8,
  Starfall 5). Chances, the comet-only `source` and every look are unchanged.
- `Config/Economy`: `VARIANT_INCOME` is replaced by `VARIANT_IDS` (a set of the five ids);
  `VARIANTS` / `COMET_VARIANTS` rows are `{ id, chance }`. `Data/Migrate` and the QA `grantPet` check
  a saved or requested `va` against `VARIANT_IDS`.
- `EconomyLogic.petIncome` = zone base x rarity x 2.5^(stars - 1) x Spark factor. Every income reader
  goes through it (server exhibit tick, catch reward = 15 s of income, Pets card "+x/s", exhibit rate,
  Show best, Keep best, Daily / VIP amounts, talents and huddles), so none needed its own change.
- Saves: no stored income cache exists (the Daily snapshot is in memory only), so no migration.
- Player text: none named a variant income (chips show only the variant name; the reveal card's line
  is the Spark one). Nothing removed.
- Sims: `economy_model.petIncome` ignores the variant (the variant is still rolled for notes, titles
  and the random stream); `variantExp` is gone.
- Economy: without the factor `economy_sim --check` failed (zone 2 6.8 min, zone 8 10.24 h). Prices are
  refitted to the rev 114 pacing (DECISIONS "spec revision 122"): Amber 1,300 and Thermal Blaster 600 by a
  probe, zones 3-8 and heaters 4-10 by the new `tools/sim/economy_refit.mjs --match <checkout before>`.
  Biomes.luau mirrors the zone prices. `--check` passes (zone 2 5.9 min ... zone 8 7.89 h).

## Studio note on prices

Amber now costs 1,300 Coins (barrier sign "Unlock: 1,300 Coins"), the Thermal Blaster 600. A Studio
profile that already owns Amber or the Blaster is unaffected; nothing is refunded (dev data only).

## Studio checklist (next batch; one pass, a few minutes)

1. Play (one player). In the command bar (server):
   `local QA = game.ServerStorage.QA; local uid = game.Players:GetPlayers()[1].UserId`
   `QA:Invoke("grantPet", uid, "pebbleback", 1, "normal", 1, 6)` and
   `QA:Invoke("grantPet", uid, "pebbleback", 1, "golden", 1, 6)` (two Pebbleback, Spark B, star 1).
2. Open Pets. The two cards show the same "+x/s" (the owner's screenshot had +1.5/s vs +4.8/s). Open
   each card's detail: the same own income line; the Golden one keeps its gold look and sparkle and the
   "Golden" chip.
3. Put both on show (or Show best): the exhibit focus card and the pedestal rate read the same for both.
4. Optional: `QA:Invoke("grantPet", uid, "pebbleback", 1, "crystal", 1, 6)` and a Starfall one: same
   "+x/s" again.
5. Console: no errors from `Migrate`, `QA` or `Exhibit` during the pass.
