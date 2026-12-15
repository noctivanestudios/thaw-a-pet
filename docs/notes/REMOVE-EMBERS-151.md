# Remove Embers (spec rev 151)

Owner input `design/owner-input/2026-12-08-remove-embers.md`: "Amber [Ember] is a very strange mechanic
that also activates automatically. No understanding how to farm it or what it's for. Better to just
remove it." Branch `feat/remove-embers` (from `integration-10` 9e21ad9, `main` merged in). Offline
work: no Studio session was used; the Studio checklist below is open.

## What is gone

- **Grants.** No Ember from a zone's 10-found milestone, the global found milestones, the freed-pet
  milestones, the 8 `<zone>.found12` achievements or Deep Research (`gen.research`).
- **Automatic Ember blocks.** No zone-entry poll in `Systems/Album` (`enterZone`, the offer, the
  trail toast, the spend hooks on `Rewards.onGranted` / `onDiscarded`), no `Ice.spawnEmber`, no
  `"ember"` block kind, no `IceSpawnLogic.BANDS.ember`.
- **Ember pits (rev 130).** Deleted `Controllers/EmberMarkController`, `Shared/EmberMarker`,
  `Config/EmberMarks`, `Logic/EmberMarkLogic` and `tests/EmberMark.spec`; `world/Biome` no longer keeps
  the pit spots clear of ground patches.
- **Bestiary.** No Ember chips under the bar (`BestiaryLayout.emberChips` and its sizes), no Ember lines,
  no `embers` / `emberWaiting` / `emberFree` in the view, no `embers` in the Sync state.
- **Shared rules.** `AlbumLogic` Ember section (`emberPool`, `emberPick`, `emberFor`, `emberCount`,
  `freeCompleted`, the freed count), `Economy.FREED_MILESTONES`, the `"ember"` reward kind in
  `Config/Achievements` (`check()` now errors on an unknown kind), `AchievementLogic` newest-zone binding.
- **Player text.** `UiText` `milestoneFreed`, `toastEmber`, `emberBlock`, the achievements `ember`,
  `emberNewest` and `toastEmber` strings; `FeedbackBank.ember_block`; the toast branches in
  `FeedbackController` and `AchievementsController`.
- **Analytics.** No Ember event existed as its own event; with no Ember block no pet is granted with
  source `"ember"` any more, so nothing Ember-related fires.
- **Sims.** `overworld_sim` has no Ember finds (its "via Embers" column is gone); `bestiary_sim` text.

Renamed, not removed: `IceLogic.emberHeat` is now `IceLogic.reachHeat` (Core Ice still waives its heat
need through it, R12). The beam's contact "ember" (BeamController, BeamLogic), the Ember Salamander and
Ember Ram species and world brazier embers are unrelated visuals and stay.

## What replaces it (reversible defaults)

| Was | Now |
|---|---|
| Zone 10-found milestone: +3 %, Coins, 1 Ember | +3 %, Coins (unchanged otherwise) |
| Zone 5 / 15 milestones | unchanged (+2 % / +5 %) |
| Global 30 / 60 / 90 / 120 found, 100 / 1,000 / 10,000 freed: 1 Ember each | removed (they paid only an Ember) |
| Global 140 found (rev 148): 1 Ember | Income Rush 15 min (`Economy.ALBUM_GLOBAL = { [140] = 15 }`) |
| `<zone>.found12` (8 rows): Ember bound to the zone | Income Rush 10 min (`Achievements.FOUND_RUSH`) |
| `gen.research` (research level 4): Ember for the newest zone | Income Rush 15 min (`Achievements.RESEARCH_RUSH`) |

The minutes match the three rev 111 grants (10 / 15 / 15). Income Rush goes through the same path as
those (`AchievementLogic.applyReward` kind `boost`: `boosts.incomeUntil` from the later of now and its
end, capped at 4 h ahead). The 140-found toast reads "Income x2 for 15 min".

## Saves

`embers` and `emberZones` stay in `Data/Template` and are still clamped on load (`Album.sanitize`, at
most 1,000), never read, synced, granted or spent, so an older server still loads a newer save. No schema
version bump. Saved claims of retired milestone ids (`found30`, `freed100`, ...) stay in `milestones` and
add nothing. Saved pets with `src = "ember"` keep it.

## Reachability without Embers

Every tier of every zone keeps a species without conditions (Catalog.spec ZON-04-AC1); night species
come at night, Aurora species in Aurora Night, the four inner-only species in the Heartwood (R25, R33,
R46). The long tails get longer without the guaranteed finds (sim numbers below).

## Sims (before = integration-10 + main, after = this branch)

- **`economy_sim --check`** (200 runs): PASSED before and after, gate failures none. G1 10/10 in
  range; zone 6 2.23 -> 2.14 h, zone 7 4.26 -> 4.17 h, zone 8 8.84 -> 8.71 h (window 7.00-9.50 h); first
  Legendary-or-rarer catch 6.31 -> 6.62 h; G2 Daily worst day 7 / session 0.811 -> 0.786 (ceiling 0.83);
  G4 stress wallet 5.47e15 both (clamp 9.01e15); free peak wallet 1.11e14 -> 6.73e13. The model now plays
  the new grants (`ACH_BOOSTS`, `ALBUM_RUSH` in `tools/sim/economy_model.mjs`); median time in the (g) run:
  Deep Research 2.04 h (200/200 runs), Grotto found12 4.16 h (131/200), Radiant Scar found12 14.70 h
  (188/200); Birch 0, Amber 8, Coral 39, Pine 94, Forge 57, Polar 0 of 200 runs reach their found12 within
  the 20 h horizon; 140 found never does. `docs/ECONOMY_SIM.md` regenerated.
- **`bestiary_sim`**: output identical (it never modelled Embers; only its header text changed).
- **`overworld_sim`** (100 runs, rev 148 catalogue: 148 Overworld species, Heartwood target 111), the
  collector profile, before -> after:

  | | Before (with Embers) | After (no Embers) |
  |---|---|---|
  | Found at the Scar unlock (median) | 88 | 76 |
  | 70 % | 10.5 h | 15.3 h |
  | 75 % (Heartwood), median | 17.8 h | 30.0 h |
  | 75 %, P25-P75 / P90 | 15.5-22.1 h / 25.8 h | 26.3-34.1 h / 39.6 h |
  | 75 %, after the Scar unlock | 9.2 h | 20.9 h |
  | 80 % | 46.9 h | 71.8 h |
  | 75 % with 8 other players (P90) | 13.8 h (17.1 h) | 21.4 h (27.5 h) |
  | Found via Embers by 75 % | 18 | - |

  The progressor (farms only its top zone) never reaches 75 % in either case. **Open owner question:**
  without the guaranteed finds the Heartwood opens about 12 h of play later for a dedicated collector.
  Options (not applied): keep 75 %; lower the share (70 % = 15.3 h here); or another discovery aid. The
  share is an owner decision (2026-12-08), so it is left as is.
- **`node --test tools/sim/`**: 45/45 pass before and after.

## Studio checklist (open; needs a Play session)

1. Walk into every unlocked zone from the pen with species left: no ember pit at any entrance, no block
   appears on entry, no "Ember" toast or trail.
2. Open the Bestiary (desktop and a phone view): the header shows "N / 152 found", the bar, the bonus
   and the next milestone only; no chips under the bar; no Ember line anywhere.
3. Achievements page: every `<zone>.found12` row and Deep Research show "Income x2 for 10 min" /
   "Income x2 for 15 min" as their reward; completing one (QA) shows that toast and the Income Rush timer.
4. Bring a QA profile to 140 found (as the Album.spec engine test "the 140-found milestone grants a 15 min
   Income Rush once" does; the `bestiary` QA command only sets the research level): the milestone toast
   reads "Income x2 for 15 min" and the boost runs once.
5. Load a saved profile with `embers > 0` and `emberZones` set: loads without errors, nothing shows.
6. Radiant Scar entrance and every zone entrance: the ground patches that used to keep clear of the pit
   spot look natural (no patch clipping the path or the barrier).
7. Run `Album.spec`, `Achievements*.spec` and `Titles.spec` in Play (`TestRunner`): the engine tests
   that skip offline (AC3 milestone, 140-found Income Rush, ACH-01-AC3) pass.
