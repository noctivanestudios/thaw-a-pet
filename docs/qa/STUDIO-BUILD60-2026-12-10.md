# Studio visual check: build 60 (Heartwood buttresses, Scar spread round 4, hub seams, Forge/Coral polish), 2026-12-10

## Setup

- Studio `801bee2d…` (Edit, Team Create). Worktree `integration-10` at bd942db, Rojo 34880.
- Rojo sync: `ServerStorage.WorldBuilders.World` reports `BUILD_VERSION = 60` (22960 bytes, same as disk).
- Ran `tools/studio/rebuild-edit-world.luau`. The MCP reply was lost ("target not reachable"). After it,
  `Workspace.World` showed BuildVersion 60, BuildComplete true, Signature v60 and one `ReplicatedStorage.Shared`.
- **LintFails = 0. Ball/Cylinder parts in Workspace.World: 0 / 0.**
- One Play session, started and stopped by this check (the owner was not in Play). Setup: QA `unlockAll`,
  `set(areas = {inner = now})`, QA `teleport`, the camera held by a RenderStep binding, HUD hidden.
- Nothing was saved or published, and no source was edited.
- Owner references viewed: `coord/owner-crater/30.png`, `31.png`, `32-scar-edges.png`, `35-hub-path-seams.png`.

Images are in `C:/Users/User/.claude/projects/C--Noctivane/b392d24d-9cd7-4eea-a49d-6eb8307edf7d/tool-results/`
under the names `mcp-plugin_roblox-agent-kit_roblox-studio-blob-<id>.jpg`. The tables give only `<id>`.
"P" = Play (gold air), "E" = Edit.

## A. Heartwood

| id | view | verdict | defect / location / severity | image |
|---|---|---|---|---|
| A1 | Buttress fins at eye level: P (−125,6,−4075)→trunk; P/E `buttress_side`; E `buttress_eye`; E `bay_view` | MINOR | They read as massive fins growing out of the trunk, with one smooth concave slope, gold veins and no planks, stacked slabs or stair steps (owner 30/31 is beaten). Left: the faces are flat and untextured, with vertical panel joints and a dark plinth strip along the foot, so close up they read a bit like tent or wall panels. The thin wedge tip reads like a ski-ramp lip (low). | P 1796854528383-yz5nff, P 1796854494015-lu7acb, E 1796854302340-6f53up, E 1796854306925-k37rv0, E 1796854311523-lcuqrd |
| A2 | Heartwood from above, P (−160,120,−3930) and E | MINOR | The field roots read as winding bevelled logs out to the walls. The fins shrink to knife-thin strips from above, so the root mass does not read from height (low). | P 1796854539932-eqi3ha, E 1796854318839-aaxm3n, E 1796854323906-38808m |
| A3 | Field roots, E `runner_eye` | OK | Half-buried bevelled logs with darker shoulders; no plank look. | 1796854329806-sv2prl |
| A4 | Wall roots, E `wallroot_eye` (WallRoot1) | MINOR | A straight Y-shaped beam leaning on the wall over a box-shaped base log. It climbs but does not drape, and still reads like a post or plank (low-medium). | 1796854330922-0avpkn |
| A5 | **Fin top edge walk** (Buttress3, P) | **FAIL** | `Humanoid:MoveTo` from the ground at (−124,4,−4109) along the fin: (−94,14.4) → (−76,27.0) → (−47.7,**58.0**,−4095.7), **0 jumps**, floor SmoothPlastic. `MaxSlopeAngle` is 89, and the 4-8-stud fin tops are walkable wedges. A player can walk up every segment to the trunk at 58 studs. This breaks "nothing in the zone is a ramp". High. | 1796854585745-l2wkuo |
| A6 | Root dips, P | OK | SurfaceRoot1 (36,−3940)→(78,−3965): reached, rise 4.8, 0 jumps. SurfaceRoot2 (−108,−4045)→(−108,−4000): reached, rise 7.3, 0 jumps (the walk goes over the log on its bevels). SurfaceRoot3 dip (−130,−4120)→(−130,−4170): rise 0.18, 0 jumps. | — |
| A7 | Shrine bay, P | OK | Hidden: raycasts to `KeeperShrine` from the court, court east, court west and gate eyes are blocked by Trunk1, Buttress1.Body3 and RootBow1. `character_navigation` from (105,−4150) reached (57.7,3.45,−4115.5) through the curtain gap. `KeeperShrine.Bell` present; E `shrine_close` shows the bell, candles and lantern. | P 1796854652911-x9v4rh, E 1796854315707-jfo8vt |
| A8 | Bracket fungus, E `shelf_close` | MINOR | 7/7 shelves touch their fin (box test, 0.3 margin). They still read as stacked trays or bricks more than fungus (low). | 1796854356521-5ob9tm |
| A9 | Court, P (−14,7,−3935)→trunk foot | MINOR | The cracks read as glowing cracks (one cluster seen from the gate side). The trunk foot is still near-white yellow in Play (low-medium, unchanged from A8 of build 54). From above, the court is a plain dark cobble rectangle that reads as a slab (low). | P 1796854546950-uhp0s7, P 1796854539932-eqi3ha |
| A10 | Fallen leaf at the bay mouth (Grove5 FallenLeaf) | MINOR | At eye level, the flat gold rims and midrib read as stacked gold planks in the foreground of `bay_view` and `buttress_side` (low). | 1796854311523-lcuqrd |
| A11 | Grove tree foot (Grove3.Foot, 16.8×4.8×16.8 box) | MINOR | The square box under the grove tree reads as a crate or plinth (low). | 1796854528383-yz5nff |

Camera note: E `court` looks up at the crown; it does not show the court floor (A9 used its own eye). In Play, a
field ice block spawned on the `buttress_eye` eye (camera inside the ice); this is a spawn, not a world defect.

## B. Radiant Scar

ClearEye (`crater-views` list): all six views `kept`, including `entry_eye`, `path_wing` and `wing_low`.

| id | view | verdict | defect / location / severity | image |
|---|---|---|---|---|
| B1 | `zone_polar`, P and E | OK | Compared with owner 32, the gold now reaches both side walls and fills the outer band; patches reach the corners on both sides of the path. | P 1796854674127-l8jcos, E 1796854372537-c471gu |
| B2 | `crater_top`, E | OK | The wings are a darker amber than the clear yellow spread and stand out from above. | 1796854373788-vm2fpl |
| B3 | Wall stains (Stain2 at (−120,2,−3752)), E | MINOR | A small stepped yellow pyramid stuck flat on the wall. It reads as a sticker or sign more than gold climbing the wall; only 4 in the zone (low). | 1796854386619-338qxi |
| B4 | `entry_eye`, E | OK | The crater and beam are in clear view at eye level. | 1796854390854-u522g1 |
| B5 | `path_wing`, E | OK | The wing and crater read; a tree trunk sits in the left third but does not block. | 1796854392054-93fjbb |
| B6 | `wing_low`, E | MINOR | An ice-encased fir fills about 20 % of the right-centre foreground and covers part of the wing (low, camera). | 1796854393088-vzyogt |

## C. Hub

| id | view | verdict | defect / location / severity | image |
|---|---|---|---|---|
| C1 | Owner seam view, eye (38,14,56) looking west, E and P; low E (30,6,50) | OK | No seam lines and no texture shifts on the cobble walks, plaza or kerbs (owner 35 is fixed). A short thin dark line on the snow patch left of the bench (low, snow, not paving). | P 1796854683562-8y10rt, E 1796854398004-q6d2h7, E 1796854402355-jpiadg |
| C2 | Court corner (5,7,−62)→(−26,0,−92), E | MINOR | The court cobble and kerb are clean. The **CoreCrater Glacier floor** (`Floor` + `FloorCorner` wedges) shows texture shifts at its joints: diagonal and straight lines where the ice pattern jumps (low-medium; not in SurfaceLint's scope). The Wishing Well stands at the court corner (−28.9,0,−89.6). | 1796854416137-138neq |
| C3 | Gate sill (10,5,−152)→(0,0,−170), E | OK | A darker sill strip edge to edge under the gate; it reads as a step, with no overlap. | 1796854417504-oscy9i |
| C4 | Plaza edge (44,6,50)→(30,0,30), E | OK | The cobble edge meets the grass cleanly. | 1796854418537-8x99np |

## D. Forge and Coral

| id | view | verdict | defect / location / severity | image |
|---|---|---|---|---|
| D1 | East icicles, E (95,12,−2090) and close (110,25,−2092) | MINOR | The drips now taper in steps, but they are still flat matte orange stripes on the icicle face; the glaze does not show. They read as tape more than melt (low). 371 drip/glaze parts in the Forge. | 1796854436635-txxczc, close 1796854447452-xpk2lu |
| D2 | Old lava fall spot, E (91,9,−2280)→(91,2,−2312) | OK | A clean, open clearing; no crag, pool or nook left. | 1796854437768-cqjbzb |
| D3 | Coral landmark, E (−20,8,−1340)→(−30,5,−1372) | MINOR | The red staghorn corals with forks read as coral. Close up, the landmark coral's big trunk is a plain red post (low). | 1796854458784-9d5712 |

## Totals

OK 11, MINOR 12, FAIL 1.

Console (Play): no game errors; only the known `rbxassetid://203785492 … Asset type does not match` ×3.

## Defects

1. FAIL A5: the buttress fins are walkable ramps. A player walks up Buttress3's top edge to 58 studs with no jump.
2. MINOR A9: the trunk foot is still blown out near-white in Play; the court is a plain dark slab from above.
3. MINOR C2: the hub CoreCrater ice floor shows texture shifts at its joints.
4. MINOR A4: the wall roots are straight Y beams that read like posts; no draping.
5. MINOR A1 / A2: fin faces are flat panels with joints and a dark plinth; the fins are knife-thin from above.
6. MINOR A8 / A10 / A11: bracket fungus reads as trays; the fallen leaf reads as gold planks; the grove tree foot is a crate.
7. MINOR D1: the icicle drips are still flat orange stripes.
8. MINOR B3: the wall stains are small stepped stickers.
9. MINOR B6 / D3: `wing_low` partly blocked by an iced fir; the coral landmark trunk reads as a post up close.

## Best images for the owner

- Buttress roots at eye level (Play): `…-1796854528383-yz5nff.jpg`
- Heartwood from above (Play): `…-1796854539932-eqi3ha.jpg`
- Hub seam view (Play): `…-1796854683562-8y10rt.jpg`
