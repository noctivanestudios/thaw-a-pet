# Spec rev 146: the Amber Quarry, a rock hill cut into benches

Owner, 2026-12-08 (`design/owner-input/2026-12-08-amber-landmark.md`): "виглядає дивно. Стиль печери не
співпадає з стилем пірамиди. Аби піраміду під стиль печери, або незнаю. Будь ласка, уважно подумай, як це
найкраще зробити. Це візитівка локації як не як". On the first build the owner added, of the adit on the
summit: "давай більшим це зробимо" (let's make this bigger). Branch `feat/amber-quarry` from `integration-10`
(f19b5c1). Decisions: `design/DECISIONS.md` "spec revision 146". No plan feature, no gameplay rule or number
changes. `World.BUILD_VERSION` 24 (23 is used by parallel branches).

## What was built (`world/Landmarks.luau`, `BUILDERS.amber`)

- **Quarry frame.** `Quarry.FRAME`: turned 25 degrees from the entry towards the path, mirrored in x when
  the path lies on -X (`W`). The footprint radius is still 62.
- **Hill** (`Hill`, Architectural).
  - The summit core is a 38 x 32 plateau whose top is at 28 (`Quarry.SUMMIT`).
  - 21 crags in the rev 140 adit crag's language form the back, a peak, a west ridge reaching over the
    benches' west ends and an east spur falling towards the yard. Each crag (`crag()`) has:
    - a near-level base buried 1.15 studs (tilt 0.012), because SpatialAudit's sink tolerance is 1.5;
    - a leaning mass settled on the base, tilted 0.09-0.19;
    - a cap rock on some of the tall ones;
    - chips on the outer step and an uneven two-slab snow drift;
    - its own value of the rock colour.
  - Two fallen-rock clumps, a summit snow field west of the adit and two loose-rock clumps.
- **Cut** (`Cut`, Architectural). Eleven bench blocks in three tiers (A 4.0-7.8, B 10.2-14.5,
  C 17.4-21.5), plus the summit's cut face.
  - The blocks' fronts, heights and headings differ.
  - The fresh-rock tones are #D1915E and #C68650.
  - Strata are #A86C3E layers 1.2-1.6 studs thick at eight fixed heights. Each crosses a face in one piece,
    or in two when the face is 12 or more wide.
  - Four amber nodule clusters, each with one Neon core and three matte half-sunk chunks. One PointLight.
  - Broken lips, rubble clumps at the feet, and snow caps on flat tops only.
- **Timberwork** (`Timberwork`, Architectural).
  - Four flights, Flight1-4. Treads rise 0.85-0.93 stud.
  - Landings with corner posts, and handrails on the open side.
  - Rock packing under each flight's upper half. In Play, the navigator had walked in under flight 2.
  - Plank walks on bench A and along the summit's front, and a ladder from bench A to bench B.
  - The landing deck in front of the adit (`Landing1-3`).
- **Mine** (`Mine`, Architectural).
  - It is the rev 140 adit scaled up, at `Quarry.ADIT` on the summit. The cross-section is x2 and the depth
    x1.45.
  - Portal: posts 9.6 studs apart, 11.3 studs clear under the lintel (the avatar is 5.2).
  - Tunnel: 15 studs deep, with three timber sets, a lantern and its PointLight, rubble, two planks and a
    seal before the second set.
  - Rock mass: cheeks, a back cheek, a roof slab, a back wall, a crown, a brow over the lintel and a leaning
    spire, about 24 studs over the summit, and two slabs lean on the back wall. Snow lies on the east cheek.
    The lamp post scale is 1.35, so its lantern sits near the lintel. The tunnel skin is dark and the lantern
    light short (range 9), so the tunnel falls dark behind the second set.
- **Props** (each a Model with `PropKind`, in clumps of uneven size):
  - Derrick (an A-frame lifting a cut block off bench A, rope, hook, winch);
  - CutBlocks and CutBlocks2;
  - RawAmber 1-3 (one Neon core and a light in the first);
  - AmberCrate, Wheelbarrow, SortingBench, ToolRack.
- **Secrets.** The Top Terrace cairn stands at the summit's west end beside the stair landing
  (`Landmarks.AMBER_CAIRN`, `world/Secrets.luau`).

## Budget (the Amber landmark, Studio Edit)

| | Parts | Lights | Emitters | Neon |
|---|---|---|---|---|
| Before (rev 140 tiers) | 160 | 1 | 0 | - |
| After (rev 146, bigger adit) | 455 | 3 | 0 | 11 |

The mine is 62 parts of the 455.

## Checks

- **Offline.** `node tools/rbx-check.mjs`: PASS. `lune run tools/sim/run_specs.luau --dom World.spec
  PlacementLint.spec WorldLimits.spec Secrets.spec EmberMark.spec IceSpawn.spec`: 87 passed, 0 failed,
  1 skipped.
- **Studio**, after the rbxm patch and `World.ensure({ strict = true })`:
  - LintFails 0;
  - ConnectLint 0;
  - CoplanarLint 0;
  - SpatialAudit landmark floating 0 and sunk 0;
  - Missing_amber 0 (all 19 secret anchors).
- **Play, with jumping disabled** (JumpHeight 0):
  - The character climbed from the path-side foot over flights 1-4, along the plank walk and onto the deck,
    and stopped at the seal inside the mouth.
  - No frame rose more than 0.47 studs.
  - The head's top is at 33.3 and the lintel's underside at 39.5, so the mouth is 2.2 avatars high.
  - `character_navigation`'s pathfinder found no route to some treads of flights 3 and 4 and once
    stopped under a landing. `Humanoid:MoveTo` legs walked the same treads.

## Reviews and images

Visual-review subagent (opus, effort high), fixed cameras, images in
`C:/Noctivane/Sandbox/thaw-a-pet/amber-quarry/` (not in the repo).

- Hill: before/ about 3, iter1/ about 4, iter2/ about 5, iter3/ about 5.5 (owner_high, path_eye, cut_face,
  top_adit, crane_clump, back_high).
- Adit, with an R15 scale dummy (5.2 studs) on the summit walk: adit_before/ 2-4, adit_after/ 7,
  adit_final/ 8 (owner_adit, landing_eye, top_adit, summit_overview; back_high from round 1).
- Open items: `design/DECISIONS.md` "spec revision 146", "Open".
