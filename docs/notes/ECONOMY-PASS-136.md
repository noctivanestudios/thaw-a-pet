# Economy pass, spec revision 136 (owner report)

Branch `worktree-agent-a53fdf46406a8b656`, offline (no Studio). Owner inputs:
`design/owner-input/2026-12-06-thaw-longer.md` (segments thaw 2x longer; Magma in Pine must never melt
segments at once; stronger rarity multiplier) and `design/owner-input/2026-12-06-rarity-vs-zone.md`
(Epic-and-rarer income x3.75; Uncommon and Rare untouched). Decisions: `design/DECISIONS.md` "spec
revision 136". The prices below are repo config only; nothing on Roblox changes until the owner approves
and the build is published.

## What changed

| Item | Before (Integration 8) | Rev 136 |
|---|---|---|
| Class seconds (Small / Medium / Large / Titan / Core) | 3 / 5 / 7 / 9 / 12 | 6 / 10 / 14 / 18 / 24 |
| Rarity thaw factor (C U R E L M Ce T D) | 1, 1, 1, 1.35, 1.84, 3.04, 4.16, 5.2, 7.36 | 1, 1.2, 1.45, 1.9, 2.8, 4.2, 6, 8.5, 12 |
| Instant segments (rev 105: a layer needing under 1 s closes at once) | any tool | only from P 30 (a tool at least 30x the block's full-speed Heat) |
| Income x (Epic, Legendary, Mythic, Celestial, Transcendent, Divine) | 12, 40, 110, 300, 900, 3,200 | 45, 150, 410, 1,100, 3,400, 12,000 |
| Prices | rev 129 refit | one refit, tables below |

Not taken from the rarity-rebalance proposal: Uncommon / Rare changes (owner: no), the big-block share
change, the G2 cap change, the Starter Pack Epic (the pack is gone since rev 128).

## Thaw times (zone x rarity, three kits)

Measured with `lune run tools/sim/trace_sim.luau --only zonetimes` (mouse player, median seconds from the
first touch to the crack, full-speed Heat, the zone's most common block class for that rarity). Kits:

- **No kit:** Thaw Speed 0, no synergies, no boosts.
- **Typical kit:** what a free player holds half way through the zone (zone 8: 1 h in), from the economy
  model (`node tools/sim/thaw_kit.mjs`, 60 runs, medians): Thaw Speed 0 / 4 / 9 / 14 / 19 / 20 / 20 / 20 in
  zones 1-8, pets' thaw factor x1.03 from Polar.
- **Full kit:** Thaw Speed 20 and the Owl Parliament + Hearth synergies (free; no Wide Beam pass, no
  timed boosts).

| Zone (typical kit) | Rarity | Block | No kit | Typical kit | Full kit | Before (no / typical / full) |
|---|---|---|---|---|---|---|
| 1 Birch (Thaw Speed 0) | Common | Small | 7.1 s | 7.2 s | 3.3 s | 3.7 / 3.7 / 1.8 s |
|  | Uncommon | Small | 8.7 s | 8.6 s | 3.8 s | 3.7 / 3.8 / 2.0 s |
|  | Rare | Small | 11 s | 11 s | 5.1 s | 3.5 / 3.6 / 2.2 s |
|  | Epic | Large | 32 s | 32 s | 14 s | 12 / 12 / 5.3 s |
|  | Legendary | Large | 47 s | 47 s | 20 s | 16 / 16 / 7.9 s |
| 2 Amber (Thaw Speed 4) | Common | Small | 7.3 s | 6.4 s | 3.3 s | 3.9 / 3.4 / 2.1 s |
|  | Uncommon | Small | 8.7 s | 7.6 s | 4.0 s | 3.8 / 3.7 / 2.1 s |
|  | Rare | Small | 11 s | 9.7 s | 5.5 s | 3.6 / 3.6 / 2.5 s |
|  | Epic | Large | 32 s | 28 s | 14 s | 12 / 11 / 5.4 s |
|  | Legendary | Core | 80 s | 69 s | 33 s | 27 / 24 / 13 s |
|  | Mythic | Core | 118 s | 103 s | 48 s | 44 / 39 / 19 s |
| 3 Coral (Thaw Speed 9) | Common | Small | 7.2 s | 5.5 s | 3.3 s | 3.8 / 3.0 / 2.1 s |
|  | Uncommon | Small | 8.7 s | 6.5 s | 3.8 s | 3.8 / 3.2 / 2.0 s |
|  | Rare | Small | 11 s | 8.3 s | 5.2 s | 3.6 / 3.3 / 2.3 s |
|  | Epic | Large | 32 s | 24 s | 14 s | 12 / 9.2 / 6.2 s |
|  | Legendary | Core | 79 s | 59 s | 33 s | 27 / 20 / 13 s |
|  | Mythic | Core | 118 s | 88 s | 48 s | 44 / 33 / 19 s |
| 4 Pine (Thaw Speed 14) | Common | Small | 7.2 s | 4.9 s | 3.2 s | 3.7 / 2.6 / 1.5 s |
|  | Uncommon | Small | 8.6 s | 5.8 s | 3.9 s | 3.7 / 2.7 / 1.8 s |
|  | Rare | Small | 11 s | 7.3 s | 5.1 s | 3.4 / 2.1 / 2.1 s |
|  | Epic | Large | 32 s | 21 s | 14 s | 12 / 8.5 / 5.7 s |
|  | Legendary | Core | 79 s | 52 s | 33 s | 27 / 18 / 12 s |
|  | Mythic | Core | 118 s | 77 s | 48 s | 44 / 29 / 19 s |
| 5 Forge (Thaw Speed 19) | Common | Small | 7.3 s | 4.3 s | 3.4 s | 3.8 / 2.2 / 1.9 s |
|  | Uncommon | Small | 8.7 s | 5.3 s | 4.0 s | 3.7 / 2.4 / 2.0 s |
|  | Rare | Small | 11 s | 6.8 s | 5.4 s | 3.6 / 2.4 / 2.4 s |
|  | Epic | Large | 32 s | 19 s | 14 s | 12 / 8.0 / 6.3 s |
|  | Legendary | Core | 79 s | 47 s | 33 s | 27 / 17 / 13 s |
|  | Mythic | Core | 119 s | 69 s | 49 s | 44 / 27 / 20 s |
|  | Celestial | Core | 2.8 min | 98 s | 69 s | 60 / 36 / 26 s |
| 6 Grotto (Thaw Speed 20) | Common | Small | 7.4 s | 4.4 s | 3.3 s | 3.9 / 2.6 / 1.8 s |
|  | Uncommon | Small | 8.6 s | 5.1 s | 3.7 s | 3.7 / 2.7 / 2.0 s |
|  | Rare | Small | 11 s | 6.7 s | 5.0 s | 3.8 / 2.4 / 2.4 s |
|  | Epic | Large | 32 s | 19 s | 14 s | 12 / 7.8 / 6.1 s |
|  | Legendary | Core | 79 s | 46 s | 33 s | 27 / 16 / 13 s |
|  | Mythic | Core | 118 s | 67 s | 49 s | 44 / 26 / 20 s |
|  | Celestial | Core | 2.8 min | 96 s | 69 s | 60 / 35 / 26 s |
|  | Transcendent | Core | 4.0 min | 2.2 min | 96 s | 75 / 44 / 32 s |
| 7 Polar (Thaw Speed 20) | Common | Small | 7.3 s | 4.6 s | 3.7 s | 3.9 / 2.7 / 1.6 s |
|  | Uncommon | Small | 8.7 s | 5.2 s | 4.1 s | 4.0 / 2.6 / 1.7 s |
|  | Rare | Small | 11 s | 6.7 s | 5.3 s | 3.9 / 2.4 / 2.3 s |
|  | Epic | Large | 32 s | 19 s | 14 s | 12 / 7.9 / 6.1 s |
|  | Legendary | Core | 78 s | 44 s | 33 s | 27 / 16 / 13 s |
|  | Mythic | Core | 117 s | 66 s | 48 s | 44 / 26 / 20 s |
|  | Celestial | Core | 2.8 min | 93 s | 69 s | 60 / 35 / 27 s |
|  | Transcendent | Core | 4.0 min | 2.2 min | 96 s | 74 / 43 / 32 s |
| 8 Sanctuary (Thaw Speed 20) | Common | Small | 7.3 s | 4.6 s | 3.7 s | 3.9 / 2.5 / 1.7 s |
|  | Uncommon | Small | 8.9 s | 5.4 s | 4.3 s | 4.1 / 2.7 / 1.8 s |
|  | Rare | Small | 11 s | 6.7 s | 5.5 s | 3.9 / 2.7 / 2.6 s |
|  | Epic | Large | 32 s | 18 s | 14 s | 12 / 7.9 / 6.3 s |
|  | Legendary | Core | 79 s | 44 s | 33 s | 27 / 17 / 13 s |
|  | Mythic | Core | 117 s | 66 s | 49 s | 44 / 26 / 20 s |
|  | Celestial | Core | 2.8 min | 94 s | 69 s | 60 / 35 / 27 s |
|  | Transcendent | Core | 4.0 min | 2.2 min | 96 s | 75 / 43 / 32 s |
|  | Divine | Core | 5.6 min | 3.1 min | 2.2 min | 105 / 59 / 45 s |

Reading: a Common Small block is about 7 s with no kit and 3-5 s later (was 2-4 s); every rarity step is
now felt (Uncommon +20 %, Rare +45 %, Epic large about half a minute with no kit). The top player on the top
block (Divine core, top heater, the synergy kit) is 134.8 s (trace_sim's top gate, now 135 s +- 15 %; was 45
s). Double Heat and Heat Rush speed up the melting by up to x4 (the hand's moves and the 0.6 s floor stay).

## Instant segments and Magma Cannon in Pine Gorge

Rev 105 closes a layer at once when it needs under 1 s of contact. Doubling the seconds alone does not stop
that for a fast kit, so the rule now also needs a strong tool on weak ice: P (Heat / the block's full-speed
Heat) of at least 30, about three heaters ahead of the zone. Below P 30 every segment melts by contact,
never faster than the 0.6 s floor per line.

Shortest layer contact (s) with the heater a free player holds on the pacing path (heater k+2 at its +100 %
Heat cap, P 20 on Small ice), `trace_sim --only segments`:

| Zone | No kit | Typical | Full kit | Caps (speed 40, width floor) |
|---|---|---|---|---|
| 1 Birch | 3.60 | 3.58 | 1.40 | 0.60 |
| 2 Amber | 3.58 | 3.11 | 1.39 | 0.14 (Titan) |
| 3 Coral | 3.60 | 2.61 | 1.40 | 0.17 (Titan) |
| 4 Pine | 3.58 | 2.21 | 1.34 | 0.22 (Titan) |
| 5 Forge | 3.42 | 2.04 | 1.40 | 0.17 (Titan) |
| 6 Grotto | 3.46 | 1.90 | 1.35 | 0.20 (Titan) |
| 7 Polar | 3.28 | 1.78 | 1.28 | 0.19 (Titan) |
| 8 Sanctuary | 3.25 | 1.78 | 1.28 | 0.18 (Titan) |

Magma Cannon in Pine Gorge (P 3.3 on Small ice; 6.7 with the +100 % Heat cap): Small 5.63 / 3.45 / 2.10 /
0.60 s (no / typical / full / caps), 4.95 / 3.03 / 1.84 / 0.60 s at the cap. No instant layer anywhere on the
pacing path: 0 of 864 blocks (gate). The caps column is a bound, not a real kit: today's speed factors reach
about x8.3 (Double Heat x Heat Rush x Overdrive x warm vent x weather), not x40. A player back in the previous zone with
their current heater (P 30-33 on Small ice, `segments` "one zone back" rows) still gets rev 105's instant
layers there, as rev 105 intended.

## Prices (repo config; before -> after)

Zone unlocks:

| Zone | Before | After |
|---|---|---|
| 2 Amber Quarry | 1,300 | 1,000 |
| 3 Coral Tide | 27K | 28K |
| 4 Pine Gorge | 630K | 640K |
| 5 Obsidian Forge | 14M | 23M |
| 6 Mushroom Grotto | 490M | 950M |
| 7 Polar Observatory | 15B | 40B |
| 8 Sanctuary | 360B | 1.2T |

Heaters (Pocket Heater free, Heat Gun 100, Thermal Blaster 600 and Divine Sun 5.4Qa unchanged):

| Heater | Before | After |
|---|---|---|
| 4 Flame Lance | 6.1K | 8.3K |
| 5 Magma Cannon | 270K | 200K |
| 6 Plasma Reactor | 6.3M | 7.2M |
| 7 Star Furnace | 190M | 350M |
| 8 Comet Torch | 2.6B | 8.8B |
| 9 Nova Lance | 120B | 400B |
| 10 Solar Forge | 5.9T | 16T |
| 11 Aurora Engine | 750T | 3.6Qa |

Tool rows (Cooling, Overheat Limit, Precision; each row's level n):

| Level (opens with) | Before | After |
|---|---|---|
| 1 (Amber) | 1.1K | 840 |
| 2 (Coral) | 23K | 19K |
| 3 (Pine) | 720K | 690K |
| 4 (Forge) | 27M | 29M |
| 5 (Grotto) | 780M | 1.2B |
| 6 (Polar) | 18B | 36B |
| 7 (Sanctuary) | 550B | 1.1T |

Follow slots (3K, 75K, 50M, 50B) unchanged. Why the late prices rise 2-3x: Epic-and-rarer pets now earn
3.75x, and late-game income is mostly theirs; the early prices barely move because the first zones earn from
Common to Rare pets. Amber and Coral were set by hand (the slower first blocks put zone 2 at 6.1 min, window
4-6; a first Daily claim at 10 min pulled Coral to 11.2 min at 23K). The Aurora Engine went back to 3.6Qa
for G4 (the x24 stress wallet would pass the 2^53 clamp otherwise); no free run reaches it.

**Tool rows vs zones.** Before the pass the rows had drifted to 3.7-5.5 % of the next zone's unlock each
(draft rule 3 %): too expensive for what they are, the Tool sink was 18.1 % of a free player's Coins (23.9 %
in the first 14 h). After: exactly on the 3 % rule, Tool sink 15.1 % (17.0 % in the first 14 h); per zone
5.7-10.6 % of the Coins spent in zones 2-7 and 15.8 % in the Sanctuary (the level 7 rows, 3 x 1.1T, are
bought right at its unlock). Not too cheap either: no level is left until after the next zone's unlock, and
heaters stay the main sink (72.9 %).

## Time to zone (free player, economy model (g), medians)

| Milestone | Window | Before | After |
|---|---|---|---|
| First pet | 15-35 s | 27 s | 30 s |
| Heat Gun | 45-110 s | 58 s | 72 s |
| Exhibit full | 30 s-4 min | 90 s | 118 s |
| Zone 2 Amber | 4-6 min | 6.0 min | 5.1 min |
| Zone 3 Coral | 12-17 min | 16.6 min | 15.4 min |
| Zone 4 Pine | 27-38 min | 36.2 min | 33.4 min |
| Zone 5 Forge | 55-80 min | 68.9 min | 66.6 min |
| Zone 6 Grotto | 1.8-2.6 h | 2.12 h | 2.20 h |
| Zone 7 Polar | 3.6-5.0 h | 4.10 h | 4.18 h |
| Zone 8 Sanctuary | 7.0-9.5 h | 8.57 h | 8.44 h |
| First Legendary-or-rarer catch (no gate) | - | 4.50 h | 7.08 h |
| Same, comets on | - | 3.94 h | 5.33 h |

A first Daily claim at any time in the first 15 min keeps every zone in its window (zone 3 13.8-15.3 min).

## Simulation results

- `node tools/sim/economy_sim.mjs --check`: PASSED. G1 10 / 10 windows (comets on 10 / 10); G2 Daily worst
  day 7 / session 0.786 (ceiling 0.83; was 0.768); G4 x24 wallet 5.47e15, kept playing 5.70e15, collector
  3.44e15 (clamp 9.01e15; was 4.67e15 kept playing); G5 rises (+28.0M/s); G6 OK; free peak wallet 9.29e13.
  Report: `docs/ECONOMY_SIM.md` (regenerated).
- `node --test tools/sim/`: 45 / 45 (ZON-03-AC3 Field Notes Coins pinned to the new prices: 60, 1,680, 52K,
  1.84M, 95M, 4B, 144B, 4.32T).
- `lune run tools/sim/trace_sim.luau --check`: PASS every gate (88 PASS lines, 0 FAIL). Changed or new gates:
  top time 134.8 s (target 135 s +- 15 %, was 45 s); segments 0 of 864 instant on the pacing path; flow
  carried-drag 0.000 melted over 824 new layers (the gate now knows the brittle window: burst grace +
  BRITTLE_CONTACT). ICE-07 class times on target (Small 6.07 s, Core 23.53 s active). Overheat rates
  re-measured: novice Normal 21.4 % (was 22.1 %), Overdrive 68.6 % (65.7 %).
- `lune run tools/sim/catch_sim.luau --runs 30 --check`: fails only the three known CAT-03-AC9 cut cells
  (zone 7 loops 71 % / limit 70 %, owner orbits 3.27 and 4.42 per min / limit 2), as in
  `docs/notes/INTEGRATION-8.md`; thaw changes do not touch the chase.
- `node tools/rbx-check.mjs`: PASS (0 errors, 0 warnings). Offline DOM specs (every `tests/*.spec.luau`):
  903 passed / 38 failed / 132 skipped; new failures vs the gate baseline: only the two known PetBuilder
  edge-contact tests (Integration 8: 902 / 38 / 132). Spec pins moved with the prices: Zones (Amber 1,000,
  Coral 28K), Economy ECO-02-AC6, Achievements ZON-03-AC1 (Field Notes Coins), PetMeta TAL-01-AC4.

## Re-freeze window (spec rev 139, review 2026-12-08 medium 2)

A pet that gets away re-freezes into its owner's personal block: the species' minimum class, thawing twice
as fast (R19). Until rev 139 that block lasted a literal 90 s, then its prize was discarded (R20). After rev
136 doubled the class seconds and raised the rarity factor to 12, a Divine in a Titan block needs 108 s of
dwell alone at the re-frozen x2 (18 s x 12 / 2), so a no-kit owner could never finish it and lost the pet
for good. Decided while the owner was away, revisit.

**Rule.** window = max(90 s, 2.5 x the expected no-kit time), whole seconds up, where the expected time is
R14's at the block's full-speed Heat, speed 1 and full line width with the re-frozen factor (class seconds x
rarity / 2; `EconomyLogic.refreezeExpected`, `refreezeSeconds`; EconomyData `refreeze`: `thawFactor` 2,
`windowMin` 90, `windowFactor` 2.5). The client's countdown (`ExpiresAt`) shows the block's own window.

**Measured** with `lune run tools/sim/trace_sim.luau --only refreeze --check` (honest mouse, 12 blocks per
cell, 78 cells: every zone, rarity and re-frozen class its pool makes; P90 seconds from the first touch to
the crack). Typical kit: `tools/sim/out/thaw_kit.json` (`node tools/sim/thaw_kit.mjs`). "At need": no kit
with only the block's needed Heat (the weakest owner who may thaw it). The margin is window / (no-kit P90 +
10 s walk and aim). Worst zone per class and rarity:

| Class | Rarity | Window | Expected | No kit | Typical kit | No kit at need | Margin | Margin at 90 s |
|---|---|---|---|---|---|---|---|---|
| Small | Common | 90 s | 3.0 s | 4.5 s | 4.0 s | 4.5 s | 6.19 | 6.19 |
| Small | Epic | 90 s | 5.7 s | 8.5 s | 5.9 s | 8.4 s | 4.87 | 4.87 |
| Small | Celestial | 90 s | 18 s | 24 s | 15 s | 24 s | 2.64 | 2.64 |
| Medium | Legendary | 90 s | 14 s | 19 s | 13 s | 27 s | 3.12 | 3.12 |
| Medium | Celestial | 90 s | 30 s | 38 s | 23 s | 56 s | 1.88 | 1.88 |
| Medium | Transcendent | 107 s | 42.5 s | 53 s | 31 s | 78 s | 1.70 | 1.43 |
| Large | Mythic | 90 s | 29 s | 37 s | 23 s | 55 s | 1.91 | 1.91 |
| Large | Celestial | 105 s | 42 s | 52 s | 32 s | 77 s | 1.69 | 1.45 |
| Large | Transcendent | 149 s | 59.5 s | 73 s | 41 s | 108 s | 1.80 | 1.09 |
| Large | Divine | 210 s | 84 s | 102 s | 58 s | 152 s | 1.87 | **0.80** |
| Titan | Legendary | 90 s | 25 s | 32 s | 28 s | 42 s | 2.14 | 2.14 |
| Titan | Mythic | 95 s | 38 s | 47 s | 41 s | 62 s | 1.67 | 1.58 |
| Titan | Celestial | 135 s | 54 s | 66 s | 38 s | 88 s | 1.77 | 1.18 |
| Titan | Transcendent | 192 s | 76.5 s | 93 s | 54 s | 124 s | 1.87 | **0.88** |
| Titan | Divine | 270 s | 108 s | 130 s | 73 s | 174 s | 1.93 | **0.64** |

(The full 27-row table prints with the command; no species re-freezes into a Core block.) Gates, both
PASS: the no-kit P90 at full-speed Heat x 1.25 + 10 s fits in every window (0 of 78 cells short), and the
no-kit P90 at the needed Heat + 10 s fits too (0 of 78). With the old 90 s, Large Divine, Titan
Transcendent and Titan Divine were short even for a no-kit owner at full-speed Heat (bold). k = 2 passed
the first gate but left a Medium Transcendent at its needed Heat 78 s (P90) + 10 s of a 90 s window, so
k = 2.5.

## Studio checklist (next batch)

1. Birch Common Small with the Heat Gun (full-speed Heat, no kit): about 7 s with a mouse, 6 s of active
   contact (trace_sim ICE-07). ICE-03-AC1 says 2-4 s; re-record it and update the requirement to about 6 s (4-8 s) with that evidence.
2. Pine Gorge with the Magma Cannon (no boosts, then Double Heat + Overdrive): no segment closes at once;
   every segment needs contact.
3. Birch Small with the Flame Lance (P 30; the Plasma Reactor is P 300, brittle): rev 105's instant layers
   still happen there.
4. Divine / Transcendent core in the Sanctuary with the top heater and the synergy kit: about 2.2 min / 96 s;
   the overheat meter and the session feel over that length.
5. Upgrades screen: the new zone, heater and tool-row prices read correctly (Amber 1,000; Solar Forge 16T;
   Aurora Engine 3.6Qa).

## Owner questions

1. **Times table.** Approve the times above? Divine core is 5.6 min with no kit, 3.1 min with a typical late
   kit, 2.2 min with the full kit; Epic Large in Birch is 32 s with no kit. If the top is too long, the
   cheapest lever is the top three factors (6, 8.5, 12), not the class seconds.
2. **Instant only from P 30.** The Magma Cannon in Pine never melts a segment at once; going back one zone
   with your current heater (P 30+) still does (rev 105's feel on truly weak ice). Keep P 30, or never instant below brittle (P
   100)?
3. **Uncommon and Rare are now slower to thaw** (x1.2, x1.45) while their income is unchanged (your "do not
   touch Uncommon and Rare" was about income). Keep, or set their thaw factor back to 1?
4. **First Legendary-or-rarer catch** moves from 4.5 h to 7.1 h (comets 3.9 -> 5.3 h): blocks take 2-3x longer
   to thaw, so fewer rare blocks are thawed per hour (model). Accept, or raise the Legendary+ spawn share / comet rate in a later pass?
5. **Aurora Engine 3.6Qa, Divine Sun 5.4Qa:** the last step is only x1.5 because the wallet clamp caps the
   top. Fine as end-game trophies that no free player reaches in 20 h?
6. **Tool rows at 3 % of the next zone each** (9 % for all three): keep the rule?
