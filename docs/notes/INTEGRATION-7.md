# Integration pass 7 (2026-12-06, offline, no Studio)

Branch `worktree-agent-a6ce7f7760212cdc5`, from main 1e84e68 (Integration 6 + synergy card pop + owner
docs). Main moved on during the pass with code as well as docs (48919ec Minecart Rat helmet, 4ea5ee3 Ember
at normal odds, owner docs, 293c02b handoff); merged before the gate (cec74f7). Main's later commits
(ce67bc0..0e0a2ba: coordinator handoffs, owner input "loading cover on join") are docs only and merged
after the gate, so main can fast-forward to this branch. After the gate: e0ae5e4 (material folds) and
8481b73 (unused require), each re-checked below. Decisions: `design/DECISIONS.md` "Integration 7".

## Merges (`git merge --no-ff`, in order)

| # | Branch (tip) | Spec | Conflicts and resolution |
|---|---|---|---|
| 1 | Heat access + false overheat `worktree-agent-a75676a72317eab68` (b1f125a) | rev 124 | Branched from 0c95670 (before Integration 6). `EconomyData.json` `thaw.rarity`: the branch's x0.8 for Legendary..Divine re-applied to main's values, so rev 115's Divine 9.2 became **7.36** (the branch had 8.5 -> 6.8): `[1, 1, 1, 1.35, 1.84, 3.04, 4.16, 5.2, 7.36]`; its comment and GAME_SPEC R14 / revision 124 restate it with the measured times below. GAME_SPEC R14 from the branch (min(1, Heat / full)^0.6) with that factor; §3 Heat "Prices" from the branch with rev 122's "Solar Forge refitted to 7.6T" note kept. DECISIONS, PROGRESS, LESSONS unioned. `docs/ECONOMY_SIM.md` kept main's (regenerated once at the end). Code auto-merged (BeamController, PowerController, Ice, EconomyLogic, OverheatLogic, economy_model, trace_sim). |
| 2 | OVH-03 tool stats `worktree-agent-a8979dd4918e2bc17` (30e8c67) | rev 118 | `economy_model.mjs`: the branch's power-mode `modeSeconds` kept, its comment takes rev 124's work definition; the auto-merged `thawWork` and the Heat-talent gain (0) are rev 124's. `EconomyData.json` overheat `_comment`: rev 118's petCaps / auraCap text plus rev 124's hold text (the keys `auraCap` and `shownMin`, `holdAt`, `holdTime` all present). GAME_SPEC: revision 118 before 120. DECISIONS, PROGRESS, LESSONS unioned; ECONOMY_SIM.md kept. |
| 3 | Secrets `worktree-agent-a528e16f229e5b8aa` (033c314) | rev 119 | GAME_SPEC: revision 119 between 118 and 120. DECISIONS, PROGRESS, LESSONS unioned. Code and `world/` merged clean. |
| 4 | Quick follow `worktree-agent-a9c5b60f7e6a76b77` (2af162e) | rev 126 | Header and `features.json` `spec_revision` 126 (one key); revision 126 after 124. DECISIONS, PROGRESS, LESSONS unioned. Code merged clean (FOL-05 added to the plan). |
| 5 | Ice pet one shape `worktree-agent-abf362752038b50b8` (ae9406d) | rev 127 | Header and `spec_revision` 127 (one key); revision 127 after 126. DECISIONS, PROGRESS, LESSONS unioned. Code merged clean. |
| - | main 293c02b | - | DECISIONS unioned (main's "Ember draws at normal odds" after rev 127). AlbumLogic, PetParts/Fx, Album.spec merged clean. |

After every merge: duplicate top-level function scan over `src`, `world`, `tests`, `tools`
(`build/int7/dupscan.py`: 0 each time), revision line order, a single `"spec_revision"` key,
`node tools/rbx-check.mjs` (PASS each time) and the specs of the features involved (`--dom`):

- merge 1: Heat, Overheat, OverheatEngine, Thaw, Upgrades, Economy, Power, Beam, TracePath, Ice01, Ice02,
  FocusFrame, Huddles, CoThaw: 173 passed, 0 failed, 17 skipped. `trace_sim --times` and `--only pipe
  --check`: PASS; `economy_model` tests 32 / 0.
- merge 2: Upgrades, Power, Ovh03, PetMeta, SkillFx, Fol02, Overheat, OverheatEngine, Heat, PetsPanel,
  Thaw, Economy, Huddles, Achievements, AchievementsUi, Album, BestiaryResearch, Data, Ftu01, HeatHud,
  PetMetaEngine, PlaceLogic, Purchases, Qlt03, Rename, Shop, Spark, Style, Titles: 268 / 0 / 31.
  `node --test tools/sim/` 45 / 0; `trace_sim --only overheat --check` PASS (writes
  `tools/sim/out/overheat_rates.json`, which `economy_sim` now needs); `economy_sim --check` on merges
  1-2: PASSED.
- merge 3: Secrets, SecretsEngine, World (incl. the SEC-02 world cases), Achievements, AchievementsUi,
  Titles, Catch, PlacementLint, Style: 123 / 1 / 8; the one failure was `Catch.spec` CAT-01-AC2 (1.08 ms
  per tick, CPU load: economy_sim ran beside it); see the gate.
- merge 4: QuickFollow, PetFollow, PetsPanel, Fol02, PlaceLogic, PetMeta, Huddles, Ovh03, UiSizes,
  PadHints: 82 / 0 / 5; Ftu01, PetSort, Qlt02, Rename, TradeHooks pass, Pets01 / Pets02 fail to load
  offline as in the baseline (HttpService).
- merge 5: IceLod, IceSilhouette, Cnt02, Ice01, Ice02, Reveal, CoThaw, Seams: 48 / 2 / 13; both failures
  are the two `Cnt02.spec` cases in the baseline.
- main: Album, BestiaryResearch, Embers: 22 / 0 / 4.

## Rarity factor and thaw times (rev 124 x rev 115)

`lune run tools/sim/trace_sim.luau --times` after merge 1 (Sanctuary, top heater 3M, Beam 20, mouse,
median s, with / without the Owl Parliament + Hearth kit):

| Rarity | Factor (was) | Core with kit / without |
|---|---|---|
| Epic | 1.35 (1.35) | 11.8 / 13.9 |
| Legendary | 1.84 (2.3) | 14.3 / 17.8 |
| Mythic | 3.04 (3.8) | 20.9 / 27.3 |
| Celestial | 4.16 (5.2) | 28.4 / 37.0 |
| Transcendent | 5.2 (6.5) | 34.2 / 45.1 |
| Divine | **7.36** (9.2) | **46.1** / 62.2 |

Gate "Divine core, top heater with the synergy kit, 45 s +- 15 %": PASS at 46.1 s. Common small / medium
1.7 / 2.2 s with the kit (3.5 s medium without). ICE-07 class times at full-speed heat (active hand):
small 3.20, medium 5.10, large 7.15, titan 9.35, core 12.05 s (all within 15 %). The branch alone (before
rev 115's corridor) had Divine 6.8 at 45.3 s; Integration 6 had Divine 9.2 at 39.8 s with the Heat
speed-up.

## Spec revisions

GAME_SPEC header and `features.json` `spec_revision`: 127 (one key). Revision lines 118, 119, 124, 126
and 127 appear once each, in numeric order with the earlier ones (... 117, 118, 119, 120, 121, 122, 123,
124, 126, 127). Still in other branches: 125 thaw feel, 128 Starter Pack / Thaw Charge removal, 129
synergy kinds, 130 Ember marker / exhibit size.

`game-plan validate`: ok, 101 features (100 + FOL-05), 0 warnings, ids unique. `game-plan guard --base
aac9d7c`: ok, "spec revision 114 -> 127".

## Final gate (`build/int7/merge-gate.sh int7-final` on cec74f7)

A copy of Integration 6's gate (`build/int7/merge-gate.sh`, gitignored) that also runs `trace_sim --only
pipe --check`, keeps every sim's full output (`build/int7/*-int7-final.*`) and lists each failing cell.

- rbx-check: PASS, 0 errors, **1 warning**: `AlbumLogic.luau:35` unused `Rarities` (main's Ember commit
  4ea5ee3 removed its use). Fixed after the gate (the require removed): 0 warnings.
- `game-plan validate`: ok, 101 features, 0 warnings.
- trace_sim `--check`: PASS, every gate. ICE-07 class times small 3.20, medium 5.10, large 7.15, titan
  9.35, core 12.05 s (within 15 %); Divine core, top heater with the synergy kit, 46.1 s (45 s +- 15 %).
- trace_sim `--only pipe --check`: PASS. Honest: 28 / 120 overheat, 0 without the bar at 90 % first, 0
  server holds, bar at most 1.6 % under the server's meter; divergent client: with the hold 12 / 60
  overheat, 0 without the bar at 90 %; without the hold 3 (the repro).
- economy_sim `--check`: PASSED (no refit; G1 10/10, G2 Daily worst 0.762, gate failures none).
  `docs/ECONOMY_SIM.md` regenerated from this run (`--check --md`); every changed line against the OVH-03
  branch's report is a number (pacing, overheat time saved, huddles, G4), explained by rev 124 (no Heat
  speed-up, top-heater thaws no longer at the 0.6 s floor) and the rarity factors.
- `node --test tools/sim/`: 45 pass, 0 fail (economy_model 32 of them).
- catch_sim `--runs 30 --check`: FAILED on exactly the three known cut cells: cut zone 7 71 % of chases
  loop (limit 70 %), cut zone 7 3.27 owner orbits / min and cut zone 8 4.42 (limit 2). No other cell.
- DOM specs (`--dom`, every spec): 878 passed, 39 failed, 135 skipped. New vs `dom-baseline-625f26a.txt`:
  the two known `PetBuilder.spec` edge-contact failures, and **`Materials.spec` "a fresh build: ... <= 8
  per area"**: rev 119's secret props took the hub to 9 materials (the star stone's Slate folds to Rock)
  and the Sanctuary to 10 (the stone lantern's Rock and moss Grass, the shrine roof's Brick). The secrets
  branch had not run Materials.spec. Fixed after the gate in `Config/MaterialPalette` `areaFold`, the
  palette's own per-area mechanism: hub Rock -> Cobblestone (the hub's rocks already are), Sanctuary Rock
  -> Sandstone (its terrace stone, as Coral's reef) and Grass -> SmoothPlastic (the lantern's one moss
  part); the shrine roof keeps its tiles. Hub 8 and Sanctuary 8 materials. CAT-01-AC2 passed (no
  re-run). Integration 6 had 844 / 38 / 128: +34 passing from the merged branches' new cases.
- After the two fixes: rbx-check PASS (0 errors, 0 warnings); Materials, World, Secrets, SecretsEngine,
  PlacementLint, Album 70 / 0 / 11; BestiaryResearch, Conditions, Heat, PetMeta, Rar01, RunnerGround,
  Soc02, TopSpeedGate, Vents, Wishlist 72 / 0 / 9. The sims read neither module.

Gate PASS except the three open CAT-03-AC9 cut cells (owner decision pending), after the two fixes.

## Studio checklist index, batch A (one Rojo sync of this branch)

Integration 4's, 5's and 6's indexes (`docs/notes/INTEGRATION-4.md`, `INTEGRATION-5.md`, `INTEGRATION-6.md`
"Studio checklist index, batch A") still apply; add, in this order:

1. **Full suite** on a fresh Play (`QA:Invoke("runTests")`): new or changed specs `Heat`, `Overheat`,
   `OverheatEngine` (rev 124: the client's share in every report), `Thaw`, `Upgrades`, `Ovh03` (AC2
   engine), `PetMeta`, `SkillFx`, `Secrets`, `SecretsEngine`, `World` (SEC-02 cases on Studio's layout),
   `QuickFollow`, `PetFollow` (rev 126 swap block), `IceLod`, `IceSilhouette`, `Cnt02`, `Album`.
2. **Heat access and false overheat** (rev 124): `docs/notes/HEAT-ACCESS.md` "Studio checklist" steps 1-6
   (thaw time at Heat well above need equals the Thaw Speed / boost time; a class opened early still
   slower; no "faster" text on the heater card; the bar shows full before and at an overheat; a refused
   report re-syncs the bar; no `hold` in `traceRejects` in an honest session). Also time a Divine core
   with the top heater and the kit (expected about 46 s, trace_sim).
3. **Tool stats** (rev 118): `docs/notes/OVH-03.md` "Studio checklist" steps 1-5 (AC2 engine, AC4 with
   3 clients and the Frost aura rings, AC5 Upgrades rows on the phone first, Pets detail lines, a slower
   meter with Cooling 7).
4. **Secrets** (rev 119): `docs/notes/SEC-01.md` "Studio checklist" steps 0-8 (rebuild, 19 anchors and
   `Missing_* = 0`, fixed cameras per prop to an opus visual-review subagent, SpatialAudit, routes on foot
   incl. a tall avatar, finds by rule, the dig secret, both chains per player, no client leak).
5. **Quick follow** (rev 126): `docs/notes/QUICK-FOLLOW.md` "Studio checklist" steps 1-6 (phone 667 x 375
   first: strip, toggle, swap mode, traded pet, detail page; desktop and laptop; 1 slot; gamepad only;
   console clean).
6. **Ice pet one shape** (rev 127): `docs/notes/SILHOUETTE-LOD.md` "Studio checklist" steps 1-5 (walk-ups
   from 150 studs for every body plan, crab / star / jelly / octopus / snail / hydra / serpent first; the
   phone; `IceQA` stats with no rebuilds; parts per zone; phone >= 30 FPS, else option (b)).
7. **Secret prop materials** (this pass): in SEC-01 step 2's fixed cameras, check that the hub star stone
   (`sec.starStones#1`, now Cobblestone) and the Sanctuary stone lantern (`sec.lanternPath#4`, Sandstone,
   painted moss) still read as carved stone in their zone's look.

## Open after this pass

- **Economy windows (free (g) medians, no refit):** first pet 27 s, Heat Gun 58 s, exhibit full 90 s, zone 2
  6.0 min (window 4.0-6.0: at its upper edge), zone 3 16.6 min, 4 36.2 min, 5 68.2 min, 6 2.11 h, 7 3.96 h,
  8 8.12 h (main: 5.9 min, 16.1, 35.8, 67.7, 2.13 h, 4.01 h, 8.16 h). Comets farm zone 10/10 (any zone,
  reported only: zone 8 9.67 h, over its window); Tool sink 15.0 % of the Coins spent; G4 x24 wallet
  4.28e15 (clamp 9.01e15).
- **Economy pass (queued, not done here):** no price was refitted. OVH-03 asked for `economy_refit
  --match <main> --ovh` after rev 124; the coordinator's queued economy pass (thaw x2, rarity factors,
  Epic+ income x3.75) should include it. The rarity factor 7.36 is an integration value that the economy
  pass replaces.
- **Rev 124 owner calls** (`docs/notes/HEAT-ACCESS.md`): the rarity x0.8 (or accept the slower top end),
  the rev 89 vs rev 90 heater prices; camera shake vs the aim (flagged for the thaw-feel agent, rev 125).
- **OVH-03 open** (`docs/notes/OVH-03.md`): keep the rows' pacing cost or refit; the 3 % row rule;
  `overheat.petCaps` duplicating `talents.caps`.
- **SEC-01 open** (`docs/notes/SEC-01.md`): dig secret reach, client-only prompt hold, prompts for done
  steps.
- **FOL-05 open** (`docs/notes/QUICK-FOLLOW.md`): laptop detail as a page, one-slot instant swap.
- **Rev 127 open** (`docs/notes/SILHOUETTE-LOD.md`): other players' far followers still use the generic
  silhouette (owner not answered).
- **Zones 7-8 cut chaser (CAT-03-AC9)** and the stale achievement counts: as Integration 6 left them.
- `tools/sim/out/` (the measured overheat rates) is not gitignored; never commit it (or add it to
  `.gitignore` in a later change).
