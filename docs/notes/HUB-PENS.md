# Hub pens: two columns of 6 and a south row of 4 (spec rev 142)

Owner 2026-12-08 (`design/owner-input/2026-12-08-pen-overlap.md`, screenshot
`design/owner-input/img/2026-12-08-pen-overlap.png`): "тут таке. Воно не симетрично виглядає. Боковий пен
трохи налазить на вільний простір центрального" (it doesn't look symmetric; the side pen slightly overlaps
the free space of the central one). The screenshot looks east over pen 10 (green awning), pen 9 on the left
and pen 16 on the right.

Branch `fix/hub-pens` from `integration-9` (b9338ef), offline, no Studio.

## Root cause

Rev 112 put the six new pens in one south row at x -130 .. 130, 52 studs apart. Six 38-stud pens need 298
studs, so the row reached x ±151.65 with its lanterns, past the column pens' fronts (x ±140): pens 11 and 16
stood in the column walks' line, and their aprons (the walk in front of a pen) covered pen 5's and pen 10's
plates and aprons. Players16.spec only checked kerb-to-kerb gaps (12 studs), which held: the pens never
touched, but one pen's frontage ran into the next one's.

Measured with `lune run tools/sim/hub_pens_probe.luau` (plate = kerb, fences, lanterns, flag: everything of
the pen on the ground, 43.3 x 39.15 studs; apron = 30 studs in front of the floor, as wide as the plate;
side = free distance along the row to the nearest other pen's plate or apron beside the pen, negative =
reaching over it):

| Pens | Before (rev 112) | After (rev 142) |
|---|---|---|
| 1-4, 6-9 (columns) | 8.70 both sides (kerbs 12) | 8.70 both sides |
| 5, 10 (column ends) | north 8.70; south: pen 11/16's apron over the plate, 13.80 x 18.65 studs, and over the apron, 30 x 18.65 | 8.70 both sides |
| 11, 16 | south row ends at x ±130: 8.70 to pen 12/15; the other side over pen 5/10's plate and apron (plate reaching 11.65 past the column front) | columns' sixth pens at x ±158, z 156: 8.70 to pen 5/10, open towards the south wall |
| 12-15 (south row) | 8.70 both sides | 8.70 inside the row; the end pens 12 and 15 10.35 to the column walks (12 studs of snow kerb to walk, as kerb to kerb) |
| Overlaps (plate or apron x plate or apron) | 4 | 0 |

## The fix

- `HubLayout`: `BASE_Z` gains 156 (the sixth row), `SOUTH_X` is `-78, -26, 26, 78`. Index map: 1-5 west
  column, 6-10 east column (rev 7, unchanged), 11 west sixth, 12-15 south row west to east, 16 east sixth,
  so 11-16 still run west to east and keep their awning colours. Pens 1-10, the lobby box, the walls and the
  bounds do not move.
- `HubLayout.plate(i)` / `HubLayout.apron(i)` (world rects) and the constants behind them
  (`LANTERN_X/Z`, `FLAG_X/Z`, `PLATE_*`, `APRON`); `world/Hub` builds the lanterns and the flag from them.
- `world/Hub`: the column walks run from 8 studs north of pen 1 to 8 studs south of pens 11 and 16
  (z -131 .. 183, was -131 .. 131); the dressing's `blocked` and the furniture's `nearStructure` cover the
  pen columns down to the south wall's feet.
- Claim order: pens 1-10 first (155-308 studs), then 13, 14 (308), 12, 15 (317), 11, 16 (355; rev 112's
  farthest was 333).
- World build version 19 (other Integration 9 branches bump it too; renumber on merge).

## Checks (offline)

- `tests/HubPens.spec` (pure): one plate and apron size for every pen; pad, sign, spawn and pedestals in the
  same pen-local places; one gap between row neighbours and the same on both sides of a middle pen; a row's
  end keeps at least that gap free on its open side; no plate or apron over another pen's; mirrored about
  x = 0; everything inside the lobby box. It fails on the rev 112 layout (end-pen clearance and 4 overlaps).
- `tests/World.spec` "rev 142: every built pen lies inside its HubLayout plate, all pens one footprint".
- `tests/Players16.spec`: 11 and 16 are 52 studs on from pens 5 and 10 and face the same way; the farthest
  pen at most 355 studs from the gate.

## Studio checklist (coordinator)

Sync with Rojo, let `World.ensure` rebuild (build version 19), then check
`Workspace.World.Hub:GetAttribute("LintFails") == 0`. Take each view with
`workspace.CurrentCamera.CFrame = CFrame.lookAt(eye, target)` (Scriptable camera) and judge the set in an
opus/high visual-review subagent. A before set from main or Integration 9 from the same cameras helps.

| # | View | Eye | Target |
|---|---|---|---|
| P1 | owner's view, elevated over the east column (pens 9, 10, 16) | (92, 52, 110) | (152, 0, 110) |
| P2 | its mirror over the west column (pens 4, 5, 11) | (-92, 52, 110) | (-152, 0, 110) |
| P3 | south row and both corners, elevated | (0, 80, 50) | (0, 0, 150) |
| P4 | south-east corner from the promenade (pen 15, column walk, pen 16) | (60, 12, 100) | (130, 3, 165) |
| P5 | south-west corner from the promenade (pen 12, column walk, pen 11) | (-60, 12, 100) | (-130, 3, 165) |
| P6 | down the east column walk to its south end | (128, 8, 20) | (128, 3, 190) |
| P7 | behind pen 16 (flags, south wall, edge trees); negate x for pen 11 | (150, 30, 194) | (150, 0, 130) |

Player eye at each pen (16 views): run in the command bar, one pen at a time, and capture after each:

```lua
local HubLayout = require(game.ReplicatedStorage.Shared.HubLayout)
local i = 16 -- 1..16
local L = HubLayout.base(i)
local eye = L.cframe * CFrame.new(0, 6, -HubLayout.BASE_DEPTH / 2 - 14) -- 14 studs in front of the floor
workspace.CurrentCamera.CameraType = Enum.CameraType.Scriptable
workspace.CurrentCamera.CFrame = CFrame.lookAt(eye.Position, L.cframe.Position + Vector3.new(0, 3, 0))
```

Look for:

- the same snow strip on both sides of every pen (12 studs kerb to kerb); no pen's floor, kerb or lantern
  in front of another pen; the south row's ends 12 studs of snow from the column walks
- pens 11 and 16 read as the sixth pen of their column (same facing, same gap as pens 4-5), their walk
  continuous to 8 studs past them and joined to the promenade
- each pen identical from its own front: lanterns on both front corners, nameplate front left, pad front
  right, flag behind the back right corner
- decor near the new places (the SW and SE corners, the south wall's edge trees): nothing clipping a flag,
  lantern, fence or kerb; no row-like decor; the offline build uses another Random, so the Studio decor here
  is unseen
- `SA.report(workspace.World.Hub, { cell = 40 })` (world/SpatialAudit): floating = 0, sunk = 0
- in Play: a joiner given pen 11 or 16 (QA teleport or the 15th/16th claim) spawns at the pen's front on
  the column walk, facing the gate; the Home trail reaches it; YOUR PEN and the nameplate show
