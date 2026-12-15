# UPG-01 notes (phase 1: code and unit tests, no Studio)

Branch `upg-01` (from `ice-01`). Feature status in `design/features.json` is unchanged (the lead runs
`game-plan.mjs`).

## What exists

- `src/shared/Logic/UpgradeLogic.luau`: five tracks (heater 1..12, beam 0..20, boots 0..30, net 0..30,
  slot 0..6), `check` / `apply` / `price` / `sku` / `card`. All numbers through `EconomyLogic` from
  `EconomyData.json`.
- `EconomyLogic`: `heater(tier)`, `nextHeaterCost`, `gearCost(track, level)`, `thawTime` (R14, same
  formula as `tools/sim/economy_sim.mjs`).
- `Config/Economy.luau`: Beam and slot constants now read `EconomyData.json` (4 free slots, prices
  400..30M, 6 purchases, max 14). Before, it held rev 1 values (3 free, 150..4.5M, 7 purchases).
- `src/server/Systems/Upgrades.luau`: the only purchase path (`BuyUpgrade` remote, rate 4/s burst 6;
  ExhibitAction `buySlot` delegates to it). QA commands `setUpgrade(userId, kind, level)` and
  `buyUpgrade(userId, kind)`.
- `src/shared/HeaterModels.luau` + `src/server/Systems/HeaterTool.luau`: one part-built heater per
  tier, held as a Tool, re-equipped on spawn and purchase.
- `src/client/Controllers/UpgradesController.luau`: the Upgrades panel (registered with
  `HudController.registerPanel`, opened by the existing rail button; HudController not edited).
- `tests/Upgrades.spec.luau`: 7 unit tests + 1 engine test (skips without Play).

## Decisions (not in the spec)

1. **`BuyUpgrade(kind, level?)`**: an optional second argument names the level being bought; a
   different value is refused as `stale` (quiet). A double tap can no longer buy two levels. The spec
   lists `BuyUpgrade(kind)`; the argument is optional, so that form still works. The registry entry
   `UpgradeBuy` (unused) was renamed to `BuyUpgrade` to match §4.
2. **Held heater = a real `Tool`** (CanBeDropped false, ManualActivationOnly true). That gives the
   default hold pose for "held tool" (AC3). The client hides the Backpack CoreGui: the heater is the
   only Tool, and a hotbar would sit bottom-centre and let players unequip it. The server also
   re-equips on `Unequipped`.
3. **Grip space**: the nozzle points along -Z of `Handle` with an identity `Tool.Grip`. A `Tip`
   attachment marks the nozzle, and the Tool carries `BeamColor` / `HeaterTier` / `HeaterId`.
   HTR-01 refines the 12 looks in the same data table.
4. **Refusal reasons**: unknown kind -> `option`; max -> `max level`; short -> `not enough coins`
   (the same text Wallet returns). New toasts are in `UiText.reason`.
5. **Slot purchases** have one path (`Upgrades.buy(player, "slot")`). Exhibit keeps its action and
   calls `Exhibit.buySlot`, which Upgrades sets at start. The analytics sku is now the slot number
   (`slot5`). The old code was off by one with 4 free slots.
6. **No migration**: `heater/beam/boots/net/slotsBought` already exist in schema v2, and `sanitize`
   clamps heater to 1..12. `UpgradeLogic.level` reads `slotsBought` above 6 (rev 1 dev saves) as 6.

## Spec gaps and mismatches

- **R14 vs the running thaw** (lead, `Systems/Ice`): `Ice.speedFor` still uses the rev 1 curve
  `1 + 0.18 x (tier - 1)`, so a Heat Gun thaws only 1.18x faster in game, while R14 / the sim make
  it ~1.9x on a zone 1 Small. R14 time also ignores seam length, which R3 sets per rarity. Hook:
  `rateFor(player, block) = totalSeamLength(block) / EconomyLogic.thawTime(block.cls, block.heat,
  EconomyLogic.heater(profile.heater).heat, profile.beam, perks)` (then decide the re-freeze x2 and
  thickness), plus the same change in `Sync.snapshot.speed` and the BeamController prediction.
- **Beam origin** (lead, `BeamController.showBeam`): it uses the hand and a fixed colour. Hook:
  `HeaterTool` Tool `Handle.Tip` attachment + Tool attribute `BeamColor`.
- GAME_SPEC §5 says `slotsBought: 0..7`. R7 + EconomyData give 0..6 (4 free + 6 = 10).
- §8 asks for a Wide Beam / Double Heat comparison on the Upgrades screen. It is left for SHP-02
  (passes), not in the UPG-01 ACs.
- AC3 heat badge: `IceController` already re-colours every badge on each state sync. A purchase
  calls `Sync.markDirty`, so no hook is needed.

## Studio phase (exact steps)

0. `rojo serve`. In Edit, run `require(game.ServerStorage.Tests.TestRunner).run(game.ServerStorage.Tests)`.
   Expected: Upgrades.spec 7 pass, 1 skip. In Play (server), run
   `require(game.ServerStorage.Tests.TestRunner).run(game.ServerStorage.Tests)`, or QA `runTests`.
   Expected: the engine test passes.
1. **AC2**: in Play, QA `setCoins(uid, 59)`, then `buyUpgrade(uid, "boots")` -> `false, "not enough coins"`;
   `buyUpgrade(uid, "x")` -> `false, "option"`. Coins stay 59 (`state(uid)`).
2. **AC4** (numbers from spec rev 100, Speed 0-48 at 16 + 1 x level, prices 60 then 96): QA
   `reset(uid)`, `setCoins(uid, 156)`. Open Upgrades. The Speed card reads
   "Walk speed 16.0 -> 17.0 studs/s" (screenshot). Buy it: the card reads "17.0 -> 18.0". Buy it
   again. Server `Humanoid.WalkSpeed` should be 18. Reset the character (Health 0). After the
   respawn it should still be 18. Then `setUpgrade(uid, "boots", 48)`: the card reads
   "Walk speed 64.0 studs/s (max)" with MAX. `setCoins(uid, 1e12)`, tap MAX: you get the toast
   "Already at the maximum level." and Coins do not change.
3. **AC3**: two-player local server (or robloxstudio-qa `multiplayer_playtest`). P1: `setCoins(p1, 100)`.
   A zone 1 Medium chip should be red ("Medium: Needs 15 Heat", spec rev 90). Buy the Heater card. Check that the
   server `p1.Character.Heater:GetAttribute("HeaterId") == "heatgun"` and that the same Tool is
   visible on client 2 (screenshot from P2's view). The Medium chip on P1 turns green ("Thawable").
4. **Look**: screenshot the held heater (the nozzle should point forward in the hold pose; if not,
   set `Tool.Grip`) and all 12 tiers via `setUpgrade(uid, "heater", n)`. Run the panel device check
   (Galaxy A06, iPhone 17 Pro, iPad 10th) for card fit, scrolling, 44 px targets and no hotbar.
