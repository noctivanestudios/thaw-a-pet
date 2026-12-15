# SEC-01 / SEC-02 notes: secrets (spec rev 111, rev 119)

**Spoilers.** Internal note: never copy the places, props or triggers into player-facing material (store page,
social posts, loading tips, the Achievements panel). Content: `design/ACHIEVEMENTS.md` spoiler section;
rules: GAME_SPEC R28, §3 "Achievements, secrets and style", §4 Achievements, revision 119.

Built offline in `worktree-agent-a528e16f229e5b8aa` (no Studio). Feature status is unchanged (the
coordinator runs `game-plan`). The Secrets segment of the Achievements panel (SEC-01-AC3 layout) is ACH-02's
panel (Integration 5 branch); this branch adds no achievement UI.

## Modules

| Module | Side | What |
|---|---|---|
| `Secrets/Catalogue` | server only | the 14 secrets (ACH-01) and `places`: per secret one step, a chain one per step: zone, trigger (place radius, prompt verb and hold, dig), condition; all `built` |
| `Logic/SecretLogic` | shared, pure | `placeReady`, `dwell`, `jumped`, `promptOk`, `digOk`, `nextStep`, `condition`, `anchorName`; no secret content |
| `Systems/Secrets` | server | loads `ServerStorage.SecretAnchors`, binds the world's prompts by position, 0.5 s place poll of the current area, prompt re-checks, dig catches (`Catch.onCaught`), `state.secretLit`, QA |
| `Systems/Achievements` | server | `secretFound` / `secretStep` (ACH-01): mark once, grant once, AchievementDone, SecretStep per step, Titles.check (Wanderer 5, Secret Keeper 14, Lantern Keeper, Star Reader) |
| `world/Secrets` | world builder | the 19 props (+ Pine's crag), placement search, anchors (Configurations: At, Area, Kind, Prompt, Glow, Emblem) and the build counters `Cleared_<area>` / `Missing_<area>` on the anchors folder |
| `world/World.install` | world builder | moves `SecretAnchors` to ServerStorage (a scratch parent in tests) before the world is parented |
| `Controllers/SecretGlowController` | client | draws the player's own lit lanterns (warm window, at most 4 PointLights) and star stones (Neon star), and the next step's zone emblem |
| `tools/studio/secret-views.luau` | Studio tool | fixed cameras per prop (eye, high, in) for the visual check |

## The secrets (where, how, reward)

| Secret | Where | Prop | How it is found | Condition | Reward |
|---|---|---|---|---|---|
| Snow Friend | hub, behind pen 8 (east column) between two snow banks, its mouth to the lobby wall (owner 2026-12-09: hidden for real) | snowman with scarf, carrot nose, stick arms, drifts | stand within 6 studs for 1 s | Blizzard | Decor: Snow Friend |
| Wishing Well | hub, behind pen 2 (west column) in a grey rock alcove, its mouth to the lobby wall (was the Core Ice court's rim) (owner 2026-12-09: hidden for real) | stone well, roof, bucket, ice to the brim, drift | prompt "Warm", hold 1.5 s | none | Beam: Wishwater |
| Hollow Log (REMOVED, owner 2026-12-09: unhosted, `built = false`) | (was Birch, beyond the frozen pond) | (removed) | not findable | none | none (Fern removed) |
| Miner's Lunchbox | Amber, a nook of ochre rock at the hill's foot away from the path; the ore no longer glows (owner 2026-12-09: hidden for real) | tipped ore cart, rails, pick, lunchbox | catch a digging pet within 15 studs | none | Beam: Ore Glint |
| Top Terrace | Amber, the quarry summit (stairs up the front), set 2 studs back behind a low crest of rock (owner 2026-12-09: hidden for real) | stone cairn with a ribbon | stand within 4 studs | none | Beam: High Noon |
| Tide Bell | Coral, a limestone and coral-red alcove west of the reef arch (was between its feet) (owner 2026-12-09: hidden for real) | ship's bell in frozen seaweed on driftwood | prompt "Ring" | none | Decor: Tide Bell |
| Owl's Hollow | Pine, behind the timber gate | rock cave, fallen pine across the mouth, nest with pebbles | stand inside, 3 studs | night | Beam: Night Sky |
| Behind the Lava Fall (REMOVED, owner 2026-12-09: unhosted, `built = false`) | (was Forge, landmark's hidden side) | (removed) | not findable | none | none (Smoke Quartz removed) |
| Sleeping Toad | Grotto, under its giant mushroom in a nook of dark rock on the hidden side (owner 2026-12-09: hidden for real) | frosted stone toad | prompt "Warm", hold 1.5 s | night | Decor: Toad Statue |
| Echo Cave | Grotto, behind the domed vault | side cave, 3.6 x 7 gap between mushroom columns, still pool, Neon pebbles | stand inside, 3 studs | none | Beam: Glowworm |
| Lost Sled | Polar, near the outer wall in the lee of a snow bank with an ice shard (owner 2026-12-09: hidden for real) | overturned sled, rope, unlit lantern, drifts | stand within 5 studs | Snowfall | Beam: Glacier |
| Hidden Shrine | Sanctuary, behind the white terraces | shrine roof over a gong, white screen with gold trim and a gap | prompt "Ring" | none | Beam: Lotus |
| Lantern Path (chain) | each in a rock nook: Birch east of the pond, Coral by the beached boat, Grotto beside the mushroom vault, the Scar uprange of the crater (owner 2026-12-09: hidden for real) | 4 old stone lanterns | prompt "Warm" (1 s) on each, in that order | none | Title: Lantern Keeper |
| Star Stones (chain) | hub behind pen 10 among blue-grey rocks (owner 2026-12-09: hidden for real), Pine crag top (rock steps), Polar beside the telescope dome | 3 carved star stones | stand on each (2.5 studs) in that order | hub and Pine at night, Polar on an Aurora Night | Title: Star Reader |

Plus Wanderer (Rare title) at the 5th secret and Secret Keeper (Legendary) at the 14th.

## Rule details settled by the build (rev 119)

- Place: root within the radius (flat) and 3 ± 3 studs over the anchor (standing on the spot, not on a roof),
  on ground (ray down from the root), no movement flag in the last 2 s (new character, R21 overdraw or return,
  a move between two polls over walk x 1.3 x dt + 6 studs), condition and zone, held 1 s (0.5 s poll: 1-1.5 s).
- Prompt: `ProximityPromptService.PromptTriggered`, re-checked: root within 10 studs (3D) of the prompt part, a
  clear ray from the head (the prop itself excluded), at most 2 tries a second (a refused try uses the rate),
  condition and zone. The hold is the client's (cosmetic reward; range, sight and condition still hold).
- Dig: `Catch.onCaught` info `at` (catch point) and `paid` (bound or paid crack counts for none).
- Placement: first pass keeps every part; second pass may replace ordinary decor in the footprint; else the
  prop is skipped with a warning (`Missing_<area>` > 0) and `Systems/Secrets` warns "no anchor".

## Offline evidence (this branch)

- `node tools/rbx-check.mjs`: PASS (format, 0 lint/type errors or warnings, rojo build).
- `lune run tools/sim/run_specs.luau --dom Secrets.spec SecretsEngine.spec World.spec Achievements.spec
  Titles.spec Catch.spec`: passed 98, failed 0, skipped 7 (Secrets.spec 9, World.spec 30 incl. 5 SEC-02
  cases, Achievements.spec 16, Titles.spec 5, Catch.spec 38; skipped: SecretsEngine.spec 5 and Titles.spec 2
  engine tests, which need Play).
- `node tools/game-plan.mjs validate`: ok (98 features, 0 warnings).
- Offline SpatialAudit (Dressing of every area, `tools/sim` DOM): floating 0, sunk 0; no secret prop in any
  clipping, tilt, scale, row or mirror finding. Offline layout: `Cleared_*` = 0 and `Missing_*` = 0 everywhere.

Ready to paste (the coordinator runs `game-plan done`; engine and visual ACs need the checklist):

```
--evidence "SEC-01-AC1=tests/Secrets.spec (lune run tools/sim/run_specs.luau Secrets.spec, passed 9/0): the 14 secrets match design/ACHIEVEMENTS.md (places, triggers, conditions, rewards, all built, flags on, the 4 secret titles); every place step found exactly inside its radius at standing height, never 0.05 outside, in the air, within 2 s of a movement flag, in the wrong condition or a locked zone; dwell 0.9 s no, 1 s yes, a break restarts; prompts 9 studs yes, 11 / 30 no, no sight no, 3rd try in a second refused; dig 14 yes, 16 no, other twist no; chains only the next step; Wanderer at 5, Secret Keeper at 14"
--evidence "SEC-02-AC1=tests/World.spec (lune run tools/sim/run_specs.luau --dom World.spec, passed 30/0): 19 anchors, one per catalogue step, each with its prop once in its area (3-30 parts, PropKind), Missing_* = 0; each prop within 18 studs of other decor or a landmark; 8 prompts, one per prompt prop, verb and hold from the catalogue, no object text, 8 studs, line of sight, on the anchor; hideouts have 6.9+ studs of headroom and a roof; no Workspace name or attribute names a secret; World.install moves the anchors out of the world; PlacementLint, ConnectLint and CoplanarLint pass"
```

## Studio checklist (batch session; one owner session per batch)

0. **Sync and build.** `rojo serve`; run `tools/studio/rebuild-edit-world.luau` (Edit) -> `ok=true`.
   `ServerStorage.SecretAnchors` has 17 children (19 steps less the two unhosted, owner 2026-12-09); read its attributes: every `Missing_<area>` = 0 (if not,
   that prop had no room in Studio's layout: record it as a defect of the search, not of the lint), note the
   `Cleared_<area>` counts. `Workspace.World` has no `SecretAnchors`. Save a recoverable version first.
   Owner 2026-12-09 (secrets hidden for real, build 59): the output should have no `[secrets] <area>: ... does
   not fit at ... searching round it` lines. Such a line means a random landmark piece or a clearing took the
   exact spot in Studio; the prop and its cover then stand nearby. Record it, with the new spot.
1. **Specs in Studio.** In Play: `QA:Invoke("runTests", uid, "SecretsEngine")` (5 tests: anchors only in
   ServerStorage and no Workspace marker; prompt from 30 studs refused, in range found once with Wishwater;
   a server move onto the Top Terrace does not count in the flag window, standing on it counts once; the toad
   by day refused (skips at night, `time 12` first); lantern steps in order only, SecretStep 1 and 2, two lit
   lanterns with emblems coral, grotto). Then `World` (the SEC-02 cases on Studio's layout, plus "decor is
   grounded" with SpatialAudit on the installed world) and `AchievementsEngine` (regression). Console: one
   `[secrets] 17 anchors, 8 prompts` line, no `[secrets] no anchor` or `no room` warnings.
2. **Fixed cameras per prop** (`tools/studio/secret-views.luau`, Edit, set `VIEW`; `VIEW = ""` lists them):
   for each of the 17 anchors `<name>:eye` (player eye, 5 studs over the prop's ground, in front) and
   `<name>:high` (22 studs up, 30 degrees round, looking down); for the 4 hideouts also `<name>:in` (a head
   on the secret's spot, facing out). Names: `sec.snowFriend`, `sec.wishingWell`, `sec.starStones#1` (hub);
   `sec.lanternPath#1` (Birch); `sec.lunchbox`, `sec.topTerrace` (Amber); `sec.tideBell`,
   `sec.lanternPath#2` (Coral); `sec.owlHollow`, `sec.starStones#2` (Pine);
   `sec.toad`, `sec.echoCave`, `sec.lanternPath#3` (Grotto); `sec.lostSled`, `sec.starStones#3` (Polar);
   `sec.shrineBell`, `sec.lanternPath#4` (Sanctuary). By day, and at night for Owl's Hollow, the toad, the
   star stones and the lit lanterns. Screenshots go to a visual-review subagent (opus, high) with
   SEC-02-AC3: each prop reads as what it is (no abstract block), fits its zone's look and the blocky cartoon
   direction, nothing floats, sinks or clips, no text or sign points at it, it stands in a clump.
   Build 59 adds, for each re-hidden secret: from the nearest walk (`:eye`) the prop is not in sight; its
   cover (model `Cover`, kinds Outcrop, SnowBank, Crest) reads as a rock, snow or coral-limestone outcrop
   grounded in the zone; and from in front of the cover's mouth the prop is recognisable. Offline references
   are in `Sandbox/thaw-a-pet/coord/secrets-hidden/render/` (`sheet_eye.png`, `sheet_mouth.png`).
3. **SpatialAudit** per area holding a secret prop (Hub, every Biome): `SpatialAudit.report(area.Dressing,
   { ground = { area.Ground, area.Path } })` as World.spec does; floating 0, sunk 0; no secret prop
   (Snowman, Well, OreCart, Cairn, TideBell, RockHollow, MushroomToad, CaveGrotto, Sled,
   Shrine, StoneLantern, StarStone, Crag) in the clipping, tilt, rows or mirror lists.
4. **Routes on foot** (SEC-02-AC2; default character, Boots 0, normal jumps): from each zone's path to the
   the Top Terrace cairn (stairs), Owl's Hollow (left half of the mouth),
   Echo Cave (the gap), the Hidden Shrine (behind the terraces, through
   the screen gap), the Lost Sled, the Pine crag top (rock steps), and to every prompt and lantern. Each route
   reads as natural dressing (no ladder or sign). Repeat the four hideouts with a tall avatar (Rthro body,
   height scale 105 %): it walks in without crouching or catching its head.
5. **Finds by rule** (SEC-01-AC2, SEC-02-AC2), one at a time with `achReset(uid)` between groups, QA
   `time <hour>` for night and `weather <id> [seconds]` for `snowfall`, `blizzard` and `aurora` (with
   `time 22`): each secret found in its
   condition and not outside it; one toast each (once ACH-02's toast is merged), `AchievementDone` once,
   the look or item in `style`, and Wanderer at the 5th find. `secretGo(uid, name)` puts the character
   beside an anchor (a server move: it counts as a flag, so walk the last steps).
6. **Dig secret feasibility.** In Amber, chase a digging runner to within 15 studs of the ore cart and
   catch it. If runners never come that close in practice, record it (open question below).
7. **Chains.** Lanterns Birch -> Coral -> Grotto -> Sanctuary: each warmed lantern lights for that player
   only (a second client sees it dark) and shows the next zone's emblem on its cap; warming Coral first
   leaves it dark. Star stones hub (night) -> Pine (night) -> Polar (Aurora Night): each lit stone glows
   only for that player and shows the next stone's zone emblem.
8. **Client view.** On a client: `Workspace` has no object named after a secret and no "sec." attribute;
   `ProfileController.state.achievements.secrets` lists unfound secrets as `{ found = false }` only;
   `state.secretLit` is empty before the first chain step.

## Open questions

- **Dig secret reach.** The ore cart stands at the foot of the Amber terraces on the landmark's far side
  from the path (searched from 50 studs out). Whether a digging runner can be steered within 15 studs of it is a playtest
  question (checklist 6); if not, the cart moves nearer the ice field (a world change, no rule change).
- **Prompt hold.** The hold time is enforced by the client only; a scripted trigger skips the hold but not
  the range, sight, rate or condition checks. Acceptable for a cosmetic reward; a server hold check
  (PromptButtonHoldBegan timing) can be added if the owner wants it.
- **Prompts stay for done steps.** A warmed lantern still shows "Warm" (the server refuses it). Hiding a
  prompt per player needs client-side prompt filtering; not in rev 111.
