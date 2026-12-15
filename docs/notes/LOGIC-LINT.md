# LogicLint: does each object make sense where it is

Owner 2026-12-08: "make a separate check for such logical problems in the locations' decorations".
The trigger was the Forge secret "Behind the Lava Fall" (`Secrets.lavaNook`, anchor `sec.lavaFall`). It
stands as a free dark box in the open by the rails, and its frozen lava is Glacier on orange, which
renders as green-brown stripes.

`world/LogicLint.luau` is a read-only semantic check of a built world. It is separate from PlacementLint:
PlacementLint asks whether the layout is organic, LogicLint asks whether each object makes sense where
it is. It is **advisory**. It is never a build error and does not run on install. `World.logicLint(root)`
returns `(findings, waived, report)`, and `tests/World.spec.luau` only checks that it runs and that its
findings are well formed.

## Run it

Offline (Lune, no Studio), from the repository root:

```sh
lune run tools/sim/logic_lint.luau                      # the whole world (about 45 s build, < 1 s lint)
lune run tools/sim/logic_lint.luau --zones forge,amber  # only these biomes (no hub), a few seconds
lune run tools/sim/logic_lint.luau --rules orphan,blocked --md --limit 400   # markdown table
lune run tools/sim/logic_lint.luau --survey             # what each rule found to check, per area
lune run tools/sim/run_specs.luau --dom LogicLint.spec  # the rule specs
```

In Studio (command bar or `execute_luau`), on the installed world:

```lua
local LogicLint = require(game.ServerStorage.WorldBuilders.LogicLint)
local findings, waived = LogicLint.check(workspace.World)
print(LogicLint.format(findings, 60))
```

Each finding is `{ rule, severity = "error" | "warn", zone, path, position, message }`; waived findings
also carry `waived`. Errors come first. `LogicLint.counts(findings)` gives counts per rule and zone.

Offline, the decor's `Random` is not Roblox's. Findings about scattered decor (a drift in front of an
igloo door, a rock at a scaffold's ladder) can therefore differ in Studio. Landmarks, secrets, gates and
walls are built the same in both.

## Allow attribute

Set `LogicOk = "<reason>"` on the object or an ancestor to waive every rule for it. To waive only some
rules, list them before the reason, for example `LogicOk = "orphan,blocked: set against terrain in
Studio"`. A waived finding is returned separately with its reason, so it stays visible.

## Rules and thresholds

All sizes are in studs. The avatar is R15: `AVATAR` 5.5 tall, `AVATAR_WIDTH` 2.5, eye height 5,
`JUMP` 7.2, reach across 4, a step of 1.0 is stepped over.

| # | Rule | Checks | Severity and thresholds |
|---|---|---|---|
| 1 | hidden | **Every secret anchor** (`SecretAnchors`: `At`, `Area`, `Kind`) must have a prop of its kind within 25 and a floor under its spot. A spot more than `JUMP` up needs a climb of 7.2-high steps no more than 4 apart (it is then **climb-gated**). Owner 2026-12-09 ("hide them properly"): **every** anchor, whatever its kind, is checked for being hidden: the **walk test** (walk eyes are sampled 7 apart over every `Walkway` top at eye height; the eyes within `SEEN_RANGE` 60 count, the nearest 48 of them) and the **roam test** (ground samples on rings 8, 16 and 24 studs round the spot, 24 azimuths each, at 5 over the ground under them; a sample inside the prop's own bounds + 2, over a floor more than 6 off, or inside a solid opaque part is skipped; not run on a climb-gated spot). An object whose top is under `COVER_MIN` 5 over the spot's floor (a shrub) is no cover; an object secret's own parts are never its cover. **Walk-in hideouts** (`WALK_IN`: RockHollow, CaveGrotto, Shrine, or the `Hidden` attribute) must also be open (an avatar-wide way out at body height) and not show their sides (12 samples 0.3 outside the hideout, a sample inside a mass counts as hidden). | error: no prop, no floor, no climb, enclosed. error: seen by ≥ 25 % of ≥ 4 walk eyes within 60 ("in plain sight"). error: seen from ≥ 80 % of ≥ 12 roam samples ("bare on open ground"). warn: seen by ≥ 10 % of the walk eyes; seen from ≥ 55 % of the roam samples; ≥ 45 % of a hideout's side samples seen. Waivers: `LogicLint.SECRET_OK[name]` or the anchor's `LogicOk`. |
| 2 | orphan | A **niche** is a model with a `Back` slab (≤ 3 thick, 2.5-16 wide, ≥ 4.1 tall, rock-like) and `Side*` / `Wall[LR]` on both sides. A **walk-in mouth** is a dark panel (luminance ≤ 0.12, ≤ 0.4 thick, ≥ 3 wide, ≥ 4.4 tall) that is not one of a tunnel's paired linings. Points 0.8 and 2.5 behind its back face must lie inside another massive part (largest side ≥ 0.6 × its height, smallest ≥ 1.2). | error: under 40 % of the back is set into a mass. |
| 3 | endpoint | **Rails** (≥ 4 `Rail*` bars and ≥ 4 `Sleeper*`): each loose end needs a buffer, stop or chock within 5, or a destination (mine, adit, station, shed, smelter, smithy, tunnel, platform, yard) within 10. Its last 3 studs plus 0.6 need 1 stud of clear ground beside and over them. **Stairs** arrive on a walkable landing. **Ladders** reach a surface and stand on one. **Doors** have a floor and sit in a wall. **Mouths** have depth: cheeks 1.5 and 3 in front. **Lamps** are not sunk into a foreign part and stand on something or hang from something. | error |
| 4 | scale | Height per `PropKind` (`SCALE` table: chair 2.6-6, stool 1.4-3.6, bench 1.4-4.5, table and desk 2.4-4.8 measured to their top, crate 1.2-7, barrel 1.8-6.5, lamp post 6-18, fence 2-7, stove 2-7 without its pipe, and so on). Dwelling doors must be ≥ 1.3 avatars tall (7.2) and ≥ 3 wide. Eaves must sit ≥ avatar + 1 over the floor. Stairs: rise ≤ 1.6, run ≥ 0.8, width ≥ avatar width. A telescope's eyepiece must be 3.6-6.2 over the highest standable floor (≥ 2 × 2) within reach. | Furniture: warn outside the range, error outside 0.7-1.4 × the range. A door shorter than the avatar: error on architecture, warn on decor props. Eaves on architecture, stair width and eyepiece: error. |
| 5 | material | Glacier and Ice read on saturation < 0.45 or hue 0.17-0.92 (whites, greens, blues, violets). Foil reads on grey or gold, CrackedLava on red to orange or dark, DiamondPlate and CorrodedMetal on greys. A Decal, Texture, SurfaceAppearance or a MaterialVariant outside the palette on a face ≥ 36 is texture shading on a large part (owner: small decor only). Opaque Neon is flagged when one face is > 64 or an object totals > 160 (ground and backdrop skipped). | Wrong hue: error from a 10 face, warn from 3; loose parts are grouped per parent and name stem. Shading: error for a decal or texture, warn for a variant. Neon: warn. |
| 6 | style | A landmark that mixes ≥ 3 stacked concentric flat slabs (built mass, not a prop's tiers) with ≥ 8 tilted rock pieces (tilt ≥ 6°). | warn (conservative) |
| 7 | unclear | A model outside the decor folders with no `PropKind` or `Architectural` that is a near-single box: 1-2 visible parts, or one part over 80 % of the volume. Decor bare blocks stay in PlacementLint's `bare` check; this rule does not duplicate it. | warn |
| 8 | blocked | **Landmark approach**: the corridor from `Approach` / `ApproachFrom` to the path, ±6 wide. Any decor footprint in it, or architecture in its middle lane, is flagged. **KeepClear** footprints must have no decor. **Stair feet and top landings**: a clear box tread-width − 0.3 wide, max(1.5 × run, 2.5) deep, from rise + 0.1 to avatar height over the floor. The steps of every flight and the stair's own thin posts do not count. **Ladder feet**: a ladder-wide box 2.5 deep on the climber's side. **Fronts** of doors (door hardware and open leaves skipped), mouths and niches. | error; warn when every blocker is under 1.5 across (a stool), for a decor prop's door (an igloo's), or in front of a niche |

## False-positive tuning (offline world, build 25)

The first Forge-only run gave 6 errors and 149 warnings, and the first full-world run after the Neon,
icicle and mouth tuning gave 18 errors and 28 warnings. Each change below removed a
class of false positive. The owner's cases stayed red.

| Was flagged | Why it was wrong | Change |
|---|---|---|
| 130+ Neon warnings on Forge lava ground patches and backdrop glow | Ground and backdrop glow is lighting design, not an object | Skip Neon in structure folders (Ground, Walls, Path, Bounds, Backdrop, IceField). Neon face 30 → 64, total 120 → 160. |
| 45-icicle walls as 45 findings | One build rule, one finding | Group loose parts per parent and name stem (`EIcicle*`). |
| Glacier keystones and barrier sheets in zone tints (teal, violet) | The painted ice reads on cool and green tints | Glacier and Ice read on saturation < 0.45 or hue 0.17-0.92. Only saturated warm hues are flagged (the lava fall's orange). |
| Forge mine tunnel linings and the smelter's furnace mouth as "flat dark panels" | Linings face each other across a tunnel. A 3 × 4 furnace door is not walk-in | Skip paired parallel dark linings. A mouth must be ≥ 3 wide and ≥ 0.8 avatars tall. |
| A mouth with its rock mass flush behind it read as backless | The side probe started inside the mass | A probe that starts inside a solid has no room. |
| Scaffold ladders "blocked" by their own deck and ice shell; upright ladders facing the wrong side | Own parts; no lean to read the side from | Skip the ladder's own model. An upright ladder stands against the side with a solid within 3. |
| Sanctum Hill (BackL / BackR rock masses) as a free-standing niche | Rock masses 10+ thick, not a niche's back slab | A niche's back is ≤ 3 thick. |
| Polar stove 12 tall, desk and map table over 4.8 | Stove pipe to the roof; lamp and orrery on top | Leave Pipe / Flue / Collar / Chimney / Stack / Chain out of the height. Tables, desks and benches measure the top of their largest level part. |
| Telescope eyepiece 1.9 over "the floor" | The floor was a gallery post top | Floors under an eyepiece must be ≥ 2 × 2. |
| Observatory door blocked by its own swung-open leaf straps | The door's fittings | Skip Leaf / Strap / Handle / Hinge / Groove / Knob / Latch. |
| Shrine "in plain sight" from 85 studs away | A small nook at 85 studs is a speck | An error also needs a seeing eye within 60; otherwise warn. |
| Polar and Sanctum "terraces vs crag" | The terraces were blocky pine tiers | Only built mass counts as terraces, not a prop's tiers. |
| Old Amber switchback (rev < 146): stair top blocked by the next flight's first step | The next flight is walked on | Every flight's steps are walkable in the clear boxes. |
| A stool at the top of the gallery steps as an error | It only narrows the way | Blockers all under 1.5 across give a warn. |
| Igloo doors blocked by drifts or rocks as errors | Decor props' doors are not walked through | warn for decor doors. |

**Recall check on history.** The same lint was run on old trees exported with `git archive` (read-only).
It found these past owner catches:

- **b6f5cd8^** (before rev 144):
  - Amber's stepped pyramid beside a natural crag (`style`: Terraces.Tier1-4 with a 10-piece crag).
  - Forge rails ending under rubble (`endpoint`: "rails run into or end under Mine.Rubble4, Mine.Rubble5").
- **59c7b02^** (before rev 140):
  - Exit-gate lanterns sunk into rock ledges in Amber, Coral, Forge and Polar (`endpoint`, 5 lamps).
  - Amber's mine mouth as a flat black panel (`endpoint`: "a flat dark panel (6x5, Mouth)").
  - Rails under rubble (`endpoint`).

It does not find the rev 134 "cave blocked by buildings" case. That case had no `Approach` attributes
yet, so the corridor rule had nothing to check, and the mine was then backed by a crag mass.

## Findings on the current world (integration-10 at ae3a972, build 25, offline)

Totals: 9 errors and 28 warnings, plus 0 waived.

| Rule | amber | forge | grotto | hub | pine | polar | sanctum | total |
|---|---|---|---|---|---|---|---|---|
| hidden | - | 0e / 2w | 0e / 1w | - | - | - | 0e / 2w | 0e / 5w |
| orphan | - | 1e | 1e | - | 1e | - | - | 3e |
| endpoint | - | - | - | - | - | - | - | 0 |
| scale | - | - | - | - | 1e | 0e / 9w | - | 1e / 9w |
| material | - | 1e / 4w | 0e / 1w | 0e / 1w | 1e | 1e | 0e / 4w | 3e / 10w |
| style | - | - | - | - | - | - | - | 0 |
| unclear | - | - | - | - | - | - | - | 0 |
| blocked | 2e | - | - | - | - | 0e / 4w | - | 2e / 4w |

Birch and coral have no findings. For coverage, the survey found what each rule had to check:

- Amber: 1 mouth, 4 flights and 9 ladders.
- Forge: 1 niche, 1 mouth and 2 track ends.
- Grotto: 1 niche.
- Pine: 1 niche and 1 door.
- Polar: 1 flight and 10 doors.
- Sanctum: 1 flight.
- Secrets: 19 anchors, 5 of them hideouts.

Paths are relative to `Biomes/Biome_<zone>/`. Positions are world studs.

| # | Sev | Rule | Zone | Object | Position | Why |
|---|---|---|---|---|---|---|
| 1 | error | orphan | forge | Dressing/LavaFall (`sec.lavaFall`) | (65, 4, -2287) | **The owner's lava nook.** A niche (back 12 × 8) standing free, 0 % of its back set into rock, a wall or a building. |
| 2 | error | material | forge | Dressing/LavaFall | (71, 4, -2290) | **The lava nook.** Glacier on orange on Fall1-3 (largest face 15): reads as green-brown stripes. |
| 3 | warn | hidden | forge | Dressing/LavaFall | (68, 0, -2287) | **The lava nook.** 100 % of its sides on show from the walks: a box in the open. |
| 4 | warn | hidden | forge | Dressing/LavaFall | (68, 0, -2287) | **The lava nook.** Its spot is seen from 7 of 44 walk eyes (16 %, nearest 28). It faces away from the rails, so the spot itself is only partly seen. |
| 5 | error | blocked | amber | Landmark/Timberwork, Flight2 | (-10, 7, -864) | **The owner's Amber stair case.** Stair foot (Flight2Tread1, on bench A at y 7.4) blocked by Cut.BenchB1 (bench B's rock block, top 11.6) and Cut.Strata15. |
| 6 | error | blocked | amber | Dressing/Cluster38/Hero (scaffold) | (-23, 1, -1000) | Ladder foot blocked by rock1.Stone and rock1.Frost: a decor rock at the scaffold ladder (offline decor layout). |
| 7 | error | orphan | grotto | Dressing/CaveGrotto (`sec.echoCave`) | (16, 4, -2793) | Same build as the lava nook: a cave niche (back 11 × 9) standing free, 0 % backed. |
| 8 | warn | hidden | grotto | Dressing/CaveGrotto | (16, 0, -2789) | 75 % of its sides on show: a box in the open. |
| 9 | error | orphan | pine | Dressing/RockHollow (`sec.owlHollow`) | (18, 4, -1838) | A rock hollow (back 9 × 8) standing free, 0 % backed. |
| 10 | error | scale | pine | Landmark/Cabin/Door | (60, 1, -1780) | Cabin door 4.6 tall, shorter than the avatar; doors need 7.2+ (owner: houses at player scale). |
| 11 | error | material | pine | FrostBarrier (Crest2, Crest4) | (6, 26, -2036) | Glacier on a saturated warm crest colour (face 57). |
| 12 | error | material | polar | FrostBarrier (Crest2, Crest4, Crest6) | (-13, 24, -3429) | Glacier on a saturated warm crest colour (face 58). |
| 13 | warn | hidden | sanctum | Dressing/Shrine (`sec.shrineBell`) | (18, 3, -3713) | 88 % of its sides on show. |
| 14 | warn | hidden | sanctum | Dressing/Shrine | (18, 3, -3713) | Its spot is seen from 6 of 9 walk eyes (67 %), but the nearest is 85 away. |
| 15 | warn | blocked | polar | Landmark/Gallery, Step4 | (20, 6, -3211) | The stair top is narrowed by the observer's stool (Stool.Seat). |
| 16 | warn | blocked | polar | Dressing/Cluster21/Hero/Door (igloo) | (38, 0, -3095) | Igloo door blocked by a snow drift (offline decor layout). |
| 17 | warn | blocked | polar | Dressing/Cluster24/Hero/Door (igloo) | (-94, 0, -3265) | Igloo door blocked by a snow drift (offline decor layout). |
| 18 | warn | blocked | polar | Dressing/Cluster36/Hero/Door (igloo) | (-98, 0, -3151) | Igloo door blocked by a rock (offline decor layout). |
| 19 | warn | scale | polar | Dressing/Cluster19/Hero/Door (igloo) | (-11, 0, -3143) | Igloo door 2.0 wide (doors 3+). |
| 20-28 | warn | scale | polar | Dressing/Cluster19, 21, 23, 24, 32, 36, 40 and 44/Hero/Door (igloos) | (-11, 0, -3143) and others | Igloo doors 2.2-3.2 tall against the 5.5 avatar: doll-house props. |
| 29-32 | warn | material | forge | Walls (EIcicle*, NEIcicle*, NWIcicle*, WIcicle*) | (120, 29, -2077) and others | Glacier icicles tinted warm orange (104 parts, faces ≤ 9). |
| 33-35 | warn | material | sanctum | Walls (EIcicle*, NIcicle*, WIcicle*) | (120, 25, -3545) and others | Glacier icicles tinted warm gold (109 parts, faces ≤ 9). |
| 36 | warn | material | grotto | Landmark/Spring | (19, 1, -2741) | Opaque Neon 299 (largest face 112). |
| 37 | warn | material | hub | Hub/HeatTower | (0, 24, 18) | Opaque Neon 434 (largest face 119). |
| 38 | warn | material | sanctum | Landmark/SunGate | (18, 44, -3679) | Opaque Neon 144 (one 12 × 12 face). |

The world builders are not changed here. These findings go to the coordinator. Rows 1-5 are the two
cases the owner reported, and rows 7 and 9 are the same pattern in two more hideouts.

Resolved since (2026-12-09, branch `feat/world-forge-amber`, BUILD_VERSION 30): rows 1-4 (the lava nook is
set into a basalt crag, `Secrets.lavaCrag`; its fall is orange smooth ice with glowing cores, no Glacier;
25 % of its sides seen from the walks, under the 45 % warning), row 6 (no decor scaffolds any more) and
rows 29-32 (Forge icicles orange-tinted SmoothPlastic, `Biome.WARM_ICICLES`). Forge 2e/6w -> 0e/0w, Amber
2e/0w -> 1e/0w (row 5, the owner's Amber stair case, stays open), world 9e/24w -> 6e/18w.
Resolved on `feat/world-houses` (build 30, 2026-12-09): row 10 (the Pine cabin is replaced by a walk-in
house, door 4.4 × 8.0), row 15 (the gallery and stool are replaced by the observing bridge and an
observer's chair at the deck's far end) and rows 16-28 (igloos at player scale, doors 4.0-4.4 × 7.8-8.6 in
a passage; a cluster keeps its companions out of the igloo's doorway). Whole world after: 8 errors and 11
warnings, no new finding.

## World lint debt pass (branch `feat/world-barrier-crests`, BUILD_VERSION 34, 2026-12-09, offline)

Base: integration-10 at 1916e98 (build 32, with the Heartwood). Whole world, `lune run tools/sim/logic_lint.luau`:
5 errors and 5 warnings before, 0 errors and 4 warnings after.

| Zone | Before | After | Fixed |
|---|---|---|---|
| amber | 1e / 0w | 0 | Timberwork Flight2's foot blocked by bench B1's turned corner (`Cut.BenchB1`, `Cut.Strata15`) |
| grotto | 1e / 2w | 0e / 1w | Echo Cave orphan (error) and "75 % of its sides on show" (warn) |
| hub | 0e / 1w | 0e / 1w | - |
| pine | 2e / 0w | 0 | FrostBarrier Crest2/4 Glacier on orange (error), Owl's Hollow orphan (error) |
| polar | 1e / 0w | 0 | FrostBarrier Crest2/4/6 Glacier on gold (error) |
| sanctum | 0e / 2w | 0e / 2w | - |
| birch, coral, forge | 0 | 0 | - |

The fixes:

- **Frost-barrier crests** (`world/Biome.luau`, frostBarrier). Every other crest chunk is in the next zone's
  accent. The Forge's orange and the Scar's gold took the Glacier texture as green-brown stripes, so those
  chunks are now smooth tinted ice (SmoothPlastic, transparency 0.15, reflectance 0.25) in
  `Biome.WARM_ICICLES`, the colours of those zones' wall icicles. The other barriers keep Glacier, and the
  layout is unchanged because the Random calls are the same.
- **Owl's Hollow and Echo Cave** (`world/Secrets.luau`). `Secrets.hideoutCrag` sets each niche into a rock
  outcrop (a separate `HideoutCrag` model, PropKind `Outcrop`), as the Forge's lava nook was set into its
  crag:
  - two masses behind take the back 0.2 into them;
  - a cheek on each side takes a side wall, and the walls' front ends stay in view as the jambs;
  - a lower shoulder, a boulder, a crown and snow break the outline;
  - nothing stands in front of the mouth.

  The footprints (`Secrets.FOOT.rockHollow`, `echoCave`) include the crag, so the placement search keeps
  room for it. Both are now 100 % backed. The Echo Cave's sides are hidden as well.
- **Amber Flight2** (`world/Landmarks.luau`). Bench B1 is turned 0.1 rad, so its north-east corner reaches
  x -1.6 at the flight's z. The flight's foot was at x -1, inside that rock. The flight now starts at x 1.5.
  The pocket between the corner and the first tread is 3.1 wide on bench A, so a player turns onto the
  tread from the plank walk. The benches, strata, nodules and the ladder are unchanged.

Left, with the reason:

| Zone | Finding | Why it stays |
|---|---|---|
| grotto | Landmark/Spring: opaque Neon 299 (largest face 112) | The glowing spring is lighting design: owner playtest 2026-12-03 asked for it after a flat Neon sheet read as nothing. Its basin and pool are discs, which belong to the parallel round-shapes pass. |
| hub | Hub/HeatTower: opaque Neon 434 (largest face 119) | The Heat Tower's glow is the hub's beacon for the heat mechanic, and the mechanics are frozen (2026-12-09). |
| sanctum | Dressing/Shrine (`sec.shrineBell`): 79 % of its sides on show | It stands where spec rev 153 puts it, in the notch of the crater's far rim, with its gold screen towards the core. The bounding-box model does not see the rim's slopes or terrain. The Scar and Heartwood are outside this pass, so this is left for an owner look in Studio. |
| sanctum | Dressing/Shrine: its spot is seen from 2 of 2 walk eyes, the nearest 90 studs away | A speck at 90 studs. An error needs a seeing eye within 60. |

TopSpeedGate (not LogicLint) failed on the same base: "sanctum seal top 33.0: a jump from Polar
NECrest1Snow (top 40.8) reaches 48.3".

- **Cause.** The fault was the spec's surface model, not the geometry. The passage check takes the top of
  every collidable box as a floor. Since 008d148, the Polar wall's face next to the Scar gate
  (`world/WallCreep`) is one layer of flush blocks 2.5 deep, stacked in rows. Their tops at 7.5, 10 and
  17.5 lie inside the wall, and the check read them as a stair:
  `NWFace3 → NWFace4 → NWFace5 → NWFace1 (the wall top, 22.5) → ExitGate.Lintel 28.4 → NWCrest7 35.8 → NECrest1Snow 40.8`.
- **Measurement.** A probe sampled every top: under every top below the wall's own top, flush blocks cover
  all of it. With buried tops left out, the highest surface a jump reaches in that passage is the foot
  ledge's snow at 9.2 (9.2 + 7.5 = 16.7, under the seal top of 33). Every other passage tops out at its
  gate plinth (2.0).
- **Spec change.** The spec now leaves out a part whose whole top is covered by unturned blocks resting on
  it (`exposedTop`, sampled every half stud). Turned parts and wedges never count as cover, so the check
  stays on the safe side. The reason is recorded in the spec and in DECISIONS.

## Secrets hidden for real (branch `feat/secrets-hidden`, BUILD_VERSION 59, 2026-12-09, offline)

Owner rule 2026-12-09: "You call it a secret. It stood in literally the most visible place in the zone. If
you make secrets — hide them properly." Audit: `Sandbox/thaw-a-pet/coord/SECRETS-HIDDEN-AUDIT.md`.

- Rule 1 now checks every anchor (it read a `HIDEOUTS` kind list before, so an object secret in the open
  was never checked). The walk test keeps the old thresholds; the roam test is new (rings 8/16/24, error at
  80 %, warn at 55 %, 12 samples at least, climb-gated spots exempt). `tests/World.spec` fails on any hidden
  error ("every secret is hidden for real").
- Waiver record: `SECRET_OK["sec.shrineBell"] = "hidden: moved by heartwood-buttress branch"`. The keeper's
  shrine is built by `world/Heartwood.luau`, which another branch is changing to move the shrine into a
  hidden pocket. Remove the waiver when that branch merges, and check the shrine passes.
- Offline, before → after (walk = share of walk eyes within 60 that see the spot; roam = share of ground
  samples 8-24 round it that see it):

  | Secret | Before | After |
  |---|---|---|
  | `sec.snowFriend` | walk 36 % (error), roam 77 % | walk 0 % (0/28), roam 38 % |
  | `sec.wishingWell` | walk 90 %, roam 100 % (errors) | walk 0 % (0/28), roam 42 % |
  | `sec.starStones#1` | walk 96 %, roam 90 % (errors) | walk 0 % (0/28), roam 36 % |
  | `sec.lanternPath#1` | roam 87 % (error) | walk 0 % (0/18), roam 36 % |
  | `sec.lunchbox` | roam 98 % (error) | no eye within 60, roam 44 % |
  | `sec.topTerrace` | climb-gated, no eye within 60 | the same, set back behind a crest |
  | `sec.tideBell` | roam 85 % (error) | no eye within 60, roam 33 % |
  | `sec.lanternPath#2` | roam 95 % (error) | no eye within 60, roam 36 % |
  | `sec.toad` | roam 97 % (error) | no eye within 60, roam 50 % |
  | `sec.lanternPath#3` | roam 87 % (error) | no eye within 60, roam 35 % |
  | `sec.lostSled` | roam 88 % (error) | no eye within 60, roam 30 % |
  | `sec.lanternPath#4` | walk 80 %, roam 100 % (errors) | walk 0 % (0/11), roam 36 % |
  | `sec.starStones#3` | roam 63 % (warn) | unchanged (the audit keeps it) |

- Hidden findings: 14 errors and 2 warnings → 0 errors and 1 warning (the Polar star stone).

## Limits

- Every shape is its bounding box: balls, cylinders and wedges over-occlude. There is no terrain, and
  each visibility sample is one ray.
- The heuristics (niche and mouth detection by part names and darkness, stairs by stacked level parts,
  ladders by `Rung*`) are tuned on this world. New builders that follow other naming may need a rule
  update, or `LogicOk` with a reason.
- The approach corridor needs the landmark's `Approach` / `ApproachFrom` and the IceField's path
  attributes. Without them only the mouth, door and stair fronts are checked.
