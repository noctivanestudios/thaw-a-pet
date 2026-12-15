# Integration pass 8 (2026-12-06, offline, no Studio)

Branch `worktree-agent-ab4fa6506f3bde0d1`, from main 881608a (Integration 7). Main's only later commit,
bcf3df0 (coordinator handoff, docs), came in with the join loading branch, so main can fast-forward to this
branch. Decisions: `design/DECISIONS.md` "Integration 8".

## Merges (`git merge --no-ff`, in order)

| # | Branch (tip) | Spec | Conflicts and resolution |
|---|---|---|---|
| 1 | Thaw feel `worktree-agent-ad55225a3a0e10d6c` (196f260) | rev 125 | The branch already held rev 124 (merged on its own base), so it conflicted where Integration 7 resolved rev 124. `EconomyData.json`: Integration 7's rarity factors `[1, 1, 1, 1.35, 1.84, 3.04, 4.16, 5.2, 7.36]` and thaw comment (now also giving the Integration 8 time); the overheat `_comment` takes rev 125's text and keeps OVH-03's petCaps / auraCap sentence; the values (slip 0.15, shortEnd 0.35, shortRate 2, longRate 4) merged clean. GAME_SPEC: header held at 127, revision 125 placed after Integration 7's 124 (the branch's older 124 line dropped), R14 and §3 Heat "Prices" Integration 7's. DECISIONS: the branch's copy of "Spec revision 124" (a superset: it adds the thaw-feel agent's merge note) auto-merged at a different position, so Integration 7's copy was dropped (no duplicate entry). PROGRESS, LESSONS unioned; `docs/ECONOMY_SIM.md` kept (regenerated once at the end). Code merged clean (BeamController, Ice, Trace, ThawFeel, OverheatLogic, TraceLogic, SoundBank, trace_sim, trace_pipe). |
| 2 | No pet sales `feat/remove-starter-pack` (5892dc4) | rev 128 | `PowerController` Notify handler: rev 128's `function(kind)` without `chargeLook`, with rev 124's comment and no `meter = nil` (the bar stays full after an overheat). `Data/Migrate`: both requires (ToolStatsLogic from OVH-03, PurchaseLogic from rev 128). GAME_SPEC: R14 Integration 8's, R15 / R16 rev 128's, §3 Overheat "Visibly full first" (rev 124) kept beside rev 128's "Never sold". **Type error after a clean merge:** `Systems/Catch.luau` (SEC-01, rev 119, in main since Integration 7) set `CaughtInfo.paid = run.prize.bound or run.prize.paid == true`; rev 128 removed both keys from `Rewards.Prize` (luau-lsp: 3 errors). Now `paid = false` with a rev 128 comment; Secrets still reads the field. The two comments rev 128 left for the thaw-feel files (`Systems/Overheat`, `Logic/OverheatLogic`) no longer name Thaw Charge as a refusal. |
| 3 | Follow and base synergies `worktree-agent-aa76c7d23be936a09` (865d544) | rev 129 | `PetMeta/Huddles.luau`: OVH-03's kinds (Pond Pals `precision`, Tide Pool `capacity`, Shell Club `cooling`) with rev 129's `place` on every line; header = rev 129's text plus OVH-03's kind note. `tests/PetMeta.spec` SPEC_HUDDLES the same way; the HDL-01-AC3 Tide Pool case expects `sums.capacity` 0.4 (the branch had `coins`). `economy_model.mjs` comment: rev 118's Income huddle note plus rev 129's base huddles. The split rule gives the same places with the rev 106 kinds (Heat before the tool kinds before Thaw speed). Prices: see "Economy" below. |
| 4 | Ember pit, exhibit size, serpent jaw `worktree-agent-a6fc0a67077f26c4b` (d442d71) | rev 130 | `tests/World.spec`: both require blocks (rev 119 secrets, rev 130 Ember / exhibit). GAME_SPEC §4 "World size": rev 127's one-shape text plus rev 130's exhibit clause. |
| 5 | Join loading cover `worktree-agent-a9888533021692b37` (90f4530, contains main bcf3df0) | rev 131 | Docs only (header, revision line, plan counter, DECISIONS / PROGRESS / LESSONS unions). `HudController` merged clean: rev 131's Coins and top-strip gating and `layoutState` beside rev 129's `HuddleBase` refusal toast; `default.project.json` (ReplicatedFirst) and `lune_env` clean. |

After every merge: duplicate top-level function scan (`build/int8/dupscan.py` over `src`, `world`, `tests`,
`tools`: 0 each time), revision line order, one `"spec_revision"` key, no leftover conflict markers,
duplicate `## ` headings in DECISIONS / LESSONS (none after merge 1's fix), `node tools/rbx-check.mjs` (PASS,
0 errors, 0 warnings each time; merge 2 after the Catch fix) and the specs of the features involved (`--dom`):

- merge 1: ThawFeel, Heat, Overheat, OverheatEngine, Thaw, Upgrades, Economy, Power, Beam, TracePath,
  FocusFrame, SeamLayout, Ice01, Ice02, CoThaw, Huddles, Ovh03, SkillFx: 215 passed, 0 failed, 19 skipped.
  `trace_sim --check` PASS (incl. times), `--only pipe --check` PASS, `node --test tools/sim/` 45 / 0,
  `economy_sim --check` PASSED (free (g) zone 8 8.37 h; Integration 7 8.12 h).
- merge 2: NoPetSales, Purchases, PurchasesEngine, Shop, ShopEngine, Power, Ice02, Qlt03, Qlt03Engine,
  Integration, PadHints, OverheatEngine, Overheat, Ftu01, Spark, AchievementsEngine, CatchEngine,
  CoThawEngine, PetFollow, PetMeta, PetMetaEngine, PetsPanel, Wth02, Arc01, Data, ThawFeel, Beam,
  FocusFrame, Secrets, SecretsEngine, Titles, Achievements: 245 / 1 / 61; the failure is Arc01 ARC-01-AC3
  (HttpService offline, in the baseline).
- merge 3: Huddles, PetMeta, PetMetaEngine, Heat, Achievements, AchievementsUi, Exhibit, PetsPanel,
  QuickFollow, PetFollow, Fol02, PlaceLogic, Ovh03, Upgrades, Economy, Zones, Titles, BestiaryResearch,
  UiSizes, PadHints, Data, Shop: 174 / 2 / 16; Exhibit.spec does not load offline (HttpService) and
  Zones.spec ZON-01 analytics (AnalyticsService), both in the baseline. `node --test tools/sim/` 45 / 0;
  `economy_sim --check` PASSED.
- merge 4: EmberMark, ExhibitSize, Cnt02, Album, BestiaryResearch, World, Exhibit, Pets01, PetMeta, Huddles,
  Materials, PlacementLint, Secrets, SecretsEngine, Embers, Seams, Reveal: 138 / 4 / 14; the four are the
  baseline's two Cnt02 cases and Exhibit / Pets01 (HttpService offline).
- merge 5: JoinCover, HeatHud, Ui, UiSizes, WeatherHud, PadHints, Guide, Jui01, Huddles, QuickFollow:
  80 / 0 / 2.

## Thaw times after rev 125 (re-measured, not copied)

`trace_sim --check` "times" after merge 1 and again in the gate (identical): Sanctuary, top heater 3M,
Thaw Speed 20, mouse, median s, with / without the Owl Parliament + Hearth kit. Rev 125's warm-up (0.4 ->
0.12 s) and burst grace (0.5 -> 0.2 s) take 1-2 s off every block; the rarity factors are Integration 7's.

| Rarity | Core with kit / without (Integration 7) |
|---|---|
| Epic | 10.2 / 12.7 (11.8 / 13.9) |
| Legendary | 13.0 / 16.8 (14.3 / 17.8) |
| Mythic | 19.8 / 26.3 (20.9 / 27.3) |
| Celestial | 26.7 / 35.7 (28.4 / 37.0) |
| Transcendent | 32.4 / 44.0 (34.2 / 45.1) |
| Divine | **44.4** / 61.0 (46.1 / 62.2) |

Gate "Divine core, top heater with the kit, 45 s +- 15 %": PASS at 44.4 s. Common small / medium 1.6 / 2.0 s
with the kit, medium 3.0 s without. ICE-07 class times (active hand): small 3.22, medium 5.12, large 7.10,
titan 9.10, core 12.00 s (within 15 %). GAME_SPEC R14 "Measured" and the EconomyData thaw comment restate
these with the Integration 7 values in brackets.

Overheat (rev 125, reported by trace_sim, not gated): careful hands 0 / 1680 in every mode; the novice
(two 1 s sweeps a layer) overheats 22.1 % in Normal and 65.7 % in Overdrive across zones 2-8 (Integration 7:
0 % and 3 %); still miss 59 / 140 in Normal. Pipe: honest 30 / 120 overheat, 0 without the bar at 90 %, 0
server holds, bar at most 2.4 % under the server's meter; divergent client with the hold 15 / 60, without
it 3 (the repro).

## Economy (rev 129 prices, no refit)

Rev 129 refitted zone unlocks 5-8 and heaters 6-10 with `economy_refit --match` against its own base
(c919f0e, before Integration 7): Forge 14M, Grotto 490M, Polar 15B, Sanctuary 360B; Plasma Reactor 6.3M,
Star Furnace 190M, Comet Torch 2.6B, Nova Lance 120B, Solar Forge 5.9T (were 16M, 630M, 18B, 480B; 6.4M,
240M, 3.4B, 160B, 7.6T). The prices merged without a conflict (main had not moved them since). Per the
brief the merged tree was checked before any refit: `economy_sim --check` **PASSED** after merge 3 (G1
10/10; zone 8 8.57 h, comets zone 8 9.22 h; G2 Daily worst 0.768; G4 x24 wallet 4.42e15), so **no refit**
(`economy_refit --match 881608a --ovh` not run; a 881608a tree was extracted to `build/int8/match-881608a`
for it and is unused). Biomes and the pinned Field Notes rewards already carry the rev 129 prices (c43e97d:
pine 280K, forge 9.8M, grotto 300M, polar 7.2B, sanctum 220B); GAME_SPEC §3 Heat "Prices (G4)" now notes
rev 129's Solar Forge 5.9T and the Integration 8 stress wallet. `docs/ECONOMY_SIM.md` regenerated once
from the gate run.

## Final gate (`build/int8/merge-gate.sh int8-final` on 6cc2c8b)

A copy of Integration 7's gate (`build/int8/merge-gate.sh`, `all-specs.sh`, gitignored, pointed at this
worktree); full outputs in `build/int8/*-int8-final.*`.

- rbx-check (`--fix`): PASS, 0 errors, 0 warnings; StyLua changed no file.
- `game-plan validate`: ok, 102 features, 0 warnings.
- trace_sim `--check`: PASS, every gate. ICE-07 small 3.22, medium 5.12, large 7.10, titan 9.10, core
  12.00 s; Divine core, top heater with the kit, 44.4 s (45 s +- 15 %); careful hands 0 / 1680; still miss
  59 / 140 vs novice 31 / 140.
- trace_sim `--only pipe --check`: PASS (honest 30 / 120 overheat, 0 without the bar at 90 % first, 0
  server holds, bar at most 2.4 % under the server's meter; divergent client 15 / 60 with the hold, 3
  without).
- economy_sim `--check`: PASSED, no refit (G1 10/10; G2 Daily worst 0.768; G4 x24 wallet 4.42e15; gate
  failures none). Free (g) medians: first pet 27 s, Heat Gun 58 s, exhibit full 90 s, zone 2 6.0 min
  (window 4.0-6.0, its upper edge), zone 3 16.6 min, 4 36.2 min, 5 68.9 min, 6 2.12 h, 7 4.10 h, 8 8.57 h
  (Integration 7: 6.0 min, 16.6, 36.2, 68.2, 2.11 h, 3.96 h, 8.12 h); comets farm zone 10/10, zone 8 9.22
  h. Tool sink 18.1 % of the Coins spent (Integration 7 15.0 %). `docs/ECONOMY_SIM.md` regenerated from
  this run (`--check --md`).
- `node --test tools/sim/`: 45 pass, 0 fail.
- catch_sim `--runs 30 --check`: FAILED on exactly the three known cut cells: cut zone 7 71 % of chases
  loop (limit 70 %), cut zone 7 3.27 owner orbits / min and cut zone 8 4.42 (limit 2). No other cell.
- DOM specs (`--dom`, every spec): 902 passed, 38 failed, 132 skipped (Integration 7: 878 / 39 / 135).
  New vs `dom-baseline-625f26a.txt`: only the two known `PetBuilder.spec` edge-contact failures ("no thin
  part is stuck on by an edge or a corner alone", "the edge check catches a fin on its edge and passes a
  sunk or lying one"). Catch.spec CAT-01-AC2 passed (no re-run needed). Pre-existing, as in the baseline:
  Exhibit, Pets01 and Pets02 do not load offline (HttpService), Arc01 AC3 and Zones ZON-01 analytics
  (HttpService / AnalyticsService offline), Cnt02 (2), PetAnim (14), PetBuilder (8 more), Analytics,
  BandClear, Heaters (2), Lighting, Products, QA. The baseline's Qlt03 "Starter Pack card shows the grade"
  case is gone with rev 128.

Gate PASS except the three open CAT-03-AC9 cut cells (owner decision pending) and the known baseline /
offline failures.

## Spec revisions

GAME_SPEC header and `features.json` `spec_revision`: 131 (one key). Revision lines 125, 128, 129, 130 and
131 appear once each, in numeric order after 124, 126, 127 (100-131; no revision 113 line, as on main). `game-plan
validate`: ok, 102 features (101 + JOIN-01), 0 warnings; feature ids and 358 acceptance ids unique.
`game-plan guard --base aac9d7c`: ok, "spec revision 114 -> 131".

## Studio checklist index, batch A (one Rojo sync of this branch)

Integration 4-7's indexes (`docs/notes/INTEGRATION-4.md` .. `INTEGRATION-7.md`, "Studio checklist index")
still apply; add, in this order:

1. **Full suite** on a fresh Play (`QA:Invoke("runTests")`): new or changed specs `ThawFeel`, `Overheat`,
   `OverheatEngine`, `TracePath`, `SeamLayout`, `FocusFrame`, `Beam` (rev 125); `NoPetSales`, `Purchases`,
   `PurchasesEngine`, `Shop`, `ShopEngine`, `Qlt03`, `Qlt03Engine`, `Integration`, `Power`, `Ice02` (rev
   128); `PetMeta`, `PetMetaEngine` (HDL engine refusals and the Heat huddle on show), `Huddles`,
   `Achievements` (rev 129 note rewards); `EmberMark`, `ExhibitSize`, `Exhibit`, `Pets01`, `Cnt02`,
   `World` (rev 130; Exhibit and Pets01 load only in Studio); `JoinCover` (rev 131).
2. **Thaw feel** (rev 125): `docs/notes/THAW-FEEL.md` "Studio feel checklist" steps 1-11 (real mouse, phone
   667 x 375 and desktop). First prove the five sound ids with the roblox-sfx probe (IsLoaded, measured
   `TimeLength` inside the band, a listen), then set id, `length` and `verified = true` in
   `Config/SoundBank` and log them in `docs/ASSET_LOG.md`:
   `seam_tick` 118800406096048 (alt 9114619050), `seam_click` 9114619224 (alt 9114619221), `beam_strain`
   9114246115 (alts 126321934365548, 120250063764346), `overheat_warn` 16903690359 (alt 17761221095),
   `overheat_burst` 108173766941619 (alt 116116966966331). Also time a Divine core with the top heater and
   the kit (expected about 44 s) and watch how often a normal player overheats in zones 5-8 (the novice
   model overheats 22 % in Normal).
3. **No pet sales** (rev 128): the Shop has no Starter Pack card and no chip after the first zone unlock;
   Thaw focus has no Charge button or confirm card on phone and desktop (the tool cluster and the overheat
   bar keep their places, 12 px gaps); `NoPetSales`, `PurchasesEngine` and `Qlt03Engine` pass in Play; no
   console error from the removed `chargeLook` / `charge` actions. Owner TODO from DECISIONS rev 128: paste
   real ids into `Products.retired` if either product was ever created on Roblox, and archive it there.
4. **Synergy kinds** (rev 129): `docs/notes/SYNERGY-KINDS.md` "Studio checklist" steps 1-7 (PetMetaEngine in
   Play, Tide Pool base row / card, Put on base with a full base and with no room, Show best keeps a base
   synergy, Pond Pals follow, tab line on every frame, followers taken by Put on base leave the formation).
   Note: the base / follow kinds there are the rev 106 kinds (Tide Pool Overheat limit, Shell Club Cooling,
   Pond Pals Precision). Also read the new zone and heater prices on the Upgrades and zone cards (Forge 14M,
   Solar Forge 5.9T).
5. **Ember pit, exhibit size, serpent jaw** (rev 130): `docs/notes/EMBER-EXHIBIT-JAW.md` "Studio checklist"
   (A exhibit at real size with the fixed cameras, the Ember pits per zone, Bestiary chips, the serpent
   heads), screenshots to an opus visual-review subagent.
6. **Join loading cover** (rev 131): `docs/notes/JOIN-LOADING.md` "Studio checklist" steps 1-8 (phone first,
   desktop at the owner's 1970 x 1100 with the `[Hud] top strip waits` line, Reduced Motion, slow network,
   the 15 s timeout path, tablet / console, gamepad while joining, respawn).

## Open after this pass

- **Studio batch A** (index above): nothing of revs 125, 128-131 has been seen in Studio; the five rev 125
  sound ids stay `verified = false` (silent) until proven.
- **Rev 125 overheat harshness (owner / coordinator call):** the novice model now overheats 22 % in Normal
  and 66 % in Overdrive across zones 2-8 (Integration 7: 0 % and 3 %); knobs `overheat.slip`,
  `shortRate`, `longRate`. Also open from `docs/notes/THAW-FEEL.md` / DECISIONS rev 125: a reserver's own
  Core re-entry keeps the reserved face.
- **Rev 128 owner TODO:** if the Starter Pack or Thaw Charge was ever created on Roblox, paste its id into
  `Products.retired` and archive it in the Creator Dashboard (agents do not write there).
- **Rev 129 owner questions** (`docs/notes/SYNERGY-KINDS.md`): Put on base replacing the lowest earners;
  the split; base synergies stronger than follow ones (the model never places Tide Pool, Temple Keepers or
  Burrow Buddies).
- **Rev 130 owner questions** (`docs/notes/EMBER-EXHIBIT-JAW.md`): base scale 0.6 (tiny pets smaller, every
  huge pet capped), shorter icicles, a free Ember's pit at every eligible zone; future pen decor behind z
  11.2.
- **Rev 131 open** (`docs/notes/JOIN-LOADING.md`): the owner answered the minimum cover time on main
  2bf8972 (merged here, docs only): at least 1 s from the cover's first frame; not built yet (the
  coordinator applies it after this integration). FTUE prompts and music still start under the cover.
- **Economy:** zone 2 at 6.0 min sits at its window's upper edge; OVH-03's tool row prices (fixed draft values in
  EconomyData) did not move with rev 129's lower unlocks (Forge -12 %, Grotto -22 %, Polar -17 %, Sanctuary
  -25 %), so the rows are a larger share of each unlock and the tool sink rose from 15.2 % (after merge 1)
  to 18.1 %; the queued economy pass (thaw x2, rarity factors, Epic+ income,
  OVH-03's rows) is still not done and replaces the integration's rarity factors.
- **Zones 7-8 cut chaser (CAT-03-AC9)** and the stale achievement counts: as Integration 7 left them.
- `tools/sim/out/` (measured overheat rates) is still not gitignored: never commit it.
  `build/int8/match-881608a` (an extract of 881608a for a refit that was not needed) is gitignored; delete
  it when the worktree goes.
