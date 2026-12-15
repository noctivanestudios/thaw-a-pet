# Pet meta notes: TAL-01, SKL-01, HDL-01, HDL-02 (code and offline tests; Studio checks pending)

Spec rev 55-58 and 60 (R36 talents, R37 huddles, R38 follower skills, R40 one place per pet; §3
Talents, Follower skills, Huddles; §4 Bonuses; §5 `huddles { s, f }`; §8). ECO-03 (the numbers) has
its own notes in `docs/notes/ECO-03.md`. RAR-01 (rare rest) is not built here: it changes ice
spawning (P0); ECO-03 only models it. Choices: `design/DECISIONS.md` "Pet meta". Built offline in a
worktree; nothing was run in Studio. Feature status in `design/features.json` is unchanged.

## What exists now

- Catalogues: `Config/Talents` (47 species -> kind), `Config/Abilities` kind `pet` (6 skills, 11
  species), `ServerScriptService/Server/PetMeta/Huddles` (18 huddles; server-only so no client ever
  holds a hidden huddle, R37). Numbers: `EconomyData.json` `talents`, `huddles`, `skills`, `rare`.
- `Logic/BonusLogic` (pure): units, strength, talent and huddle values, skill values and limits,
  `compute(profile, { huddles, active, offered })` -> `{ talents, huddles, sums, totals, skills, lines }`,
  `modifiers(state, hearth)` -> Config/Modifiers entries, `showBest` (R36 steps), `senseTarget`
  (Keen nose; public block data only, never Spark).
- `Logic/HuddleLogic` (pure): reveal/complete `step` on found species (Bestiary), `sanitize`, the
  client `view` (found members by id with `owned`, then one empty `{}` per never-found member),
  `followPlan` / `apply` (Follow them).
- `Logic/BonusText` (pure): the Pets detail line (<= 40 characters), effects, the Bestiary L4 line,
  `talentLine(species, stars)` for the Starter Pack offer (SHP-02).
- Stat path (ARCHITECTURE stat modifiers): `Systems/Perks.get` carries `bonus` (the entries
  `Systems/Bonuses` derived); `Logic/StatLogic.compute` applies them after the registry. New stats in
  `Config/Modifiers` (pet meta block): `catchCoins`, `ringRate`, `netRadius`, `ringDrain`, `ringGrace`,
  `collectorSeconds`. Income uses `incomeBoost` (after the x6 cap, before nothing else: it commutes
  with Income Rush), Sure-foot uses `walkSpeed`.
- Thaw: thaw talents, thaw huddles and Hearth produce `lineWidth` entries, 1 / (1 + bonus), the rev 69
  stat P0 added (`EconomyLogic.lineWidth` reads `Perks.get`, so `Ice.widthFor` and the Sync `width`
  get them without an Ice change). The stat reached main with rev 69, so after the merge
  `BonusLogic.WIDTH_ON = true` (false switches them off). Nothing adds `thawSpeed` (R18
  heat untouched). P0's `kit.owlParliament` / `kit.hearth` entries stay sim-only: Bonuses never sets
  `huddle:*` or `skill:*` flags.
- `Systems/Bonuses`: per-player state, recomputed on `Exhibit.onPublished` (show, follow, evolve,
  release, trade), grants and removals, and every second; the quiet reveal backfill at load; Magnet,
  Keen nose (the S->C remote `KeenNose`, to its owner only, since iteration 3; was the replicated
  attribute `Sense`), Hearth (strongest within 20 studs of a validated position; `Hearth`),
  `NetRadius`, `slickAccel` in the synced state; `HuddleFollow` (Guard 1/s burst 2, string <= 40);
  PetsSync `bonus` lines (changes only); `huddles` views in the owner's state; Notify `huddle` (the
  card) once per completion; analytics `HuddleRevealed`, `HuddleShown`, `BonusSnapshot`.
- Wiring: `Exhibit` (Show best = `BonusLogic.showBest`, collector cap from `collectorSeconds`,
  `collect(player, sku)` for Magnet, `onPublished`, `setHuddleIncome`), `Rewards.coinsFor` (catch
  Coins after the cap), `Pets.follow` (R40 replace skips active huddle members; `setHuddleCheck`,
  `tradeSet`), `Data/Template` `huddles = {}`, `Data/Migrate` sanitize, `Net` `HuddleFollow`,
  `Analytics` allowlist block.
- Client: `ProfileController.bonus` (PetsSync `bonus`), `PetInfo` "Bonus" row (grey when off),
  `CollectionController` draws it dim, `AlbumLogic.abilities` (Bestiary L4), `ExhibitController` board
  uses the server cap, `HudController` HuddleFollow toasts (`UiText.huddleReason`),
  `SkillFxController` (Keen nose outline and, since spec rev 89, a 3D arrow of parts over the block,
  `shared/KeenMarker`; Hearth glow and reach ring, Sure-foot footprints; rules in
  `Logic/SkillFxLogic`), the Wide net rim on the net disc (`CatchController`). HDL-02: `Logic/HuddlesLayout`,
  `Controllers/HuddlesController` (tab and card).

## Hooks needed from other owners (one line each, after the merge)

1. P0: `BonusLogic.WIDTH_ON` is now true (thaw talents, thaw huddles and Hearth narrow the lines).
   Keep the `kit.*` lineWidth entries flag-gated for trace_sim only, or remove them; a game flag
   `huddle:*` / `skill:*` would count them twice.
2. Done (session 9e92114e): Runners, `Systems/Catch` radius: `StatLogic.compute("netRadius", CatchLogic.netRadius(profile.net), Perks.get(owner))`
   (equals the player attribute `NetRadius`; the runner part's `NetRadius` follows).
3. Done (session 9e92114e): Runners, `Systems/Catch` ring rate: `run.rate *= StatLogic.compute("ringRate", 1, Perks.get(owner))`.
4. Done (session 9e92114e; the stats are read once per chase, at its start): Runners, `CatchLogic.stepRing` drain and grace from `StatLogic.compute("ringDrain", CatchLogic.DRAIN, perks)`
   and `StatLogic.compute("ringGrace", CatchLogic.DRAIN_DELAY, perks)` (Steady).
5. Done after the rev 73 merge (RUNNERS-73 hook): `SlickController` passes the synced
   `state.slickAccel` (Sure-foot, 40) to `SlickLogic.drift`; without it, `SlickLogic.ACCEL` (20).
6. Whoever builds the R31 helper reward: multiply by `StatLogic.compute("catchCoins", 1, Perks.get(helper))`
   after the x6 cap.
7. Done (session 9e92114e; the note reads "Spark C+, On show: Catch speed +5%", wraps; phone screenshot pending): Shop (SHP-02 Starter Pack card, `Logic/ShopLogic` beside `S.starterSpark`; its notes say the line
   waits for TAL-01): show `BonusText.talentLine("sunpatch_lynx", 1)` ("On show: Catch speed +5%").
8. Done (session 9e92114e, in `HuddlesController.init`): Trade, `TradeController` (one line at start): `HuddlesController.addBlocker(TradeController.isOpen)`.
   Without it a trade that completes huddles shows their cards over the trade window.
9. Bestiary (ALB-01, rev 81): the abilities line now comes from `BonusText.bestiary` for found and
   unfound species. Epic+ species read "On show: Thaw speed" / "Following: Sure-foot", and Common to
   Rare read "Abilities: none" (GAME_SPEC §8 rev 55 "None"). ALB-01's expected "Abilities: none known"
   in its Studio steps becomes "Abilities: none".

## Studio checklist (Play, QA player; Device Simulator for the phone steps)

Run first: `require(game.ServerStorage.Tests.TestRunner).run(game.ServerStorage.Tests)`; PetMeta.spec
(17), Huddles.spec (6) and PetMetaEngine.spec (4) must pass, the engine ones not skipped.

1. TAL-01-AC3: grant Amberheart Wyrm, Pearl Leviathan, Sunpatch Lynx, Mosscoat Badger; Base each. The
   pen's IncomeMult x1.15, the collector board cap +5 min, a catch pays +24 %. ExhibitRemove one:
   within 1 s the value drops. Base an Elderbark Bear (Thaw +8 % at 1 star): the Sync `width` falls to
   x 1/1.08 of before; removing it restores the width within 1 s.
2. TAL-01-AC4: Show best with a follower, a counting Thaw talent, a stored 2-star copy of a counting
   species and a stored Income talent: no follower moves, the Thaw pet stays, the 2-star copy swaps in.
3. TAL-01-AC5: Pets detail of an Epic talent pet on show (bright "On show: Thaw speed +4%"), off show
   (grey), a second copy (grey), a kind at its cap (" (max)"); a Common pet has no line; phone frames:
   no overlap, 18 px text. Bestiary L4: "On show: Thaw speed", no number.
4. SKL-01-AC2: follow Silverbirch Stag: WalkSpeed x1.03 within 1 s (`Humanoid.WalkSpeed`); Store:
   back within 1 s; a client-side WalkSpeed change still trips R21 (3 returns).
5. SKL-01-AC3 (after hooks 2-4): Wide net + Steady in a chase; the ring drawn = `NetRadius`.
6. SKL-01-AC4: two players within 20 studs of a Hearth owner thaw faster (narrower
   lines), one at 25 studs does not; two Hearth owners: only the stronger.
7. SKL-01-AC5/AC7: Keen nose (Howl Wolf) in Pine: a slow pink pulse and a pink column on the rarest
   thawable block (since 2026-12-05; was a white pulse), never a reserved, personal or too-hot one,
   only on the owner's screen. Hearth (Flare Fennec): a warm glow under it and a faint 20-stud reach
   ring round the owner, seen from a second client. Screenshots on the phone frame; the skill line fits.
8. SKL-01-AC6: Magnet (Longsnout) following, collector holding Coins, walk to a far zone: one payout
   per interval (12 min at s 1; `Bonuses.magnetDueForQA` to skip the wait), the coin fly and counter
   tick, no toast (since 2026-12-05), board resets.
9. SKL-01-AC8: QA followSlots 4; Stag 3 stars, Snow Hare, Manta Glider: walk +4.5 %, Hare line grey;
   Store the Stag: +3 %, Hare bright within 1 s. Flare Fennec + Solar Phoenix 5 stars: +15 %.
10. HDL-01-AC2: fresh Tide Pool: 1 of 3 found: nothing in StateSync `huddles`, no attribute; 2 of 3:
    the row with two members and one "?" slot; 3 of 3: the card once; release one and rejoin: still
    named, dimmed, no card again. Pond Pals: revealed and complete at one catch.
11. HDL-01-AC4: the refusals (members, slots, trade, hidden, args) toast and log `ActionRejected
    HuddleFollow <reason>`; 5 taps in a second give 2 handled calls.
12. HDL-01-AC5: a profile that already found 3 huddles: loads with them revealed and complete, no card.
13. HDL-02-AC2 (Device Simulator, ActualResolution): on 320x548, 667x375, iPad and 1080p open Pets
    with 0 huddles revealed: header "Pets | Titles"; with 1 and 18 revealed: "Pets | Huddles | Titles",
    48 px tabs, 12 px gaps, no overlap. Rows: plain "?" tiles at the icon size, found members dimmed
    while none is owned, Follow them only when every member is owned and the huddle is not active.
    Compare with `HuddlesController.debugState()`.
14. HDL-02-AC1: a reveal at half shows no card; a completion shows the card only after the catch reveal
    closes, never during Thaw focus or a chase; two completions (QA grant, or a trade after hook 8)
    play one after the other. Follow them fires HuddleFollow; Close and Q/B close the card.
15. HDL-02-AC3 (phone frame, QA followSlots 3, QA grant of one Tide Pool member): catch a second member,
    open the tab: two members and one "?" slot, no card, no Follow them. Catch the third: the card
    once; Follow them: all three follow in the formation, the row reads Active, a talent pet's Pets
    detail line is unchanged. Screenshots: the "?" row, the card, the Active row, the three followers.
    On 320 px, 390 px portrait and 667 px phones the card hides the rail and touch controls while it
    shows (as the reveal card does); check that they return when it closes.

## Studio QA fixes, 2026-12-05 (worktree, not run in Studio)

From `C:/Noctivane/Sandbox/thaw-a-pet/petmeta-qa-2026-12-05/REPORT.md`. Choices: `design/DECISIONS.md`
"2026-12-05 — pet meta Studio QA fixes".

| QA item | Fix | Test (offline unless noted) |
|---|---|---|
| D1 TAL-01-AC3 engine test | `ExhibitAction("remove", nil, slot)` (the real signature is `(action, petId?, slot?)`); the test now also checks the line width x 1/1.08 with heat unchanged (R18), Income and Catch Coins after the capped coin multiplier (catch reward included), the cap <= 120 min, a forged extra argument refused, and every value back within 1 s | `PetMetaEngine.spec` TAL-01-AC3 (Play only; skips offline) |
| D2 Keen nose contrast | pink `#FF00A0` outline and faint tint, 2 s pulse (outline never fades out), a 16-stud pink column over the block (shows above the HUD band); hidden during the player's own Thaw focus; Low effects steady, thin column | `SkillFx.spec` (colour vs every zone's ice and accent, rarities, Hearth; pulse; focus) |
| D5 Hearth ring size | faint ground ring at `EconomyData.skills.hearth.radius` (20) round each owner, nearest 3 within 90 studs, none during the local focus; the glow under the follower stays | `SkillFx.spec` (radius, transparency, owner choice) |
| Wide net / Sure-foot cues | Wide net: a brighter 0.4-stud rim on the net disc while a Wide net line counts; Sure-foot: a frost puff at the feet per footstep (the footstep sounds' stride), none with Low effects | `SkillFx.spec` |
| D4 Magnet toast | Magnet's Notify "collected" carries `sku = "magnet"`; the client skips the toast (`FeedbackLogic.collectToast`); coin fly, sound and counter tick stay; pad collects keep the toast | `Feedback.spec` SKL-01-AC6 |
| D3 Bonus line hidden | the bonus line is the detail's first line, and on landscape phone pages it comes before the chips (`CollectionLayout.stats` `lead`); the page stops scrolling by wheel while the pointer is over stat lines that can scroll | `PetsPanel.spec` TAL-01-AC5 (13 frames; 667 x 375: 42 px line in a 100 px box, 320 x 548: 60 in 86); `PetMeta.spec` |
| Manta icon | a found member's tile is the dark plate or the light frost plate, whichever has the higher contrast with the species' body colour (>= 3:1 for every species) | `Huddles.spec` member tiles |
| Follower tags overlap | cause: 3.4 x 0.64 stud tags over pets 1.5-3 studs apart; `Logic/TagStack` lifts a label that covers a nearer one just above it (StudsOffset, eased, re-measured every 0.2 s) | `TagStack.spec` |
| D6 ECO | report only (below) | — |

ECO check (no change): a Divine Sanctuary pet earns 3200 (rarity) x 1e7 (zone base) = 3.2e10/s at
1 star and x 2.5^4 = 1.25e12/s at 5 stars, so 1.38e12/s is the formula with Spark and the income
multiplier. It is a QA grant: a 5-star Divine needs 81 Divine copies, and the sim's free player
reaches 144M/s total income at 8 h (all passes 4.5B/s) with at most 0.19 Legendary-or-rarer catches
per hour in the Sanctuary. Edge: at that income a 120-minute collector holds 9.9e15, above the
wallet clamp (9.007e15); the wallet clamps, nothing breaks. Magnet moves exactly what the collector
holds (16.7T was about 12 s of 1.38e12/s after the QA reset), so a payout is income x min(interval,
cap); it adds no Coins, scales linearly with income and, at 3-12 min, the cap never binds, so
Collector talents add nothing while Magnet follows (sim: 2.5 min of walking saved per hour).

## Studio re-check list (after the 2026-12-05 fixes; Play, QA player, Device Simulator for phones)

Run first: the TestRunner; PetMetaEngine.spec 4/4 (TAL-01-AC3 must now pass), PetMeta.spec,
Huddles.spec, PetsPanel.spec, SkillFx.spec, TagStack.spec, Feedback.spec.

1. Keen nose (Howl Wolf) in Pine snow and in the Sanctuary (near-white ice), default camera on
   667 x 375: the pink outline and column read at a glance, the column shows above the top HUD band
   for a far target, the pulse is calm; entering Thaw focus on any block hides both, leaving shows
   them within 1 s; Low effects: steady outline, thin column. Screenshot each zone.
2. Hearth (Solar Phoenix 5 stars): the faint ring lies flat on the ground at 20 studs round the owner
   (a handle cylinder's axis is its CFrame Z; if it stands upright, the rotation in
   `SkillFxController.drawReach` is wrong), stays down through a jump, hides in the owner's focus;
   a second player at 18 studs is inside it, at 25 outside (matches checklist 6).
3. Wide net (Manta Glider) in a chase: the brighter rim sits on the disc's edge, flat; Store the
   Manta: the rim goes within 1 s, the disc stays. Sure-foot (Silverbirch Stag): small frost puffs
   on the footsteps while walking, none standing, jumping, in focus or with Low effects.
4. Magnet: a payout plays the coin fly and counter tick with no toast; a pad collect still toasts.
5. Pets detail of an Epic talent pet on show at 667 x 375 and 320 x 548: the Bonus line shows
   without scrolling (first line, above the chips on the landscape page); the mouse wheel over the
   stat lines scrolls them, elsewhere on a short page the page scrolls. 18 px text, no overlap.
6. Huddle card and tab with Reef Watch (Manta Glider on the light plate) and a Pine huddle: every
   member icon reads; "?" tiles stay dark.
7. Three followers incl. Solar Phoenix 5 stars, Howl Wolf and Longsnout Aardvark: walking and
   standing, the tags (and the star badge) never overlap, rise smoothly and settle back; in Thaw
   focus every follower tag stays hidden (FocusClear).
8. Still untested from the 2026-12-05 run, with real play:
   - checklist 6 (SKL-01-AC4) with two clients: two players within 20 studs of a Hearth owner thaw
     with narrower lines, one at 25 studs does not; two Hearth owners: only the stronger;
   - checklist 10 (HDL-01-AC2) in full: release one Tide Pool member and rejoin (still named,
     dimmed, no card again); Pond Pals revealed and complete at one catch;
   - checklist 12 (HDL-01-AC5): a profile that already found 3 huddles loads with them revealed and
     complete and no card;
   - checklist 14 (HDL-02-AC1) with real catches: the card waits until after the catch reveal, never
     during Thaw focus or a chase; two completions queue;
   - checklist 15 (HDL-02-AC3) with a real catch of the second and third Tide Pool members (not a QA
     grant): "?" row, the card once, Follow them, three followers in formation, Active row.

## Evidence lines (ready to paste once the Studio steps pass)

- `TAL-01-AC1=PetMeta.spec TAL-01-AC1 (lune: 58 Epic+, 47 talents 9/10/11/8/9, 11 skills)`
- `TAL-01-AC2=PetMeta.spec TAL-01-AC2 x2 (lune): formula, once per species, sum and cap, on show only, ARC-01-AC3 unchanged`
- `TAL-01-AC3=PetMetaEngine.spec TAL-01-AC3 in Play + checklist 1`
- `TAL-01-AC4=PetMeta.spec TAL-01-AC4 (lune) + checklist 2`
- `TAL-01-AC5=PetMeta.spec TAL-01-AC5 (lune: every line <= 40, dim, max, Bestiary) + checklist 3 screenshots`
- `TAL-01-AC6=PetMeta.spec TAL-01-AC6 (lune: BonusText.talentLine = Pets detail line, bound Lynx counts)`
- `SKL-01-AC1=PetMeta.spec SKL-01-AC1 (lune: every skill species x stars 1-5)`
- `SKL-01-AC2=PetMetaEngine.spec SKL-01-AC2 in Play + checklist 4`
- `SKL-01-AC3=checklist 5 after the Runners hooks`
- `SKL-01-AC4=PetMeta.spec width test (lune: EconomyLogic.lineWidth with the Hearth entry) + checklist 6`
- `SKL-01-AC5=PetMeta.spec SKL-01-AC5 (lune) + checklist 7`
- `SKL-01-AC6=PetMetaEngine.spec SKL-01-AC6 in Play + checklist 8`
- `SKL-01-AC7=checklist 7 screenshots`
- `SKL-01-AC8=PetMeta.spec SKL-01-AC8 (lune) + checklist 9`
- `HDL-01-AC1=PetMeta.spec HDL-01-AC1 (lune: §3 table, units, slot size rule, >= 12 low members)`
- `HDL-01-AC2=PetMetaEngine.spec HDL-01-AC2/AC4 in Play + checklist 10`
- `HDL-01-AC3=PetMeta.spec HDL-01-AC3 (lune)`
- `HDL-01-AC4=PetMeta.spec HDL-01-AC4 (lune) + PetMetaEngine.spec HDL-01-AC2/AC4 in Play + checklist 11`
- `HDL-01-AC5=PetMeta.spec HDL-01-AC5 (lune) + checklist 12`
- `HDL-02-AC1=Huddles.spec queue rules (lune) + checklist 14 in Play`
- `HDL-02-AC2=Huddles.spec HDL-02-AC2 (lune: 13 frames, 0/1/18 rows, 4-member row) + checklist 13 screenshots`
- `HDL-02-AC3=checklist 15 playtest screenshots`

## Studio evidence 2026-12-05 (petmeta-recheck-2026-12-05, main 7287a40)

These lines are ready for `game-plan done`. HDL-01 has all five; it waits only on its dependencies TAL-01 and ECO-03 (ECO-03 waits on ECO-01, which needs an owner decision on waits over 4 min).

- HDL-01-AC1=PetMeta.spec 17/17 and Huddles 7/7 through QA runTests in Studio Play 2026-12-05
- HDL-01-AC2=Studio real catches: 1/3 sends nothing; 2/3 Tide Pool revealed with two members and one '?'; 3/3 complete; release + reload keeps the member named (owned=false) with no card; Pond Pals revealed and complete in one catch
- HDL-01-AC3=PetMeta.spec 17/17 in Studio Play
- HDL-01-AC4=PetMetaEngine.spec 4/4 in Studio Play (HuddleFollow; refusals members/slots/hidden/args/trade logged)
- HDL-01-AC5=Studio reload: 3 complete + 1 half revealed quietly, released member named owned=false, junk dropped, version 3, no card
- TAL-01-AC1, AC2, AC4, AC6=PetMeta.spec 17/17 in Studio Play; TAL-01-AC3=PetMetaEngine.spec 4/4 in Studio Play (20d1821)
- TAL-01-AC5 (part)=PetsPanel.spec 8/8 (13 frames) + Studio: bonus line first, 18 px, bright at 667x375 and 320x548; bright/grey/(max) and no Common line (first run). Still open: the Bestiary L4 abilities line (no test, not seen in Studio)
- SKL-01-AC1, AC8=PetMeta.spec 17/17; AC2=PetMetaEngine 4/4 + WalkSpeed 18.70->19.261; AC3=NetRadius 8.3 = drawn disc = rim 8.30; AC6=one payout 119,178.9, collector to 0.9, no text label
- Still open: SKL-01-AC4 (two clients), AC5/AC7 (Keen nose on phones), HDL-02-AC1 (in Thaw focus), AC2 (iPad, 1080p), AC3 (Tide Pool card by a real catch; spoiled by the engine spec's huddle reset)

## Re-check fixes, 2026-12-05 (worktree, not run in Studio)

From the re-check media `C:/Noctivane/Sandbox/thaw-a-pet/petmeta-recheck-2026-12-05/`. Choices:
`design/DECISIONS.md` "2026-12-05 — pet meta re-check fixes". No bonus number changed.

| Finding | Fix | Test (offline unless noted) |
|---|---|---|
| MED Keen nose hard to read on phones (about 1 px wide at 86 studs; at 36 studs the column rose into the Coins pill) | the column's base widens with distance to >= 6 px on screen (Low effects 4 px; 0.9 studs near), narrows to 0.6 (was 0.3), and is cut every frame so its top stays 8 px under the HUD's top band (`SkillFxLogic.keenWidth`, `keenReach`; `SkillFxController.placeColumn`); none when under 12 px would show. Pulse, Low effects and the focus hide unchanged | `SkillFx.spec` on-screen width at 667 x 375 for 20-100 studs (and 200, and 1080p), the band cut on a follow camera at bands 96 and 130 |
| MED Sure-foot puffs invisible on snow | cool blue `#2D6FE6`, lighter as it fades, 0.5 -> 1.2 studs, birth transparency 0.2, no light emission; still 3 particles a step, none with Low effects. `Config/Biomes.FROZEN_GROUND` (moved from world/Biome, values unchanged) | `SkillFx.spec` delta E >= 35 (fade >= 25) on every zone's snow, both thawed ground tones and the lobby; luminance >= 3:1 on light snow, 2.25:1 on the Grotto's |
| LOW engine spec emptied the live huddle list (stray Burrow Buddies card, then the real Tide Pool card hidden) | `Bonuses.quietForQA` (Studio only) wraps every `withProfile`: test completions are withheld, no huddle analytics, the synced `huddles` views stay as before (`Bonuses.clientViews`); restore, quiet off, recompute. Client check reviewed: keyed by huddle id and the server sends a card once per profile, so real play never loses one; `HuddlesLayout.back` re-queues a card that could not be drawn | `Huddles.spec` once-per-session over all 18 huddles and `back`; `PetMetaEngine.spec` HDL-01-AC2/AC4 withheld card and unchanged synced views (Play only) |
| LOW follower tags over the owner's own tag | `TagStack.lifts(boxes, gap, fixed)`: the owner's TitleTag never moves and labels rise above it (`FollowerController.ownerTagBox`; the engine's own name, worn when no title is, is not measured) | `TagStack.spec` owner tag case |
| TAL-01-AC5 Bestiary L4 line | already right (`BonusText.bestiary`); test added | `PetMeta.spec` TAL-01-AC5 Bestiary L4 (every species, 5 kinds, 6 skills; found and unfound at L4, absent at L3) |

Offline gates (worktree): `node tools/rbx-check.mjs --fix` PASS; SkillFx 8/8, TagStack 3/3, PetMeta
18/18, Huddles 8/8, PetMetaEngine 4 skipped (Play only); the full `--dom` set 614 passed, 37 failed, 91
skipped: the same 37 failures as `C:/Noctivane/Sandbox/thaw-a-pet/dom-baseline-625f26a.txt`, none new
(log `C:/Noctivane/Sandbox/thaw-a-pet/dom-petmeta-fix-ad5b.txt`).

## Studio checklist, next run (after the re-check fixes)

Start with a fresh Play (Stop, then Play; QA player) and do steps 1-6 before any engine spec: an
engine spec run earlier in the same session must not touch the huddles you check by hand. The client
shows a huddle's card once per session, so replaying a huddle after a QA reset needs a new Play.

1. HDL-02-AC3 / HDL-01-AC2, the Tide Pool card by a real catch (phone frame 667 x 375, QA followSlots
   3, a profile without Tide Pool; a QA grant of one member is allowed): catch the second member: the
   tab row shows two members and one "?" slot, no card, no Follow them. Catch the third: the card once,
   after the catch reveal closes. Follow them: three followers in formation, the row reads Active.
   Screenshots: the "?" row, the card, the Active row, the followers.
2. HDL-02-AC1 in Thaw focus: complete a huddle (real catch or a trade) and enter Thaw focus on a block
   before the reveal closes: the card waits through the focus and shows only after leaving it; two
   completions play one after the other.
3. Keen nose on the phone (Howl Wolf following; Pine snow and the Sanctuary; 667 x 375 Device
   Simulator): at about 36, 60 and 86 studs the column is clearly wider than a hairline, its top stays
   under the Coins pill (never in it), the pulse is a calm 2 s; turn the camera so the block rises
   towards the band: the column shortens and disappears before touching it, the outline stays; Low
   effects: steady, thinner; Thaw focus hides both. Screenshot each distance.
4. Sure-foot (Silverbirch Stag) walking on Pine snow, the Sanctuary snow and a dark ground (Forge):
   small blue puffs read on each footstep; none standing, jumping, in focus or with Low effects.
   Owner tag: with a title worn and three followers (one 5-star), no follower tag or star badge covers
   the owner's name and title.
5. The Bestiary L4 line: research L4, open an unfound Epic talent species ("On show: Thaw speed"), an
   unfound skill species ("Following: Sure-foot") and a Common ("Abilities: none"); no number anywhere.
6. HDL-02-AC2 on iPad and 1080p (Device Simulator, ActualResolution) with 0, 1 and 18 huddles: "Pets |
   Titles" with 0, "Pets | Huddles | Titles" otherwise, 48 px tabs, 12 px gaps, nothing overlaps.
   Compare with `HuddlesController.debugState()`.
7. SKL-01-AC4 with two clients (Studio multi-client test, 2 players plus the Hearth owner, or a second
   Hearth owner): two players within 20 studs of a Hearth owner thaw with narrower lines (Sync `width`),
   one at 25 studs does not; with two Hearth owners only the stronger applies.
8. Then the TestRunner: PetMetaEngine.spec 4/4 (HDL-01-AC2/AC4 now also checks the withheld Tide Pool
   card and the unchanged synced views), PetMeta.spec, Huddles.spec, SkillFx.spec, TagStack.spec. After
   it, no huddle card appears and the Huddles tab is unchanged.

## Studio evidence 2026-12-05, final pass (petmeta-final-2026-12-05, main b4a90be)

- SKL-01-AC4=Studio 2 clients: width 0.8696 (1/1.15) for the owner and P2 within 20 studs, 1.0 at 25, back to 0.8696; a second weaker Hearth does not sum (0.8696 near the owner, 0.9709 out of range)
- SKL-01-AC5=PetMeta.spec 18/18 + PetMetaEngine 4/4 + Studio: owner-only (client 2 no outline/column), allowed pick x2, one pulse, off 0.02/0.05 s after Store, hidden in focus
- HDL-02-AC1=Huddles.spec 8/8 + Studio: no card in Thaw focus for 15.4 s, one card 0.65 s after exit (two-card queue untested)
- HDL-02-AC2=Huddles.spec 8/8 + Studio 667x355/320x528/iPad Pro 13/1080p: gaps 12/12/20.4/14 px, no overlap, phone text >= 18 px
- HDL-02-AC3=Studio real catches: '?' row at 2/3, exactly one card over 90 s, Follow them = 3 followers, row Active
- Engine specs in Play: PetMetaEngine 4/4, PetMeta 18/18, Huddles 8/8, SkillFx 8/8, TagStack 3/3, and no card or row change afterwards

Still open: SKL-01-AC7 (Keen nose column cut to 0 px at the default camera pitch on phones; Sure-foot puffs not visible on Pine snow), TAL-01-AC5 Bestiary L4 on screen. Closing waits on the dependency chain TAL-01 -> ECO-03 -> ECO-01 (owner decision on waits over 4 min).

## Iteration 3 (the last of three): Keen nose pin, Sure-foot footprints (worktree, not run in Studio)

From the final pass on main b4a90be (`C:/Noctivane/Sandbox/thaw-a-pet/petmeta-final-2026-12-05/`).
Two tuning rounds failed on the phone, so the approach changed. Choices: `design/DECISIONS.md`
"2026-12-05 — pet meta iteration 3". No bonus number changed.

| Finding | New design | Test (offline) |
|---|---|---|
| Keen nose: column cut to 0 px at the default pitch (-15 deg puts the horizon at the Coins pill); far marks behind the player's name tags | A screen-space pin replaces the column: a pink map pin (22 x 30 px at HUD scale 1, x the HUD scale on tablets and desktop; the same at every distance) with a dark rim, a white dot and a soft halo that pulses with the outline (2 s; Low effects steady). It is a frame in a ScreenGui (DeviceSafeInsets, DisplayOrder 1, under the HUD's 5), placed every frame from `Camera:WorldToViewportPoint` (not an AlwaysOnTop BillboardGui: those did not show in captures, DwellCue's lesson). `SkillFxLogic.keenPin` picks the first spot that fits: over the block's rarity chip (or the block when no chip shows), pointing down; else under the block pointing up, moved down at most 56 px past the HUD, name tags and chip; else under the block past the HUD only; else nothing. Never on a HUD rect (`HudController.keepOut`: every drawn HUD element and the touch keep boxes, 8 px apart) and inside the CoreUI safe area. Off-screen or behind the camera: nothing (no edge indicator: the owner removed off-screen arrows in rev 45 and rev 86, and a screen-edge pin could read as UI). Tags: `FollowerController.labelBoxes` (follower labels after their lifts and owners' TitleTags). The outline (Highlight) stays | `SkillFx.spec`: the pin is 22 x 30 px and shown at 20, 50, 90 and 150 studs, 5 angles, on two 667 x 375 HUDs (as captured, and as HudLayout places it with the boost row); never in a HUD zone or out of the safe area over 4 pitches x 10-200 studs x +-45 deg x 2 ground heights; clear of the name tag and chip on the default camera; nothing off-screen, behind the camera, on NaN or with no room |
| Keen nose back 0.6-2 s after Thaw focus | `SkillFxLogic.keenFrame`: the controller looks the mark up on the first frame the focus or the target changes (and every 1 s only while a named block has not streamed in) | `SkillFx.spec` at 60, 30 and 20 Hz: back on the first frame after focus (<= 0.05 s) |
| Every client could read the owner's target (player attribute `Sense`) | The S->C RemoteEvent `KeenNose` (`Net`), fired to the owner alone on a change (`Bonuses.sendSense`; `BonusLogic.senseId`: a string of 1..64 bytes, else "" on both ends); the attribute is gone. Server-authoritative as before (the server picks the target; no client input) | `SkillFx.spec` owner-only test (the id check; the sources: no "Sense" attribute, `FireClient(player, id)`, no `FireAllClients`, the client listens on `KeenNose`); `Bonuses.senseFor(player)` for Studio checks |
| Sure-foot: blue puffs invisible on Pine snow (at the feet, under the character, 0.5 s) | Footprints. Each footstep (the footstep sounds' stride) stamps a print under that foot (a raycast down, flat on the surface's normal, along the walk): a navy `#142E78` rim (1 x 1.35 studs) round a frost `#E2F1FF` core (0.56 x 0.88), BoxHandleAdornments (unlit: the same colours day and night). One of the two tones is >= 3.29:1 against ANY ground colour. A print stays 2.2 s and fades over the last 0.8 s; a landing after >= 0.35 s in the air leaves both feet and a small two-ring burst (0.6 -> 2.4 studs, 0.4 s). A fixed pool of 14 prints (28 adornments) and one burst (2 rings), made once; the oldest print is reused; nothing is allocated per frame. Owner only; none in Thaw focus. Low effects: the prints stay (static, no fade), no burst | `SkillFx.spec`: >= 3:1 and delta E >= 40 on every zone's FROZEN_GROUND, both thawed ground tones, the lobby and ice white; >= 3.2:1 on every grey and hue; 22 px across and >= 12 px long on screen 0-4 studs behind the feet at the default camera; the pool: 60 s at 24 studs/s uses exactly 14 slots, the same table, never more live than the cap; fade, Low effects, landing and burst |
| LOW huddle names capped at 20 px on iPad | `HuddlesLayout.nameTextRange(scale)`: the name's UITextSizeConstraint (screen px, which UIScale does not touch) follows the panel scale: 18-20 px on phones, 30-34 px on an iPad | `Huddles.spec` on the 13 device frames |

Gates (worktree, offline, 2026-12-05): `rbx-check` PASS (0 errors, 0 warnings); SkillFx, Huddles,
PetMeta, TagStack and Feedback specs 55/55; `catch_sim --runs 30 --check` PASSED; `trace_sim --check`
PASS; the full `--dom` set 626 passed, 37 failed, 93 skipped, the 37 failures the same as
`C:/Noctivane/Sandbox/thaw-a-pet/dom-baseline-625f26a.txt` (none new; log
`C:/Noctivane/Sandbox/thaw-a-pet/dom-skillfx-iter3.txt`). Not run in Studio: the checklist below is
the proof still owed.

### Spec rev 87 (owner 2026-12-05): no Keen nose pin, no star badge in the world

The owner, on a phone screenshot of the pin and of a follower's tag with a "3" star badge: "What is
this thing? Remove it. And why do you show the pet's evolution number next to its name? I didn't ask
for that." Choices: `design/DECISIONS.md` "spec revision 87". Both deleted, not switched off.

| Removed | Kept | Test (offline) |
|---|---|---|
| The Keen nose screen pin of the table above (`SkillFxLogic.keenPin`, `pinSize`, `PIN_*`, `KEEN_HALO`; the `SkillFxView` and `SkillFxSafe` ScreenGuis; `HudController.keepOut` and `FollowerController.labelBoxes`, read only by the pin). No other marker replaces it | The server pick, the owner-only `KeenNose` remote, the calm pulsing pink outline and faint tint (Highlight) on the block; hidden in Thaw focus, steady with Low effects | `SkillFx.spec` "rev 87": no pin API in SkillFxLogic; SkillFxController builds a Highlight driven by `keenPulse` and no ScreenGui, BillboardGui, screen projection or pin |
| The star badge over every follower's name tag (CNT-02), the badge on the exhibit pedestal, the "N stars" item of the pen's focus card; the world badge budget (16 badges in 30 studs) | Stars in the Pets panel (card badge, detail chip, Evolve, its confirm and toast) and the trade window's cells (`PetDisplay.tradePreview`). The follower tag stack measures the name tag alone | `Cnt02.spec` "rev 87": `PetLook.describe` badge 0 in every world view for every variant and star count, no world badge API, no GUI on a 5-star follower or exhibit model, no badge or star text in FollowerController and ExhibitController; `TagStack.spec` tag-only labels |

With the pin gone, the outline is the whole Keen nose mark. Highlight DepthMode is Occluded, so a
target behind a hill or a wall shows nothing, and at 90-200 studs (the skill's radius is 80 + 20 x s,
at most 200) the outline is a few px on a phone. Whether that reads well enough is the owner's call;
no marker was added.

Gates (worktree, offline, 2026-12-05): merge gate on cb612cc (a worktree copy of `Sandbox/thaw-a-pet/merge-gate.sh`): rbx-check PASS (0 errors, 0 warnings), plan validate ok (86 features), trace_sim PASS, catch_sim --runs 30 PASSED, economy_sim PASSED, economy_model 24/0; the DOM spec set 625 passed, 37 failed, 93 skipped, the same 37 as `dom-baseline-625f26a.txt` (the CNT-02-AC1 build test was renamed and fails on the same offline assertion, no ParticleEmitter in Lune's DOM; log `C:/Noctivane/Sandbox/thaw-a-pet/dom-rev87.txt`). `grep` of `src`: no `KeenNosePin`, `worldStars` or `surfaceStars`. Not run in Studio: steps 1-4 and 7 below.

### Studio checklist, phone (iteration 3 with rev 87; 667 x 375 Device Simulator, Play, QA player)

Read `SkillFxController.debugState()` (Client) beside each screenshot: `sense`, `outline`, `prints`,
`pool`. Rev 89 supersedes step 1's "nothing else marks it": the Keen nose steps are in the rev 89
checklist below.

1. Keen nose (Howl Wolf following) in Pine, default camera (do not touch the pitch), a target
   straight ahead and one 20-30 deg to the side, at about 20, 50, 90 and 150 studs (walk back from a
   marked block; QA can read `Bonuses.senseFor(player)` on the server): the block carries the pink
   outline and faint tint, pulsing calmly every 2 s (`outline` true). Nothing else marks it: no pin,
   no dot, no arrow, and `PlayerGui` has no `SkillFxView` or `KeenNosePin`. Note the distance at which
   the outline stops reading on the phone, for the owner's call. Screenshot each distance.
2. Same in the Sanctuary (near-white ice) and with Low effects on: the outline is steady.
3. Enter Thaw focus on any block: the outline hides; Exit: it is back at once (frame by frame, under
   0.2 s).
4. Second client in the same server: no outline, and its `debugState().sense` is "" (the target never
   reaches it). `Players.<owner>:GetAttribute("Sense")` is nil.
5. Sure-foot (Silverbirch Stag) walking on Pine snow, then on thawed ground (a melted patch or the
   lobby grass), then on the Forge's basalt: a trail of navy-rimmed prints behind the player, left and
   right, readable at phone scale; they fade after about 2 s; none while standing; a jump leaves two
   prints and a small ring on landing. `prints` never above 14, `pool` 14. Low effects: prints, no
   ring. Screenshots: snow and thawed ground, walking.
6. iPad (Device Simulator): the Huddles tab's plate names are as large as the effect lines (about 34
   px), phone names 18-20 px.
7. Rev 87 stars: QA `grantPet` a 3-star and a 5-star pet, follow both and put another 3-star pet on
   show. No star badge and no star number over or beside any follower's name tag, none on the
   pedestal's front face, and the pen's focus card shows the name, rarity and variant only (no "N
   stars"); the same from a second client. With three followers the name tags still stack apart and
   clear of the owner's name and title. The Pets panel still shows the star badge on the cards and
   the stars chip in the detail; the trade window's cells show the badge. Screenshots: the follower
   tags, the pedestal, the focus card, the Pets card.

### Spec rev 89 (owner 2026-12-05): the Keen nose marker over the block, a 3D object, never UI

The owner on rev 87: "ні, розумієш. Над блоком хай буде. Просто не треба це в UI UX пхати" (no, you
see: let it be above the block, just don't stuff it into the UI/UX). Choices: `design/DECISIONS.md`
"spec revision 89". Code 477748e; probe and render 8444b5e.

| Built | How | Test (offline) |
|---|---|---|
| A blocky pink arrow over the target block, owner's client only | `shared/KeenMarker`: 4 parts made once: a pink Neon gem (cube turned 45 degrees, point down) and stem, each in front of a plum `#4A0832` SmoothPlastic rim piece (a plum outline). Anchored, CanCollide/CanTouch/CanQuery/CastShadow false. No GUI | `SkillFx.spec` "rev 89 ... parts in the world": 4 parts, their properties, no GuiBase/Highlight/Light/ParticleEmitter descendant; the controller and builder create no ScreenGui, BillboardGui, SurfaceGui or GUI object |
| Placed over the block and its chip | `SkillFxLogic.keenMarkerFrame`: bottom point over the block's top with a 0.4 stud / 5 px gap, over IceController's chip (70 px, 0.8 studs lift, within 70 studs of the camera), settling onto the block over the next 15 studs; faces the camera; bob 0.12 x height and sway 18 degrees on the 2 s pulse; Low effects still | "reads on a 667 x 375 phone": 3-16 stud blocks at 20/50/90/150 studs, straight and 25 degrees off: 12-40 px tall, over the chip (>= 1 px) and on its centre line (<= 12 px), over the block's top past the chip's range; no jump walking out (< 0.6 studs per 0.25 studs) |
| Sized by distance bands | 5-stud camera-distance bands, 1-stud hysteresis; 16 px at the band's far edge on the reference phone (`pxPerStud`), 2.2-14 studs. Size written only on a band change, one `BulkMoveTo` per frame | "marker frame": the same `cframes` table over 600 frames, 1 resize standing still, <= 28 walking 150 -> 20 studs, <= 2 rocking on a band edge; bob, sway, period; Low effects identical frames |
| Hidden with the outline | `updateSense` sets `keenPart` for both; Thaw focus and "" hide both; back on the first frame after focus | "hides in Thaw focus": the controller's frame emulated; the sources tie `placeMarker` to `keenPart` |
| Codex P3: Hearth glow cache | `SkillFxLogic.hearthEntry`: pick on a Followers/Hearth attribute change, find on a follower model change, measure once per model (GetScale scales it); `glowSeen` (120 studs, 70 degree cone) | "Codex P3": counters flat over 600 steady frames, one pick/find/measure per change; the controller decodes, scans and measures only in `hearthIo` |

Measured offline (`lune run tools/sim/keen_marker_probe.luau`, default camera straight ahead, 667 x 375):

| Block | 20 studs | 50 studs | 90 studs | 150 studs |
|---|---|---|---|---|
| 3 studs | 21.9 px, rows 46-68 | 20.9 px, rows 29-50 | 17.8 px, rows 106-124 | 17.8 px, rows 101-119 |
| 5 studs | 22.7 px, rows 26-48 | 21.3 px, rows 18-39 | 18.0 px, rows 100-118 | 17.9 px, rows 97-115 |
| 8 studs | 23.9 px, rows -6-18 | 21.9 px, rows 1-23 | 18.3 px, rows 91-110 | 18.1 px, rows 92-110 |

Height: 2.2 studs at 20, 3.9 at 50, 6.3 at 90, 9.9 at 150. Offline render (Blender, not Roblox's
renderer): `C:/Noctivane/Sandbox/thaw-a-pet/keen-marker-2026-12-05/` (`front.png`,
`three_quarter.png`, `side.png`, `phone_90_snow.png`, `phone_150_snow.png`, `phone_150_dark.png`,
`sheet.png`): the arrow and its plum outline read at 16-18 px against sky, snow and dark ground.

Known from the numbers, for the Studio check: within the chip's range (camera <= 70 studs) the arrow
sits over the chip, so near a block taller than 5 studs it reaches the top edge at the default pitch
(8 studs at 20 studs: 6 px past it); a far arrow near the horizon (rows 91-124) can sit under the Coins
pill or the boost row when the target is straight ahead.

### Studio checklist, phone (rev 89; 667 x 375 Device Simulator, Play, QA player, Howl Wolf following)

Read `SkillFxController.debugState()` (Client) beside each screenshot: `sense`, `outline`, `marker`,
`markerParts` (4 at most), `markerHeight`, `markerBand`, `markerResizes`, `hearthPicks`,
`hearthFinds`, `hearthMeasures`, `glows`. Do not touch the camera pitch (default).

1. Pine snow: a target at about 20, 50, 90 and 150 studs (walk back from a marked block; the server's
   `Bonuses.senseFor(player)`), straight ahead and 20-30 degrees to the side. The pink arrow stands
   over the block (over its rarity chip within about 57 studs), points down at it, bobs and turns
   calmly every 2 s; the outline pulses. Screenshot each distance; note any distance where the arrow
   is under the Coins pill, the boost row or the top edge, and the block's class.
2. The same on dark ground (Forge basalt) and in the Sanctuary (near-white ice): the arrow and its
   plum outline read.
3. `PlayerGui` and `Workspace.CurrentCamera` hold no `KeenNosePin`, `SkillFxView` or any new GUI; the
   arrow is `Workspace.SkillFx.KeenMarker` (4 parts); a second client sees no `KeenMarker`.
4. Low effects on: the arrow is still (no bob, no turn), the outline steady.
5. Thaw focus on any block: the arrow and outline hide; Exit: both back at once.
6. A new target (thaw the marked block): the arrow moves to the next one. Store the Howl Wolf: the
   arrow and outline go within 1 s.
7. Hearth (Flare Fennec following, a second client with another Hearth pet): the glows sit under the
   pets; stand still 10 s and `hearthPicks`, `hearthFinds`, `hearthMeasures` do not change; follow or
   store a pet and they rise by one or two.
