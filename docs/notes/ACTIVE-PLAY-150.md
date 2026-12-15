# Active play: the zone species gate and the active-play bonus (spec revision 150)

Owner input: `design/owner-input/2026-12-08-afk-zone-unlock.md`. The owner said a player can open every zone by standing AFK: catch a couple of pets in a new zone, go AFK, then open the next. AFK farming is fine, but active play has to be pushed. Of the coordinator's options the owner chose two: a **species gate for zones** and an **activity bonus**.

This was built offline, with no Studio. The numbers below are model results from `tools/sim/economy_sim.mjs` (200 seeded runs of the free profile (g)), not measurements. Rules: GAME_SPEC R8, R13, §4, §5, §6, §8, §9, §12. Plan: ZON-10, EXH-02.

## 1. What changes

| Owner decision | Design | Where |
|---|---|---|
| Zone gate = Coins + species of the current zone, shown on the barrier like the Heartwood gate | To unlock zone k + 1 you need its Coins **and** a fixed count of zone k's species found. "Found" is the Bestiary's flag, so catches, trades, Embers, comets and Core Ice pets all count. The barrier's ice shows your own "found / need species" count | R13, `Logic/ZoneGateLogic`, `Logic/ZoneLogic`, `Systems/Zones`, `ZonesController` |
| Activity bonus: more exhibit income after a recent catch; AFK income unchanged, no penalty | Exhibit income is ×1.25 for 180 s after each of your own catches (each catch restarts the 180 s; windows never stack). It runs from Amber Quarry on and counts inside the ×6 coin multiplier cap. It is not sold and not saved | R8, `Logic/ActivityLogic`, `Systems/Activity`, `Systems/Exhibit` |
| A small HUD boost icon, no number clutter | An "Active bonus" chip in the boost row, with no timer and no number | §8, `ShopLogic.boostChips`, `FestivalController` |

AFK still works. An AFK player's income and collector are as before. A player who catches nothing never meets a gate, so standing AFK no longer opens zones. The Heartwood gate (R46) is unchanged. Zones a profile already owns never lock again.

## 2. The species gate: counts per zone

"Unconditioned Common–Rare" means the zone's Common, Uncommon and Rare species with no R25 condition (night, Aurora Night, inner area), in the Overworld set (`HeartwoodLogic.inSet`). A count above it would need luck (a night, a weather or an Epic+), so `--check`, tests/ZoneGate.spec and the model tests fail on such a count.

| Unlock | Needs | Zone's species (unconditioned C–R) | Why this count |
|---|---|---|---|
| Amber Quarry | 4 Birch | 17 (13) | Protects the first session (FTU-01: Amber at about 5 min). The gate is met before the Coins in 99.5 % of runs |
| Coral Tide | 5 Amber | 17 (13) | Amber is short: Coins arrive 3.7 min (P10) after the unlock, so a bigger count would hold most players |
| Pine Gorge | 7 Coral | 17 (12) | Held 7 % of runs, P90 wait 106 s |
| Obsidian Forge | 7 Pine | 17 (7) | All of Pine's unconditioned C–R species |
| Mushroom Grotto | 9 Forge | 19 (9) | All of the Forge's |
| Polar Observatory | 8 Grotto | 20 (8) | All of the Grotto's |
| Radiant Scar | 6 Polar | 19 (6) | All of Polar's |

The counts are absolute numbers in `EconomyData.zoneGate.need`, not shares. A share of each zone's species would stop being reachable once a batch adds Epics or night species. The counts were tuned against a natural income-greedy player (no gate, no "???" seeking). There, Polar at 9 Grotto species needed a Legendary: about 9 h, a luck wall, so it was avoided.

## 3. Pacing before and after

Free profile (g), 200 runs. Every column uses the same seeds. Source: `economy_sim.mjs` section "Spec rev 150", also in `docs/ECONOMY_SIM.md`.

| Zone | Window (§1) | Rev 149 model | + species conditions | + species gate | + active play, no gate | **(g) gate and active play** |
|---|---|---|---|---|---|---|
| zone 2 Amber Quarry | 4.0–6.0 min | 5.1 min | 5.1 min | 5.2 min | 5.1 min | **5.2 min OK** |
| zone 3 Coral Tide | 12–17 min | 15.4 min | 15.4 min | 15.6 min | 14.4 min | **14.5 min OK** |
| zone 4 Pine Gorge | 27–38 min | 33.4 min | 33.4 min | 33.4 min | 30.0 min | **30.1 min OK** |
| zone 5 Obsidian Forge | 55–80 min | 67.2 min | 67.2 min | 66.2 min | 59.2 min | **60.3 min OK** |
| zone 6 Mushroom Grotto | 108 min–2.6 h | 2.23 h | 2.18 h | 2.27 h | 111.8 min | **111.5 min OK** |
| zone 7 Polar Observatory | 3.6–5.0 h | 4.26 h | 4.22 h | 4.26 h | 3.71 h | **3.78 h OK** |
| zone 8 Radiant Scar | 7.0–9.5 h | 8.84 h | 8.72 h | 8.92 h | 7.39 h | **7.64 h OK** |

- **"+ species conditions"** is a model fix that came with this revision. The model now draws a species only while its R25 condition holds. A night species never spawns by day, an Aurora species only in Aurora Night, and the inner-only species never in the modelled fields. Before, the model let a night or inner species spawn at any time. This matters for the gate, which must never wait on a night species.
- **The gate alone** costs almost nothing for an active player (zone 8 +0.08 h). The model player takes a thawable "???" block (R2) while a gate is short, as a real player sees the barrier count.
- **Active play** makes an active player faster, mostly from zone 4 on (zone 8 8.92 → 7.64 h), and every window still holds. First Legendary-or-rarer catch: 6.73 h (rev 149 model 6.82 h).
- **AFK**: an AFK player catches nothing. Its income is the rev 149 income, and it opens no zone after Birch.

### Choosing ×1.25, 180 s, from Amber

Sweep on the (g) model with the gate on (scratch `build/gate_sweep.mjs`, 200 runs):

| Activity | zone 2 | zone 6 | zone 7 | zone 8 | Windows |
|---|---|---|---|---|---|
| ×1.5 from the join | out (the bimodal zone 2 drops under 4 min) | | | | ✗ |
| ×1.15 from the join | out (zone 2) | | | | ✗ |
| ×1.2 from Amber | 5.2 min | 114.1 min | 3.87 h | 7.64 h | OK |
| **×1.25 from Amber** | 5.2 min | 115.4 min | 3.75 h | 7.61 h | OK |
| ×1.3 from Amber | 5.2 min | 112.4 min | 3.69 h | 7.43 h | OK, tight |
| ×1.5 from Amber | 5.2 min | 106.7 min ✗ | 3.41 h ✗ | 6.60 h ✗ | ✗ (zones 6–8 too fast) |

- Zone 2's time is bimodal in the model (modes at about 3 and 5 min), so any early income lift pushes runs under 4 min. The bonus therefore starts at Amber Quarry.
- The 180 s window against 300 s barely moves the active model, which catches every 20–60 s. 180 s is the owner's "few minutes" and ends soon after a player stops.
- **×1.5 needs a price refit** of zones 6–8 (owner question, §7).
- **Inside the ×6 cap.** The first full run failed G4: the ×24 stress run would pass the 2^53 wallet clamp at 14 h (1.07e16 against 9.01e15), because active play lifted §6's maximum income factor to ×30. Active play now counts inside the ×6 coin multiplier cap: the factor is at most 6 ÷ the capped coin multiplier. A free or all-passes player still gets the full ×1.25 (coin multiplier 1–5). A player already at the ×6 cap gets nothing, and the chip does not show for them. G4's ×24 holds.

## 4. How often the gate binds an active player

Gates on (g). Species and Coins times count from the previous zone's unlock (the first gate: from the join).

| Unlock | Needs | Species found P50 / P90 | Coins in hand P10 / P50 | Held | Unlock − Coins P50 / P90 |
|---|---|---|---|---|---|
| amber | 4 Birch | 99 s / 2.0 min | 2.2 / 4.1 min | 0.5 % | 58 s / 86 s |
| coral | 5 Amber | 5.1 / 6.5 min | 3.7 / 8.5 min | 15.0 % | 79 s / 2.5 min |
| pine | 7 Coral | 7.4 / 9.8 min | 5.4 / 14.5 min | 7.0 % | 88 s / 106 s |
| forge | 7 Pine | 9.0 / 13.1 min | 16.1 / 29.5 min | 0 % | 98 s / 114 s |
| grotto | 9 Forge | 9.7 / 27.9 min | 21.5 / 52.4 min | 0 % | 104 s / 106 s |
| polar | 8 Grotto | 2.2 / 10.0 min | 74.7 / 111 min | 0 % | 102 s / 107 s |
| sanctum | 6 Polar | 103 s / 7.6 min | 2.69 / 3.67 h | 0 % | 105 s / 105 s |

- **Held** means the last species came after the Coins were in hand (wallet + collector).
- **Unlock − Coins** includes the walk to the barrier and the pen trip. Without a gate it is about 1–1.8 min.
- `--check` fails a zone held in more than 25 % of runs, or with a P90 "unlock − Coins" above 5 min.
- The gate mostly binds AFK players, not active ones.

## 5. As built

- `Logic/ZoneGateLogic` (new, pure) holds the gate:
  - Its functions: `need`, `source`, `set`, `found`, `progress`, `shown`, `plainLow`.
  - The set is the previous zone's Overworld species: `HeartwoodLogic.inSet` drops inner-only and event-only species (HeartwoodLogic is read only).
- `Logic/UnlockLogic`: a new condition kind `species` reads `speciesFound` and stays catalogue-free.
- `Logic/ZoneLogic`:
  - `conditions` runs the order, then the species gate, then extras, then the price. `check` builds the view from the profile's `album`.
  - The reason is `species`. `card` gains `gate` and `speciesLine`, and puts the Coins line on the card when Coins are short too.
- `Systems/Zones`:
  - A refusal comes before the range check and moves no Coins.
  - It logs `ZoneGateBlocked` once per player, zone and reason (`species`, or `both` when Coins are short too). The log fires from the 1 Hz barrier look (a server position at the next locked zone's barrier) or from an unlock request.
  - `Zones.state` gains `nextZone`, `gate` and `gateLogged`.
- `ZonesController`:
  - Draws this client's own count on the barrier's ice sheet, on the face toward +Z (the open side). The seal hosts the count until the sheet streams in.
  - The count uses FredokaOne in the Heartwood Count colour, with a darker, firmer stroke for the pale ice.
  - It updates on every state sync and goes when the zone opens.
  - The prompt toasts the species line, plus the Coins need when short too.
- `Logic/ActivityLogic` (new, pure) holds the activity rule:
  - Its values: `MULT`, `WINDOW`, `FROM`.
  - Its functions: `untilAfter`, `eligible`, `room`, `factor`, `tail`.
- `Systems/Perks` keeps `setActiveUntil` and `activeUntil` (session only, like Core Warmth; not a Modifiers flag).
- `Systems/Activity` (new):
  - Hooks `Catch.onCaught`, so only the server's own grant starts the bonus.
  - Provides `state.activeUntil`, and sends 0 when the factor is 1.
  - Logs `ActivePlay` at leave.
  - Adds the QA command `activity(userId, 'on'|'off'|'state')`.
- `Systems/Exhibit`:
  - New `activeFactor` and `earnPerSecond`. The accrual, the published `IncomePerSec`, `IncomeMult` and `CollectorCap` use them.
  - `incomePerSecond` stays steady, so milestones, Core Ice shares, the Daily and the away cap are unchanged.
- `ShopLogic.boostChips` adds the `active` chip ("Active bonus"). `FestivalController` passes `activeUntil` to it.
- Data: `EconomyData.zoneGate.need` and `EconomyData.activity` (`mult` 1.25, `window` 180, `from` "amber"). There is no profile field and no version bump.
- Sim:
  - `petmeta_catalog.readConditions`.
  - `economy_model`: the R25 conditions, the gate with "???" seeking, active play inside the cap, `ev.ready<k>` / `ev.gate<k>`, `found`, `activity`.
  - `economy_sim`: the rev 150 section and checks.
- Tests: `tests/ZoneGate.spec` and `tests/Activity.spec` (new). `Zones.spec`, `Exhibit.spec` and `PetMetaEngine.spec` are adjusted. `tools/sim/economy_model.test.mjs` has 3 new tests.

## 6. Studio checklist (next batch)

1. Join a fresh profile and follow the FTUE. On the Amber barrier, the ice shows "N / 4 species" on the player's side. It is readable at 10–25 studs over the pale ice, and the crest and drifts do not cover it. N rises within 1 s of each new Birch species. Amber unlocks at about 5 min as before. Capture before/after screenshots in a visual-review subagent.
2. QA `setZone` / `zone` to Amber with 2 Birch species found and Coins to spare. Hold the prompt: the toast reads "Find 2 more Birch Backwater species first.", no Coins move, and the server log shows `ZoneGateBlocked value=2 fields=amber,species,4` once. With Coins short too, one toast carries both lines and the reason is `both`.
3. A traded-in species counts toward the barrier count at once (the album flag).
4. Two clients: each sees only their own count. The count goes when the zone melts open.
5. A profile that already owns zones 1–5 with few species: nothing re-locks, and the presence check leaves the player in place.
6. Active play: from Amber, catch a pet.
   - The "Active bonus" chip appears in the boost row with gaps beside Income Rush or Core Warmth chips, without overlap (owner UI spacing rule).
   - The pen board's rate and the pedestal tags rise ×1.25.
   - 180 s after the last catch both drop back.
   - Before Amber there is no chip.
   - A Core Ice reward does not start it.
   - QA `activity(userId,'state')` reports the end and the factor.
7. Leave: the server log shows `ActivePlay value=<share %>` once.
8. Run the engine specs in Play: ZoneGate, Activity, Zones, Exhibit, PetMetaEngine.

## 7. Owner questions

1. **×1.5 instead of ×1.25?** It breaks the zone 6–8 windows (zone 8 at 6.6 h), so it would need a price refit of zones 6–8 (not modelled here). ×1.25 fits without one.
2. **Should Core Ice and Great Ice participation also count as activity?** Today only an own catch does. Those files were out of scope for this branch.
3. **Chip text:** "Active bonus", or an icon only?
4. **Stricter late gates?** For example, Polar needing both Grotto Epics: P90 2.9 h, a luck wall, so not proposed.
5. **The first gate:** 4 Birch species. It holds the zone in 0.5 % of runs (it binds AFK, not the FTUE). A larger first count was not modelled.

## 8. Reversible calls

- Absolute counts per zone in EconomyData, not a share.
- The species condition is checked before Coins: the reason is `species`, and the toast carries both shortfalls.
- Active play:
  - It starts at Amber, counts inside the ×6 cap and stacks with Income Rush.
  - It raises only the accrual and the shown rate.
  - It is refreshed by own catches only.
- `ZoneGateBlocked` logs from the server's 1 Hz barrier look as well as from requests. The client never sends a doomed unlock.
- The barrier count sits on the ice sheet, not on the gate's sign board. The sign board is world-built, and editing world/ was out of scope.
