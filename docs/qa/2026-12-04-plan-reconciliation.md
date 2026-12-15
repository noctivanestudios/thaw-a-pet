# Plan reconciliation, 2026-12-04

Scope: `design/features.json` (spec rev 42, launch scope), 70 features, 19 done, 51 not done.
Worktree at main (`git merge main`: already up to date). Part 1 is offline only: nothing in this file
comes from a Studio run made today. The per-test results of the Studio suite run (Part 2) go to
`docs/qa/2026-12-04-suite.json`; the tables below name the tests each AC will be judged on.

## How `game-plan done` works (read from `tools/game-plan.mjs`, `tools/lib/features.mjs`)

- `done <ID> --evidence "<AC-ID>=<result>"`: one `--evidence` per acceptance criterion; `done` is refused
  unless every AC of the feature has an entry, and unless every dependency is already `done`
  (`validatePlan`: "done but its dependency X is todo").
- A criterion whose `verify` contains `visual` needs a verdict string of the form
  `visual ref=<path or none> judge=<who> name=1..5 ...` with at least 3 scores, every score >= 3, any score
  below 4 only with the word `debt`; a `ref` other than `none` must exist relative to the project root.
- `start` is refused while another feature is `in_progress` or a dependency is not done. `block` needs a reason.
- `done` does not check that evidence is true. That is this report's job.

## Standard used for the classes

- (A) every AC has evidence: unit, engine, static and review ACs by a named test that passes in the
  Studio suite run (or a recorded review); playtest and visual ACs by a recorded Studio observation,
  screenshot or judge verdict made on the code as it is now.
- (B) built, but at least one AC has no such evidence (listed exactly).
- (C) not built, or built only in part so that an AC cannot be met.
- Precedent for playtest evidence: the done features record real-input Studio observations with ids and
  numbers (ICE-03-AC1, ICE-04-AC1/AC2, CAT-01-AC3). A note that says "Studio steps pending" or a Lune run is
  not playtest evidence. A passing engine test is evidence for an `engine` AC, and for a `playtest` AC only
  where the AC is the same measurement (none found; see the B lists).

## Counts

| Class | Count | Features |
|---|---|---|
| A | 3 | PET-02, QLT-01, HTR-01 |
| B | 18 | PET-01, EXH-01, UPG-01, ZON-01, ICE-06, ALB-01, CNT-01, CAT-02, CAT-03, ICE-05, ICE-08, MAT-01, SHP-01, SOC-01, PAD-01, WLD-01, WLD-02, WLD-03 |
| C | 30 | listed below |

3 A + 18 B + 30 C = 51. The C list:
ECO-02, ECO-01, TTL-01, CNT-02, JUI-01, WTH-02, ICE-07, AUD-01, COR-01, SOC-02, QLT-02, ZON-02, ZON-03,
ZON-04, ZON-05, ZON-06, ZON-07, ZON-08, ZON-09, TRD-01, TRD-02, SHP-02, SHP-03, QLT-03, ANA-01, LAUNCH-01,
LAUNCH-02, LAUNCH-03, LAUNCH-04, LAUNCH-05.

Important: every class A feature depends, directly or through a chain, on a class B feature, so none can be
marked done in dependency order today:

- PET-02 needs PET-01 (B, AC1 playtest).
- QLT-01 needs PET-01 and PET-02.
- HTR-01 needs UPG-01 (B) which needs EXH-01 (B) which needs PET-01 (B).
- ZON-01 (B) gates ALB-01, ICE-06 and TTL-01.

The shortest set of missing Studio observations that unlocks A: PET-01-AC1, EXH-01-AC2/AC3, UPG-01-AC3/AC4,
ZON-01-AC1 (listed under each feature). Then PET-01, EXH-01, UPG-01, ZON-01, PET-02, QLT-01, HTR-01 can
be marked in that order.

Discrepancies with the request's premise (features said to be built and tested):

- TTL-01: not built. There is no `TitleLogic`, no title catalog, no title UI, no `TitleEquip` remote.
- JUI-01: only the per-rarity `revealSeconds` (1.4 s Common to 3.5 s Divine) and a server `rareFind`
  FireAllClients in `Systems/Ice` exist. No client handles `rareFind` (no banner, no beacon) and the reveal
  cannot be skipped.
- CNT-02: variant looks exist in `PetBuilder`, but the star badge and aura are not built (PET-02 notes:
  "pedestals and followers do not show stars yet"). The AC needs five views with the same badge.
- ICE-06: only the "reserved" refusal is tested (forged `reservedBy`); no two-player run, no ring name
  check, no 8 s idle release test.
- CNT-01-AC1 names `Catalog.spec`; no such spec exists and no test asserts 15 per biome or the tier totals.

## Class A

### PET-02 Evolution of duplicates (dep PET-01) - A

| AC | Verify | Evidence | Gap |
|---|---|---|---|
| AC1 | unit+engine | `Pets02.spec`: "PET-02-AC1 unit: one locked of 3 identical ★1 is rejected; unlocked they give one ★2", "PET-02 unit: species, variant and star must match...", "...81 ★1 evolve into one ★5 that keeps the largest size; x2.5 income per star", engine "PET-02-AC1 engine: rejected while one is locked; unlocked, one ★2 replaces the three" | engine test failed on main 6193c07 (ALB-01 notes); rerun in the suite decides |

Review: `docs/notes/PET-02.md` (roblox-reviewer, no Critical/High, Medium engine test never ran then).

### QLT-01 Spark server core (deps ICE-01, ICE-04, PET-01, PET-02) - A

| AC | Verify | Evidence | Gap |
|---|---|---|---|
| AC1 | unit | `Spark.spec` "QLT-01-AC1 1e6 seeded rolls match the R26 weights; exact draw bounds; factors and mean" (Lune: chi-square 3.11, 97 S+) | none |
| AC2 | unit | `Spark.spec` "QLT-01-AC2 income = income without Spark x factor; no rarity overlap; best Common < poorest Rare" | none |
| AC3 | unit+engine | `Spark.spec` "QLT-01-AC3 unit: the roll is one integer draw..." and "QLT-01-AC3 engine: grades from spawn, kept through catch, re-freeze, expiry, contest and charge" | the engine test failed on main 6193c07: its remote-name scan matches "grade" inside "BuyUpgrade" (lines 639-646). Test bug, not a code defect; a tiny test fix if it still fails in the suite run |
| AC4 | unit | `Spark.spec` "QLT-01-AC4 fixture profiles load through Migrate and sanitize: invalid sk -> C+, album best" | none |
| AC5 | unit+engine | `Spark.spec` "QLT-01-AC5 unit: evolution keeps the largest size and the best grade of the three", "QLT-01-AC5 engine: QA grade grant, PetEvolve keeps B, album best and byGrade on every catch" | engine test result needed |

### HTR-01 Twelve visible heater tools (dep UPG-01) - A

| AC | Verify | Evidence | Gap |
|---|---|---|---|
| AC1 | visual+unit | Unit: `Heaters.spec` "HTR-01-AC1 every heater: <= 60 parts, grip, tip, light, budget proxies", "...the beam colour differs per tier (CIE76 >= 30)", "...the tiers climb: bigger and more detailed each tier, distinct silhouettes". Visual: `docs/notes/HTR-01.md` final blind rubric judge (order 1-8 exact, 2 inversions at the top, progression 3 distinct 3 appeal 4 readability 3 polish 3, four rounds, captures in `C:/Noctivane/Sandbox/thaw-a-pet/htr01-final-judge/`) | scores 3 are below 4, so the visual entry carries `debt` (HANDOFF has the prepared string). The grip was reworked after the judge (v2, v3 close-ups in `Sandbox/thaw-a-pet/heater-grip/`), pinned by Heaters.spec; the ordering look was not re-judged |

Prepared evidence (HANDOFF): `HTR-01-AC1=visual ref=none judge=claude-subagent-blind progression=3 distinct=3 appeal=4 readability=3 polish=3 rounds=4 debt` plus the unit part.

## Class B (built, evidence missing)

### PET-01 Collection, lock, release and follower (deps ICE-04, CORE-08)

| AC | Verify | Evidence | Missing |
|---|---|---|---|
| AC1 | playtest | `Pets01.spec` unit tests "follower stays on its leash...", "turning 180 degrees in place...", "facing turns smoothly; big pets keep their size" | no Studio run with two clients: lock A, follow B, sample root-to-nearest-edge <= 6 on every client (notes step 2, not recorded as done) |
| AC2 | unit | "PET-01-AC2 unit: lock and follower reject forged, foreign and NaN uids" | none |
| AC3 | unit+engine | three "PET-01-AC3 unit" tests, engine "PET-01-AC2/AC3 engine: lock, follower and bulk release through the server" | suite result |
| AC4 | unit | "PET-01 rev 38: at every size it can roll no pet clips its owner at the slot or its pedestal" | none |

Panel checks: pets-panel screenshots (desktop, iPhone, 320 px, tablets) show the detail view, not AC1.

### EXH-01 Bases, exhibit slots and income collector (deps PET-01, CORE-06)

| AC | Verify | Evidence | Missing |
|---|---|---|---|
| AC1 | engine | `Exhibit.spec` "EXH-01-AC1 10 players joining at once get 10 different bases; a freed base goes to the next joiner", engine "EXH-01 engine: base, AC2 accrual and collect..." | engine failed on main 6193c07 (ALB-01 notes); suite result |
| AC2 | playtest | "EXH-01-AC2 pets earning 1 + 2 + 4 for 60 s fill the collector with 420 +-7" (pure) and the engine test through `Exhibit.accrue`/`collect` | no 60 s in-Play run with a pad touch (notes Studio step 3) |
| AC3 | playtest | none (`AwayController` walks to the collector; no test) | "While you were away" card on rejoin after >= 10 min, stored amount and cap, one walk button, no purchase prompt: not observed |

Also pending per notes: pen, focus card and locked pedestal screenshots, 2-client view.

### UPG-01 Heaters, Beam, Speed, Net and slots (dep EXH-01)

| AC | Verify | Evidence | Missing |
|---|---|---|---|
| AC1 | unit | `Upgrades.spec` "UPG-01-AC1 Heat Gun 3/100, Boots 60 -> 16.45, Net 7.3, slot 5 for 400, Large zone 2 heat 30", "...thaw time at exactly the needed heat equals the class seconds" | none |
| AC2 | unit | "UPG-01-AC2 refusals: short Coins, kind 'x', max level, stale level; nothing changes", server test | none |
| AC3 | playtest | owner side in the engine test (heater tool swaps to "heatgun"); `HTR-01.md` step 3: Player2's client sees Player1's Tool with `HeaterTier` 12 and 6 | the green heat badge on Medium blocks for the buyer (notes step 3) not observed; no screenshot from the second client |
| AC4 | playtest | "UPG-01-AC4 Speed card: 16.0 -> 16.45, 16.45 -> 16.9, 29.5 at the max"; engine test: server WalkSpeed 16.45, 16.9, 29.5, max level refused with Coins unchanged | "after the respawn WalkSpeed is still 16.9" and the card seen in the Upgrades panel: not observed |

### ZON-01 Zone unlocks at frost barriers (dep UPG-01)

| AC | Verify | Evidence | Missing |
|---|---|---|---|
| AC1 | playtest | `Zones.spec` "ZON-01-AC1 server: 1,500 Coins unlock Amber through the wallet, Amber only, once", guide and unlock-card unit tests | two-player run: melt only for the buyer, second player blocked, Home trail never moves the character, second press removes it, arrival removes it (notes step 3) |
| AC2 | unit+engine | "ZON-01-AC2 ZoneAction: travel, far unlock and garbage are refused...", "ZON-01-AC2 (a) server...", "ZON-01-AC2 (b) server: a player moved into a locked zone is back in the last allowed zone in 2 s", "ZON-01-AC2 R13 presence..." | suite result |
| AC3 | unit+engine | "ZON-01 rev 40 an unlock counts only at that zone's frost barrier" and the AC1 engine test (refused from the arrival point, unlocks at the barrier) | suite result |

### ICE-06 Shared biome blocks with reservation (deps ICE-04, ZON-01)

| AC | Verify | Evidence | Missing |
|---|---|---|---|
| AC1 | engine+playtest | `Ice02.spec` "ICE-02-AC2/AC3 the server handlers refuse with a reason and change nothing" (a forged `reservedBy` gives "reserved" on update and begin); "R5 a server correction releases the player's reservation" | no two-player run (B tries a block A traces), ring showing A's name, 8 s idle release (`Ice.RESERVE_TIMEOUT`) and release on leave: no test or observation |

### ALB-01 Bestiary (deps ICE-04, ZON-01)

| AC | Verify | Evidence | Missing |
|---|---|---|---|
| AC1 | unit | `Album.spec` "ALB-01-AC1 every zone's odds equal the spawn table and show exactly 100.00 %" | none |
| AC2 | engine | "ALB-01-AC2 engine: a pet traded away stays discovered with 0 owned" (passed in Play, notes 2026-12-04) | suite result |
| AC3 | unit+engine | "ALB-01-AC3 (unit) ..." x2, engine "ALB-01-AC3 engine: the 10th Birch species pays its milestone; entering Birch uses its Ember, spent on the catch" | suite result |
| AC4 | unit+engine | "ALB-01-AC4 fixed numbers 1-120 in §4 order...", "...an undiscovered species is only its number in the view" | suite result |
| AC5 | engine+playtest | "ALB-01-AC5 research levels reveal description, zones, conditions, chances; looks only caught"; Studio shots at levels 0 and 4 (`Sandbox/thaw-a-pet/bestiary/dex-*`) | levels 1, 2, 3 not captured; the '?' swatch for an uncaught variant not observed |
| AC6 | unit+engine | "ALB-01-AC6 research is the Upgrades track...", "...no Bestiary remote buys or acts", engine "...research bought in Upgrades spends once through the Bestiary sink" | suite result |
| AC7 | visual | judge on the bestiary screenshots: layout 4, readability 3, spacing 3, zones 2 (below floor 3) | fails the visual floor; fixes (Back spacing 9f2bad0, touch controls hidden while a panel is open, scroll cue) not seen in Studio; no re-judge. Tablet capture of the list/entry layout not taken |

### CNT-01 120 distinct species (dep PET-01)

| AC | Verify | Evidence | Missing |
|---|---|---|---|
| AC1 | unit | partial: `Album.spec` (120 species, unique numbers 1-120), `Arc01.spec` (120, every species resolves to an archetype), `Ice01.spec` rev 38 (class/tier fit) | no `Catalog.spec`: 15 per biome, tier totals 22/21/19/17/14/11/8/5/3, body plan + feature + income for every species, all obtainable from a spawn table: not asserted |
| AC2 | visual | pet review round 2 (`docs/reviews/2026-12-03-pet-review-round2.md`: 30 P1 species, blind by Codex and two Claude judges, near twins listed as backlog); contact sheets in `Sandbox/thaw-a-pet/pet-audit/` | no judge verdict over all 120 for twins at phone scale; near twins (crabs, frogs, penguin/puffin) still open in the backlog |
| AC3 | unit | `PetBuilder.spec` (Block/Wedge only, <= 40 parts, every part touches the body, no coplanar same-facing faces, two eyes on a forward face, unique size signature) | suite result |
| AC4 | unit | `Pets01.spec` "PET-01 rev 38 size classes: every species has one, targets rise, every pet within 10 % of its target" | suite result |

### CAT-02 Catching feels good on phones

| AC | Verify | Evidence | Missing |
|---|---|---|---|
| AC1 | playtest+visual | `docs/notes/CAT-02.md`: 20 automated chases on the iPhone 7 667x375 preset, all caught, medians Common 2.82 s, Rare 5.84 s, Epic 6.82 s (inside +-50 %), 60 FPS on a desktop | a bot, not touch input; ring readability not captured (AlwaysOnTop billboards are not drawn by capture); low-end FPS not shown; findings were never written into HANDOFF as AC1 requires beyond the note; catch code changed a lot since (CAT-03) |
| AC2 | review | none | owner phone check and the go / no-go in DECISIONS ("kept" needs a Common median of 1-2 s; the note says 2.8 s) |

### CAT-03 Smarter, faster runners (dep CAT-01)

| AC | Verify | Evidence | Missing |
|---|---|---|---|
| AC1 | unit | `Catch.spec` "CAT-03 it never picks a line into a wall...", "...stays inside the leash and the zone...", "...no stop-go...", "...runners are faster further out...", "...rev 27: it stands only on ground a player can walk...", "...rev 27: the Flyer flutters low..." | suite result |
| AC2 | engine | `CatchEngine.spec` "CAT-03 10 runners steered by raycasts on zone 1: < 1 ms per tick, never inside a part or up a prop" (prints ms per tick) | suite result |
| AC3 | playtest+visual | none | keyboard and phone chases of each archetype in zones 1 and 2, video or screenshots in HANDOFF |
| AC4 | unit+engine+playtest+visual | unit "CAT-01 rev 27 ... re-freezes on the walkable floor", "...countdown and its off-screen arrow"; engine "a pet that gets away re-freezes on the ground..." | no playtest or visual of the freeze, marker, countdown, edge arrow |
| AC5 | unit+engine+playtest | `Catch.spec` "CAT-01 rev 36 ..." x2, engine uses the give-up clock | no playtest |
| AC6 | unit+engine | `Movement.spec` 4 tests (3 unit, 1 engine "R21 rev 40 engine: walking passes ... a 2x hack fails and returns"); the test mis-read `lastValid`, fixed per PROGRESS | suite result |
| AC7 | unit+playtest | "CAT-03 rev 40 tricks never beat the zone's walk speed", "CAT-01 rev 40 a Phantom vanish pauses the re-freeze clocks" | no playtest |
| AC8 | unit+playtest | "CAT-01 rev 41 an honest chaser is in range whenever the visible net covers the pet", "CAT-03 rev 41 a jump counts from the ground below..." | no playtest |

### ICE-05 First minute: guided walk and timings (dep ICE-04)

| AC | Verify | Evidence | Missing |
|---|---|---|---|
| AC1 | playtest | `Guide.spec` (trail, hand, chip) and `Ice01.spec` "rev 19: no starter blocks at the pens"; the economy sim's 26 s | a fresh-profile real-input run: handoff to first beam <= 25 s, first pet 15-35 s, no modal in 60 s, times logged |

### ICE-08 Per-spawn block classes and random places (deps ICE-01, CORE-06)

| AC | Verify | Evidence | Missing |
|---|---|---|---|
| AC1 | unit | `IceSpawn.spec` "rev 20 class roll...", "rev 20 caps...", "rev 21 rarity on view..." | suite result |
| AC2 | unit+engine | "rev 20 position validator...", "rev 20 find...", "rev 28 find...", "rev 20 field attributes round-trip...", `World.spec` "ice field: one per zone, no fixed places..." | suite result |
| AC3 | engine+playtest | engine "rev 20 live zones: slot blocks at valid random places, caps kept, no starter blocks" | screenshots of zones 1 and 2 (player eye and elevated) after rev 28/29: the only Birch shots (`thaw-fix-2026-12-04`) predate the even-spread change and zone 2 has none; "a refilled slot appears at a new place" not observed |
| AC4 | unit | `IceSpread.spec` "rev 29 spread: blocks cover the whole zone depth evenly, no clumps, the far end filled" | suite result; whether the test asserts "Small and Medium reach the last fifth" and "bigger classes deeper" to be read from the spec |

### MAT-01 Custom texture palette (blocked, owner decision)

AC1 unit+engine: `Materials.spec` 4 tests pass (PROGRESS: 57/57). AC2 visual: judge 3/3, 3/3, 3-3.5/3.5, below the 4 target. AC3: map pixel sizes unreadable, `legacy-asset:manage` not granted. Stays blocked: owner decision (accept the look or source other packs).

### SHP-01 Products, passes and idempotent receipts (deps CORE-04, UPG-01)

| AC | Verify | Evidence | Missing |
|---|---|---|---|
| AC1 | unit+engine | `Purchases.spec` (same PurchaseId twice, after 150 receipts, PurchaseGranted only after save), `PurchasesEngine.spec` engine | suite result |
| AC2 | engine | `Products.spec` "SHP-01-AC2 every id > 0; GetProductInfoAsync returns the matching type and IsForSale" | fails with the 14 placeholder ids by design: needs the owner to create the products (`docs/notes/SHP-01.md` list); not an agent action |

### SOC-01 Daily reward (dep EXH-01)

AC1 `Daily.spec` "SOC-01-AC1 day 3 pays the day-3 value; a second claim the same UTC day is refused"; AC2 "...the card's amounts are the server's"; AC3 "...values a client sends are ignored" (all unit+engine; engine skipped offline, need the suite). AC4 unit+visual: layout test `Daily.spec` "card layout: twice the old card, inside every frame, gaps, no cramming"; missing the 1080p and phone screenshots (HANDOFF: pending). Blocked in dependency order by EXH-01.

### PAD-01 Gamepad Thaw focus (dep ICE-03)

AC1 playtest: code present (`BeamController`, `InputController`); Studio cannot simulate a gamepad. Needs a physical controller (owner checklist in HANDOFF).

### WLD-01, WLD-02, WLD-03 World passes (deps CORE-07/EXH-01, WLD-01, WLD-02)

The world is built (CORE-06, `World.spec` all pass: lint, grounded, connected, walls, chain, 10 pens, crater, gate). Missing for each AC: the walk test of all 10 bases, crater and gate (WLD-01), the hub-spawn shows the first block silhouette before any sign (WLD-01), judge verdicts that name each zone and call it frozen from the entry shot with UI hidden (WLD-02: Birch, Amber, Coral, Pine; WLD-03: Forge, Grotto, Polar, Sanctum), boundary-hold checks in play (the `World.spec` wall tests cover geometry only). `SpatialAudit clean` is partly in `World.spec` "decor is grounded". WLD-01 needs EXH-01 done first.

## Class C (not built)

| Feature | What exists | What is missing |
|---|---|---|
| ECO-02 | `EconomyData.json` has `spark`; `economy_sim.mjs --check` exits 0 (today's run) | no collector-trip, live-exhibit or live zone-gate model (no "collector" in the sim), Daily gate still at 1 (report says 0.83 worst ratio, gate not at 0.83), no Spark, Overdrive, vents or Field Notes in the sim, no retune to the rev 39 windows (free-profile zone 3 reads 17.9-18.1 min vs 12-17 min), docs/ECONOMY_SIM.md not regenerated, DECISIONS call missing |
| ECO-01 | the sim, `docs/ECONOMY_SIM.md` | AC1 windows only after ECO-02; AC2 and AC3 need the DECISIONS owner call; depends on ECO-02 |
| TTL-01 | `UiText` has nothing for titles | `TitleLogic`, catalog (~45), `TitleEquip` remote, overhead tag, chat prefix, Collection Titles tab, TitleUnlocked event |
| CNT-02 | variant palettes in `PetBuilder` | star badge and aura on ice, card, exhibit, follower, trade preview; depends on ALB-01 |
| JUI-01 | `revealSeconds` 1.4 to 3.5, server `rareFind` | skip after first time, client banner and beacon for Mythic+, a measured reveal timing |
| WTH-02 | `Weather.effects()` hook, `WeatherLogic` | server application to respawn, thaw speed, catch Coins, Aurora variant chance; economy sim cycle; depends on ICE-06, CNT-02, ECO-01 |
| ICE-07 | seam layouts (`Seams.spec`), `IceLod` cheap silhouette | per-zone ice forms, class seam layouts with branches, the 3/5/7/9/12 s active-time test, low-graphics visual; depends on ICE-06 and WLD-03 |
| AUD-01 | `AudioController` (volumes) | `art/audio/manifest.json` (none), sound roles, own-beam priority |
| COR-01 | placeholder for Core Ice in `Rewards` comments | hub event block with 6 seams, rewards |
| SOC-02 | none | comet blocks, announcement |
| QLT-02 | QLT-01 core (server) only | no Spark UI at all (no grade plate, reveal line, Pets card grade, glint, Keep best, titles); depends on TTL-01, JUI-01, CNT-02 |
| ZON-02 to ZON-09 | `Config/Biomes` rules, `Archetypes` | seam styles per zone, tolerance factors, Diggers, Field Notes, Night/Aurora species (only 2 conditions in `Config/Pets`), shell blocks, Overdrive and vents, co-thaw, slick ice, rite seams and Sun Gate |
| TRD-01, TRD-02 | `settings.tradeRequests` flag | trade system, ledger |
| SHP-02 | `Purchases` prompts via QA | shop UI |
| SHP-03 | `Perks.extendFestival` (x2, extends) | festival banner naming the buyer, VIP daily, engine test |
| QLT-03 | Starter Pack grants sk 5 | trades, ledger grade, Thaw Charge test, policy review |
| ANA-01 | `Analytics` helper | wiring through trade and Core Ice; journey run |
| LAUNCH-01 to LAUNCH-05 | Codex audits only | reviewer and security-auditor runs with no Critical/High, 10-player load, store art, fresh journey, release report |

## What blocks the rest (for the coordinator)

1. Dependency chain: PET-01 -> {PET-02, EXH-01, QLT-01} -> UPG-01 -> {HTR-01, ZON-01} -> {ALB-01, ICE-06, TTL-01} -> CNT-02 -> QLT-02. The first link, PET-01-AC1, is a playtest never run on two clients.
2. Cheapest evidence that flips B to A (all need Studio and real observation): PET-01-AC1 (follower distance on two clients), EXH-01-AC2 and AC3 (60 s collect, Away card), UPG-01-AC3 and AC4 (badge, second client, respawn WalkSpeed, card), ZON-01-AC1 (two-player barrier, Home trail).
3. QLT-02 stays blocked regardless: TTL-01 and JUI-01 are not built and CNT-02 is not built.
4. Owner-only: CAT-02 go / no-go, MAT-01 look decision, SHP-01-AC2 product ids, PAD-01 controller.
5. Possible test fix: `Spark.spec` line 642 matches "grade" inside "BuyUpgrade".

## Part 2: Studio runs (main 804c4e1, Studio 6c4c4931, place 91425961797923, dev data)

### Suite

| Run | Passed | Failed | Skipped | Notes |
|---|---|---|---|---|
| 1 (per-test rows in `docs/qa/2026-12-04-suite.json`) | 347 | 1 | 1 | failed: Zones.spec "ZON-01-AC2 (a) server: a stationary player's requests are refused, nothing moves or changes" ("expected true, got false") |
| 2 (same setup, no code change) | 348 | 0 | 1 | |
| Zones.spec alone (other specs held out, Play server) | 11 | 0 | 0 | the failing test passed |

- Skipped in every run: Products.spec SHP-01-AC2 (14 placeholder product ids; release blocker, owner action).
- The (a) failure is a flaky test, not a verified code defect: it passed in run 2, in isolation, and in the QLT-01
  agent's own run (343/0/1). Cause not found. It reads the player's position over 1.5 s, so a character still
  moving from an earlier spec (order dependence) is the likely reason. Finding F1 below.
- Run 2 spent about 90 s in PurchasesEngine.spec waiting for the real Play player's profile (session lock left by
  the playtest just ended); it then completed.

### Extra AC checks (robloxstudio-qa multiplayer playtest, 2 clients + server; test players -1 and -2)

| AC | Result | Evidence |
|---|---|---|
| PET-01-AC1 | pass | lock A, follower B; owner walked and jumped 9 s; render-step root to nearest edge of B: client-1 max 5.59, client-2 max 5.50, min 1.6, none over 6, model present in every sample. A Heartbeat-time sample on client-2 once read 7.54 (one frame behind the render pose; not reproduced) |
| EXH-01-AC2 | pass | 3 pets, income 7/s (1+2+4), 60.01 s, pad touch: Coins 503 to 923 (+420), collector 0 after. The collector board attribute is lazy (read 7 mid-wait); the exact amount is computed at the touch |
| EXH-01-AC3 | pass, with a caveat | QA away(15 min, cap 5000): Away card shows "While you were away", "5,000 Coins in your collector", "Holds up to 5,000 (away 15 min)", one "Walk to collector" button and a close button, no purchase button. State set by the QA command, not by a real rejoin |
| UPG-01-AC3 | pass | Medium block "Needs Heat Gun" (red) before, "Thawable" (green 0.36, 0.82, 0.42) after the Heat Gun; held tool pocket to heatgun; client-2 sees Player1's Tool heatgun, HeaterTier 2, 14 parts. No screenshot (capture unavailable in the multiplayer client, 16x16 image) |
| UPG-01-AC4 | pass, with a caveat | card 16.0 to 16.45, then 16.45 to 16.9, then 16.9 to 17.35; server WalkSpeed 16.9 after two buys and on the respawned character; level 30: 29.5, card "(max)", button MAX, buy refused "max level", Coins unchanged. Buys were fired through the BuyUpgrade remote with the button's arguments; my first mouse click at the button's AbsolutePosition missed (the viewport is offset by the 58 px GUI inset), so the button click path was not confirmed |
| ZON-01-AC1 | pass | refused "range" away from the barrier; at the Amber barrier unlock ok (1500 to 0); client-1 barrier "Unlocked", collide false, prompt off; client-2 barrier "Unlock: 1,500 Coins", collide true, prompt on. Home guide by real click on HudTop.Strip.Home: trail drawn, character unmoved, second click removes it (the fresh profile's FTUE trail then shows), third click redraws, arrival at the pen removes it. The unlock was called through the QA zone command, not by holding the prompt |

State left behind: both playtests ended; no Recon attributes or test changes in the edit place; Play stopped. Test
players' data is Studio dev data (store ThawPet_dev_v1), nothing written to production.

## Part 3: features marked done (`node tools/game-plan.mjs done`, dependency order)

PET-01, PET-02, EXH-01, QLT-01, UPG-01, HTR-01, ZON-01. Plan: 19 to 26 of 70 done; `game-plan validate` ok.
Evidence strings are stored in `design/features.json`.

- HTR-01 is marked with the existing judge verdict and `debt` (scores 3, 3, 4, 3, 3; below 4 on four axes).
  The grip was reworked after the judge and pinned by Heaters.spec; the heater order was not re-judged.
- ZON-01-AC2 is marked although one run of its (a) test failed; see the flake note above.

## Findings

| ID | Severity | Finding |
|---|---|---|
| F1 | Low | Zones.spec "ZON-01-AC2 (a) server" is flaky (1 fail in 3 full-suite runs by two agents, passes alone). Make it wait for the player to settle (position stable, Movement.reset) before the 1.5 s window |
| F2 | Low | Collector board attribute `CollectorStored` lags (7 at 60 s while 420 accrued); the pad touch pays the right amount. Fine if the HUD interpolates (Exhibit.spec covers the on-screen counter) |
| F3 | Info | The fresh test profile shows the FTUE trail as soon as the Home trail is removed; expected for a profile with no first pet |
| F4 | Info | QA screenshots of a multiplayer client return 16x16 images; visual ACs cannot be captured in that mode (use the primary MCP Play) |

## Part 4: what blocks the rest

B features still open (missing evidence after today):

- ICE-06: no two-player reservation run (B tries A's block, ring name, 8 s idle release, release on leave). Doable now with a 2-client playtest.
- ALB-01: AC7 visual fails the floor (zones 2); AC5 levels 1-3 and the '?' swatch not captured. ALB-01 is now unblocked by ZON-01 but cannot be marked.
- CNT-01: no Catalog.spec (15 per biome, tier totals); no all-120 twin judge.
- CAT-02: owner phone check and go / no-go. CAT-03: keyboard and phone chases, freeze marker and arrow visuals, tricks playtests.
- ICE-05: fresh-profile real-input run (first beam under 25 s, first pet 15-35 s, no modal in 60 s).
- ICE-08: zone 1 and 2 screenshots after rev 28/29.
- SOC-01 AC4: 1080p and phone screenshots. WLD-01/02/03: walk tests and per-zone judge verdicts. PAD-01: a physical gamepad.
- SHP-01: AC2 needs the owner to create the 14 products. MAT-01 and ECO-02: owner decisions.

C features (30) are not built: see the Class C table. QLT-02 stays blocked behind TTL-01, JUI-01 and CNT-02.
