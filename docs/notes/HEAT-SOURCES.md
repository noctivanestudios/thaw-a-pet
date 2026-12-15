# Heat sources (spec rev 90)

Owner 2026-12-05: Heat is the player's power, from many sources, not only the next heater; Beam Width
becomes Thaw Speed. All numbers are provisional (agent's), checked by
`node tools/sim/economy_sim.mjs --check` (G1–G6). Spec: GAME_SPEC R18, §3 Heat. Decision:
`design/DECISIONS.md` 2026-12-05 rev 90.

## Formula

Heat = floor(heater heat × (1 + bonus)); bonus = min(+100 %, pets + research).

| Source | Counts when | Value | Cap |
|---|---|---|---|
| Heater (12 tiers) | equipped (the profile's tier) | 10, 30, 100, 300, 1K, 3K, 10K, 30K, 100K, 300K, 1M, 3M | – |
| Heat talents (7 species) | the pet is on show (not offered in a trade) | +5 % a unit (Epic 1 … Divine 6 units, × stars) | pets +80 % |
| Heat huddles (3) | every member follows | Burrow Buddies +15 % (Birch), Hearth Kin +35 % (Forge), Skyfire +40 % (Forge) | pets +80 % |
| Bestiary research | bought level 0–4 | +5 % a level (+20 % at L4) | total +100 % |
| Paid boosts, weather, Overdrive, vents, Thaw Speed | never | melt speed only (R14) | – |

Heat talents: Starback Boar, Anvil Bull, Ember Ram, Cinder Griffin, Lantern Salamander, Star Mammoth,
Halo Unicorn (one or two taken from each other kind).

## Needs, full speed and the caps

A class needs zone base × 1, 1.5, 5, 15, 50 (Small … Core) and thaws in its class time at zone base ×
1, 3, 10, 25, 50 (the rev 89 need). Between the two it melts at (Heat ÷ full)^0.6.

- Without a bonus every class needs the same heater as in rev 89 (tested for all 38 zone classes).
- Heaters climb ×3 to ×3.33, so any total cap under +200 % keeps zone k's Small behind heater k: no
  zone opens without its own heater, at any bonus.
- First heater per class, 38 zone classes: at +20 % and +35 % none opens early; at +50 % 23 open one
  heater early (every Medium and Titan, half the Large and Core); at +70 % to +100 % 30 do (never a
  Small, never two heaters).
- Research alone (+20 %) opens nothing early; with Burrow Buddies (+15 %) and one Mythic Heat talent
  (+15 %) a player reaches +50 %.

## Free player: when each class opens (median of 200 runs)

Before = rev 89 code and data; after = rev 90 (research bought by the play model, heaters 10–12 dearer: 13T, 750T, 5.4Qa).

| Zone | Small | Medium | Large | Titan | Core |
|---|---|---|---|---|---|
| Birch | 0 → 0 | 0.8 → 0.8 min | 2.9 → 2.9 min | – | – |
| Amber | 6.0 → 6.0 min | 6.0 → 6.0 min | 9.9 → 9.8 min | 25.5 → 26.0 min | 51.2 → 51.8 min |
| Coral | 16.0 → 15.9 min | 16.0 → 15.9 min | 25.5 → 26.0 min | 51.2 → 51.8 min | 99.7 → 101.1 min |
| Pine | 34.7 → 35.1 min | 34.7 → 35.1 min | 51.2 → 51.8 min | 99.7 → 101.1 min | 2.85 → 2.83 h |
| Forge | 66.6 → 68.6 min | 66.6 → 68.6 min | 99.7 → 101.1 min | 2.85 → 2.83 h | 5.86 → 5.97 h |
| Grotto | 2.16 → 2.19 h | 2.16 → 2.19 h | 2.85 → 2.83 h | 5.86 → 5.97 h | 12.46 → 13.22 h |
| Polar | 3.97 → 3.94 h | 3.97 → 3.94 h | 5.86 → 5.97 h | 12.46 → 13.22 h | never |
| Sanctum | 8.08 → 8.26 h | 8.08 → 8.26 h | 12.46 → 13.22 h | never | never |

Research L1 6.5 min, L2 21.9 min, L3 49.8 min, L4 2.10 h (before: the model bought none). Free Heat
bonus at 20 h: +25 % median (research +20 %, pets +5 %), so the free player opens no class early
(142 of 1.58M catches) and thaws about 14 % faster; early classes are for players who build a Heat
team. The 13.22 h classes wait for the Solar Forge (13T, was 11T; G4).

## Checks

- G6 (`economy_sim --check`): static (no zone without its heater at the cap, at most one heater
  early, rev 89 heaters without a bonus) and dynamic (200 free runs: 0 catches in a zone without its
  heater).
- G4: the bonus speeds the melt up to ×1.52, so the ×24 stress tail grew (5/2000 runs over the 2^53
  wallet clamp, rev 89 3/2000); heaters 10–12 at 13T, 750T, 5.4Qa (were 11T, 500T, 3.6Qa) bring it back (2/2000, p99 5.1–5.3e15).
- Luau: `tests/Heat.spec` (formula, caps, sources, counted state, R18 with a bonus, badge and
  Bestiary texts, heater kept), `tests/Upgrades.spec` (card texts), `tests/PetMetaEngine.spec`
  (server `Systems/Heat`, Studio Play).

## Left for the owner

- Products named after heat that mean thaw speed (not renamed, approval boundary): "Double Heat"
  (pass), "Heat Rush" (15 min product) and its HUD chip "Heat Rush %s".
- Rev 91: the HUD Heat counter beside the Coins pill (§8; `HudLayout.stats`, `HeatLogic.hudText`,
  tests/HeatHud.spec) shows the snapshot's `heat` in the badge's format. The boost chips now draw a
  boost icon, so the flame means the player's Heat only; the product names above are unchanged.
