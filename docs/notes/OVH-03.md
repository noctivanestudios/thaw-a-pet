# OVH-03 notes: tool stats, part C (code, offline tests and sims; Studio pending)

GAME_SPEC R44, R36, R37, R38, §3 Overheat and tool power, §3 Talents / Huddles / Follower skills, §4
Upgrades, §5 Data, §6, §12 sinks; spec rev 106, rev 109, **rev 118** (this build). Build rounds
2026-12-05/06, OVH-03 agent, branch `worktree-agent-a8979dd4918e2bc17`; paused once (WIP 7bf308c), resumed
2026-12-06 on main 5f5b83f (Integration 5), offline, no Studio. Plan status unchanged (the coordinator runs
`game-plan.mjs`).

## What was built

- **Config.** `EconomyData.json`: `tool` (rows, max 7, opens Amber, steps Cooling 0.05 / Overheat Limit
  0.1 / Precision 0.04, the 7 prices, the 7 opening zones); `talents.steps` and `talents.caps` gain the six
  tool kinds (§3: 5 / 8 / 4 / 8 / 10 / 8 %, caps 40 / 60 / 20 / 40 / 60 / 50 %); `skills.frostAura`
  (coolStep 0.04, radius 20). `overheat.petCaps` stays (main's `OverheatLogic.stats` reads it); a spec
  checks it equals the tool kinds' `talents.caps`. `Config/Talents`: the six tool kinds, `Talents.TOOL`, the
  rev 106 species (45 talents). `Config/Abilities`: `frostAura` on Walrus Pup and Beluga (13 skill
  species). `PetMeta/Huddles`: Pond Pals Precision, Tide Pool Overheat limit, Shell Club Cooling.
- **Pure.** `Logic/ToolStatsLogic` (new, rev 118): `ROWS`, `ROW_MAX`, `ROWS_OPEN`, `KIND`, `ROW_STAT`,
  `rowLevel`, `rowShare`, `rowPrice`, `rowZone`, `fromSources({ totals, levels, aura })` -> 
  `OverheatLogic.stats({ pets, rows, aura })` (pets' caps, Frost aura up to `auraCap`, the rows, the total
  caps). `Logic/OverheatLogic` is byte for byte main's (another agent owns it). `Logic/UpgradeLogic`: the
  three rows as tracks (sink `Tool`, sku `<row><n>`), price and zone gate per level, `hidden` before Amber,
  `isToolRow`; the row line is the row's own share ("+0% -> +5%"), no note. `Logic/BonusLogic`:
  `frostAura` skill values and line, `frostOf`, `frostNear` (strongest within the radius); tool kinds give
  no Perks modifier. `Logic/BonusText`: tool kind names, no sign for the share kinds ("Recovery 8%").
  `Logic/SkillFxLogic`: `auraZone`, `FROST_COLOR`, `frostRadius`, `frostZone`.
- **Server.** `Systems/Bonuses`: `toolStats(player)` (profile rows + tool-kind totals + the strongest Frost
  aura near the player by `Movement.lastValid`), `frostNear`, the `Frost` player attribute,
  `Overheat.setStatsSource(Bonuses.toolStats)` in `start` (the only line touching the overheat system).
  `Systems/Upgrades`: a tool row purchase saves at once (like follow slots). `Data/Template` +
  `Data/Migrate.sanitize`: `cooling`, `capacity`, `precision` 0 by default, clamped to whole 0..7 (no
  version bump: Reconcile fills them). `Systems/Sync`: the three levels in the snapshot.
  `Analytics.SINKS.Tool` (16 of 20 economy types).
- **Client.** `UpgradesController`: a card is hidden while `card.hidden` (no gap: the list skips it); an
  empty note (heater, Thaw Speed, the tool rows) is hidden so it adds no line or padding; the locked row
  keeps the follow slots' look ("Opens in <zone>", no button, no price). `SkillFxController`: Hearth and
  Frost aura share one aura path (glow under the follower, faint reach ring round the owner, nearest 3
  owners, none in Thaw focus, Low effects flat and steady); Frost aura is cold blue at 20 studs.
- **Sims.** `economy_model.mjs` / `economy_sim.mjs`: the power modes replace the rev 39 Overdrive model,
  overheats at trace_sim's measured rates (novice hand gated, steady reported), the tool rows under the
  minor purchase policy, the Tool sink share and per-zone overheat losses, an Overdrive-everywhere
  profile (reported). `economy_refit.mjs`: `--ovh` (fit the gate model with overheats and rows) and
  `--tool-share` (rows follow their draft rule while fitting).

## Economy (OVH-03-AC6)

`node tools/sim/economy_sim.mjs --check` (200 seeds, novice hand gated, rates from `trace_sim --check`
on this branch): **PASSED**, G1 10/10, Daily worst 0.755 (ceiling 0.83), no gate failure. Prices unchanged
(the rev 106 drafts); `docs/ECONOMY_SIM.md` regenerated.

| Free (g), medians | Zone 2 | 3 | 4 | 5 | 6 | 7 | 8 |
|---|---|---|---|---|---|---|---|
| main 5f5b83f | 5.9 min | 15.2 min | 33.7 min | 63.1 min | 117.1 min | 3.82 h | 7.89 h |
| this branch | 5.9 min | 16.1 min | 35.8 min | 67.7 min | 2.13 h | 4.01 h | 8.16 h |
| this branch, rows not bought | 5.9 min | 15.2 min | 33.8 min | 62.8 min | 116.9 min | 3.72 h | 7.82 h |

- **Stat curves (rows, per level, 7 levels):** Cooling +5 % (to +35 %), Overheat Limit +10 % (to +70 %),
  Precision +4 % (to +28 %). Pets' caps 40 / 60 / 20 / 40 / 60 / 50 %, totals 60 / 100 / 40 / 40 / 60 /
  50 %, Frost aura +4 % x s (at most +20 %).
- **Prices (each row, Coins):** 1.1K (Amber), 23K (Coral), 720K (Pine), 27M (Forge), 780M (Grotto), 18B
  (Polar), 550B (Sanctuary). After rev 122 lowered the unlocks they are 3.7–4.5 % of the next unlock (the
  draft rule says about 3 %).
- **Effect:** the Tool sink takes 15.2 % of the Coins the free player spends in 20 h (17.5 % in the first
  14 h; all passes 14.9 %); every zone comes 0–9 % later than without the rows (zone 6 +9 %, zone 8
  +0.34 h), all inside the §1 windows. Overheats for the gated novice hand: none (with the rows; without
  them 0.7 per 100 attempts in Polar, 0.1 in the Sanctuary). No level is bought after the next zone's
  unlock.
- **G2 was failing (0.849) on the WIP** with every window met: the tool rows' extra pen trips put the
  model's Income-huddle flip-flop (two Income huddles swapping places on every pen visit, also on main:
  7 flips on 12 seeds) inside Daily sessions. Fixed in the model (huddle gain on the same baseline as its
  cost, best net first; test "rev 118 followers"); a rows-only retune to the 3 % rule (0.865) and a full
  `economy_refit --match main --ovh --tool-share 0.03` (G2 0.827, but the first claim at 10 min then
  opened Coral at 11.5 min) were tried on copies and not used.
- **Not refitted:** no §1 window moved out of range (AC6 retunes only on a miss). To give the game main's
  pacing back, `node tools/sim/economy_refit.mjs --match <main checkout> --ovh` fits it on the gate model;
  better after rev 124 (Heat access) lands, since it moves heater prices.

## Decisions (design/DECISIONS.md "spec revision 118")

- **Own module.** The paused WIP had grown `OverheatLogic`; another agent is fixing a false overheat
  there, so the row helpers and `fromSources` moved to `Logic/ToolStatsLogic`.
- **Refusal codes.** The rows use the codes every other BuyUpgrade kind uses: "stale", "max level", "zone",
  "not enough coins" (§4 now says so; rev 106 wrote 'max' and 'coins').
- **Fixed per attempt.** `Overheat.statsOf` is read once, in `Ice.startAttempt` (`Overheat.toolFor`); the
  Frost aura distance is measured there (one check per Frost aura owner, at most 16), not in the 1 Hz
  Bonuses loop.
- **Hidden before Amber.** The rows are not drawn before Amber Quarry; the server refuses level 1 then as
  "zone".
- **Frost aura line length.** "Following: Frost aura, cooling +16%" (Beluga at star 5, 35 characters) is
  the longest reachable line; no Frost aura species reaches the +20 % cap, so its "(max)" line (41) never
  shows. TAL-01-AC5 in PetMeta.spec and PetsPanel.spec draw "(max)" for a skill only where it can.

## Verification (offline, 2026-12-06)

- `node tools/rbx-check.mjs`: PASS (format, selene, luau-lsp strict 0 errors, Rojo build).
- `node tools/game-plan.mjs validate`: ok (98 features); `guard --base main`: requirements unchanged.
- `lune run tools/sim/trace_sim.luau --check`: PASS, every gate (overheat parity 0/3360 off, worst
  0.00 %; steady mouse 0/140; chaos desktop and phone at least 70 %); it rewrote
  `tools/sim/out/overheat_rates.json` (not committed).
- `lune run tools/sim/run_specs.luau --dom Upgrades.spec Power.spec Ovh03.spec PetMeta.spec SkillFx.spec
  Fol02.spec Overheat.spec Heat.spec PetsPanel.spec`: 113 passed, 0 failed, 5 skipped (engine: Ovh03 AC2
  and AC4, Upgrades, Fol02, PetsPanel). Ovh03.spec 12/12 pure tests.
- Also run (modules this branch touches): Achievements, AchievementsUi, Album, BestiaryResearch, Data,
  Ftu01, HeatHud, Huddles, PetMetaEngine, PlaceLogic, Purchases, Qlt03, Rename, Shop, Spark,
  Style, Titles: all pure tests pass; Arc01 AC3 and Pets02 fail offline the same way on main ("service
  HttpService is not emulated offline").
- `node --test tools/sim/`: 45/45. `node tools/sim/economy_sim.mjs --check`: PASSED (above).

## Studio checklist (not run: no Studio in this round)

Phone 667 x 375 first, then desktop. QA place, `runTests` for the engine specs.

1. **AC2 engine.** Solo Play, `runTests` `Ovh03.spec`: the AC2 engine test passes (spends the level 1
   price for `cooling1`, sink Tool, one save request, "zone" for level 2 before Coral, "max level" at 7).
2. **AC4 engine.** Studio multi-client test, Server + 3 clients, `runTests` `Ovh03.spec`: A follows a
   Beluga (s 2), B at 15 studs gets +8 %, C at 25 none; B walks away mid-attempt and keeps it for that
   attempt only. By eye on every client: the cold blue glow under A's Beluga and the faint blue 20-stud
   ring round A; with a Hearth owner beside, the warm and cold rings both read; Low effects: steady.
3. **AC5 Upgrades panel (phone 667 x 375 first).** A profile before Amber: no Cooling / Overheat Limit /
   Precision cards and no empty gap where they would be. Amber unlocked, level 0: "Cooling +0% -> +5%",
   "Overheat limit +0% -> +10%", "Precision +0% -> +4%" with the level 1 price and no note line under them
   (and no blank line under the Heater and Thaw Speed lines either). Level 1 before Coral: "Opens in Coral
   Tide", no button, no price. Level 7: "(max)". Short Coins: "Need N more" under the button. 48 px
   targets, 12 px gaps between cards and between the buy buttons, nothing overlaps or truncates on the
   stacked (narrow) layout; then desktop.
4. **AC5 Pets detail.** A Mosscoat Badger on show: "On show: Cooling +5%" bright; in storage: grey. A
   Comet Seal: "On show: Emergency cooling 40%". A following Walrus Pup: "Following: Frost aura, cooling
   +4%". Each fits the row on the phone.
5. **Attempt check.** With Cooling 7 and a Shell Club following, the Amber meter fills visibly slower
   (QA `toolStats` shows cooling 0.6 = capped); a level bought mid-attempt changes nothing until the next
   block.

## Evidence lines (paste after the Studio run; fill the bracketed parts)

- `OVH-03-AC1 --evidence "Ovh03.spec AC1 5/5 offline (lune run tools/sim/run_specs.luau --dom Ovh03.spec)"`
- `OVH-03-AC2 --evidence "Ovh03.spec AC2 unit 2/2 offline + AC2 engine [pass, date]"`
- `OVH-03-AC3 --evidence "Ovh03.spec AC3 + PetMeta.spec TAL-01-AC1 / HDL-01-AC1 offline"`
- `OVH-03-AC4 --evidence "Ovh03.spec AC4 unit 2/2 offline + AC4 engine 3 clients [pass, date, screenshots]"`
- `OVH-03-AC5 --evidence "Ovh03.spec AC5 text 2/2 offline + Studio 667x375 and desktop [date, screenshots]"`
- `OVH-03-AC6 --evidence "economy_sim --check PASSED (200 seeds, novice hand); DECISIONS rev 118"`

## Open

- **Owner / coordinator:** keep the rows' cost to pacing (every zone 0–9 % later, Tool 15 % of Coins
  spent), or refit to main's pacing (`economy_refit --match <main> --ovh`, best after rev 124)?
- The rows sit at 3.7–4.5 % of the next unlock since rev 122 (draft rule: about 3 %); the 3 % rule alone
  fails G2 (0.865), so the drafts stay.
- `overheat.petCaps` duplicates the tool kinds' `talents.caps` (checked equal by a spec) until the
  overheat agent's OverheatLogic change lands; then one source can replace both.
- Engine and visual ACs (AC2 engine, AC4, AC5) wait for Studio; Precision, Thermal Recovery, Emergency
  Cooling and Overdrive Mastery are not modelled in economy_sim (conservative).
