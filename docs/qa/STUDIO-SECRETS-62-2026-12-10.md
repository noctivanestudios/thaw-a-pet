# Studio check: re-hidden secrets, BUILD_VERSION 62 (2026-12-10)

Scope: the 12 re-hidden secrets of the "secrets hidden for real" round (DECISIONS 2026-12-09) plus
`sec.shrineBell` (documented only, known lint failure). Read-only QA: no save, no publish, no source edits.

## Setup

- Worktree `integration-10` at 605befc, Rojo (port 34880) synced. Studio `801bee2d-...` (Edit, Team Create).
- Synced `World.BUILD_VERSION` = 62 (read from `ServerStorage.WorldBuilders.World`). The Edit world was build 60.
- Ran `tools/studio/rebuild-edit-world.luau` (inline, same code). The MCP reply timed out, as expected.
  Afterwards: `Workspace.World` BuildVersion 62, BuildComplete true, LintFails 0, signature
  `v62;amber=e8504c96:2207;...;sanctum=02cefae6:5199`.
- Cameras: my own eye/mouth cameras (not `secret-views.luau`), worked out from each prop's pivot and box in
  `ServerStorage.SecretAnchors`:
  - eye: player eye height on the line from the prop to the nearest `Walkway` part. It is at that walk
    when the walk is 30 studs away or closer (the hub: 39 studs, the pen front), else 30 studs out.
  - mouth: 7 studs in front of the prop (its LookVector) at +4.
- Images: `C:/Noctivane/Sandbox/thaw-a-pet/coord/secrets-62/` (29 jpg, named `<secret>_eye|mouth.jpg`).

## Console: `[secrets]` relocation warnings (rebuild; Play printed the same four)

| Secret | Planned spot | Why | Landed (anchor `At`) | Shift |
|---|---|---|---|---|
| sec.lanternPath#1 (birch) | (66, 0, -418.8) | on one of the area's keep-outs | (63.8, 3.8, -416.1) | 3.5 studs |
| sec.lunchbox (amber ore cart) | (-72, 0, -895.8) | into a part (-92.4..-69.8, -1.9..8.2, -894.2..-881.6), a hill crag | (-77.1, 0, -906.7) | 12.0 studs |
| sec.tideBell (coral) | (-60, 0, -1355.3) | into a part (-54.3..-47.0, 0..1.9, -1355.7..-1349.7) | (-64.2, 4.2, -1359.5) | 5.9 studs |
| sec.lanternPath#3 (grotto) | (-38, 0, -2708.8) | into a part (-43.8..-38.6, -0.1..1.2, -2718.0..-2712.9) | (-37.1, 3.8, -2702.8) | 6.1 studs |

No `no room ... not built` warning. Anchor counters: `Missing_*` = 0 in every area. Cleared decor: hub 7,
coral 6, grotto 7, polar 5. Play reported `[secrets] 17 anchors, 8 prompts`.

## LogicLint in Studio

How: `execute_luau` (Edit) clones `ServerStorage.WorldBuilders`, swaps `ReplicatedStorage.Shared` for a
clone, the same way as the rebuild tool, then runs `LogicLint.check(workspace.World)`.
Result: **1 error, 4 warnings, 1 waived**.

- Hidden findings:
  - warn `sec.starStones#3` (polar): 41 of 56 ring samples (73 %). This one was kept on purpose (audit).
  - waived error `sec.shrineBell` (Heartwood `KeeperShrine`): 23 of 26 ring samples (88 %), "bare on open
    ground". It is waived by `SECRET_OK`, so it still fails the real lint (known, `feat/heartwood-flare`).
  - None of the 12 re-hidden secrets has a hidden finding.
- Not about secrets:
  - error `blocked polar Biomes/Biome_polar/Dressing/Cluster45/Hero`: in the landmark's approach corridor,
    42 studs from (25, 0, -3182) towards the path. This decor comes from Studio's Random; offline did not
    report it.
  - warn `material hub Hub/HeatTower`.
  - warn `blocked polar Cluster21/Hero/Door`.
  - warn `blocked polar Cluster36/Hero/Door`.
- `LintFails` (PlacementLint) = 0.

## Extra measurement (Studio, raycasts)

Ground eyes (+5) on rings of 12/24/40 studs, 24 bearings. Each eye is tested against the prop's centre
and upper box (for the toad: the body and head, not the cap). The table gives the share that sees the
prop.

| Secret | r12 | r24 | r40 | Seen only within N deg of the mouth |
|---|---|---|---|---|
| snowFriend | 7/17 | 0/12 | 0/16 | 30 |
| wishingWell | 8/17 | 1/13 | 0/18 | 90 |
| starStones#1 | 7/17 | 0/15 | 0/17 | 30 |
| lanternPath#1 | 9/24 | 9/24 | 7/24 | 60 |
| lanternPath#2 | 8/24 | 7/21 | 6/21 | 30 |
| lanternPath#3 | 8/19 | 7/16 | 8/17 | 30 |
| lanternPath#4 | 9/24 | 9/24 | 8/23 | 60 |
| lunchbox | 8/24 | 7/21 | 7/18 | 30 |
| topTerrace | 10/11 | 1/1 | 0/2 | (summit only, climb-gated) |
| tideBell | 8/23 | 8/16 | 8/23 | 60 |
| toad (body) | 8/24 | 8/22 | 6/20 | n/a |
| lostSled | 6/24 | 6/24 | 0/16 | 30 |
| shrineBell | 22/22 | 11/11 | 2/15 | 150 |

From the walk-side eye, none of the 12 props is seen (0 of 5 rays). The one exception is the toad, where
1 ray hits its own mushroom cap above the cover. Every lee prop is seen only from a wedge of about 60 deg
in front of its mouth.

## Play (started by me, stopped by me)

`QA unlockAll` then:

| Visit | How | Result |
|---|---|---|
| sec.wishingWell (hub, prompt Warm 1.5 s) | `character_navigation` from the spawn to the mouth (-191, 0, -48); prompt 7.0 studs; hold | `[achievements] NoctivaneDev found sec.wishingWell` |
| sec.topTerrace (amber, place r4) | QA teleport to the hill foot (-5, 4, -850), then walked (navigation) up the ledges to the cairn (flat 2.8, dy 2.6) | `found sec.topTerrace` (the walk found it; the server move happened before) |
| sec.tideBell (coral, prompt Ring; a moved spot) | QA teleport to (-20, 4, -1320), walked to the mouth (-70.4, 3, -1358.2); prompt 6.4 studs | `found sec.tideBell` |

- Runtime errors: none from the game. The only error came from my own probe (`AssistantCommand`).
- The QA profile is rolled back at session end (`markQA`).
- Multi-step chains (lanterns, star stones) were not ground.
- These were not walk-tested:
  - lunchbox (dig);
  - snowFriend (blizzard) and lostSled (snowfall).

## Verdicts

| Secret | Verdict | Reason |
|---|---|---|
| sec.snowFriend | HIDDEN-OK | Pen 8's back wall hides it from the pen-front walk (0/5 rays, r24/r40 0 seen); the snowman reads clearly from the mouth; the ice-block cheeks are close to a mirrored U (minor) |
| sec.wishingWell | HIDDEN-OK | Hidden behind pen 2; well recognisable; found in Play. Minor: hub Cobblestone makes the rock cheeks read as flat gabion walls rather than natural rock |
| sec.starStones#1 | COVER-UGLY | Hidden, but the prop is unreadable: under the hub's Cobblestone the khaki/wheat star stone renders as a dark cobble slab, the same as its cover boxes; the star shape is barely visible (`starStone1_close.jpg`) |
| sec.lanternPath#1 | MOVED | 3.5 studs (keep-out); still hidden from the walk side; the cover is a lone dark rock on open snow, and the lantern is dark/back-lit in its own shadow (hard to read) |
| sec.lanternPath#2 | HIDDEN-OK | Limestone lump by the beached boat hides it; lantern clear from the mouth |
| sec.lanternPath#3 | MOVED | 6.1 studs (a part in the way); still hidden; now a lone rock on open snow, not visibly "beside the vault" |
| sec.lanternPath#4 | VISIBLE | Hidden from the walk (39 studs) but its mouth faces the crater on a bare field: from 37 studs on the crater side the lantern reads plainly in its alcove (`lantern4_wide_crater_side.jpg`; r40 8/23). The other lee mouths face the zone wall |
| sec.lunchbox | MOVED | 12.0 studs (into a hill crag); still hidden; tipped cart, rails, ore and lunchbox recognisable; the largest shift of the set |
| sec.topTerrace | HIDDEN-OK | Not seen from the hill foot; the cairn (snow cap, red flag) is recognisable on the summit; reached on foot and found in Play |
| sec.tideBell | MOVED | 5.9 studs; still hidden behind the reef corals; the bell in its limestone alcove is clear; reached on foot, Ring counted |
| sec.toad | HIDDEN-OK | The body is hidden from the walk side; the stone toad is recognisable from the mouth; only its own mushroom cap shows over the cover (by design) |
| sec.lostSled | HIDDEN-OK | The snow bank hides it from the walk side; the sled and lantern are clear; the mouth faces the outer wall |
| sec.shrineBell | VISIBLE (known) | Waived lint error, 23/26 ring samples (88 %); my ground cameras landed inside the GreatTree geometry (images not conclusive). Fix on `feat/heartwood-flare` |

Counts (12 re-hidden): HIDDEN-OK 6, MOVED 4, COVER-UGLY 1, VISIBLE 1, UNREACHABLE 0.

## Defects

1. **starStones#1 (hub) is unreadable.** The prop and its cover share the hub's Cobblestone look, and the
   star stone renders dark. Use the Rock/slate stone look the Pine and Polar star stones use (Rock, light
   grey). Or give the hub stone a material the hub Cobblestone variant does not override.
2. **lanternPath#4: the mouth faces the crater**, the busiest open side of the Sanctum. Turn the mouth to
   the zone wall, or put a rock or crystal clump in front of it.
3. **Four spots relocate in Studio** (lantern 1, lunchbox, tide bell, lantern 3). Planned spots hit
   Studio-Random decor or keep-outs. The lunchbox shift (12 studs) is large. All four are still hidden.
   Reserve those footprints before decor is laid out, or choose spots clear of the random hill crags and
   reef pieces.
4. **Lone rock cover in open fields** (lanterns 1, 3 and 4). The cover hides the prop but stands alone on
   bare ground, so it does not read as part of the landscape.
5. Not about secrets: Studio LogicLint error `blocked polar Cluster45/Hero` (approach corridor). The
   offline lint does not see it (Random decor).
6. Known: sec.shrineBell is still exposed (waiver).
