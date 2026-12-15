# Studio visual check: crater ejecta, lava fall round 4, small ponds removed (2026-12-09)

Scope: the Radiant Scar crater's butterfly ejecta (build 48), the Forge lava fall round 4 (build 47) and
the removal of small decor ponds outside the hub (build 46). This was a visual check only. No source was
edited, and the place was not saved or published.

## Setup

- Studio `c5468cd4-7a94-48b8-8eae-8b3193ee5b0e`: Edit mode, Team Create, no Play session running. Worktree
  `integration-10` at 30c360c, Rojo on 34880.
- Synced `ServerStorage.WorldBuilders.World`: `BUILD_VERSION = 48`. Before the rebuild, the place's world
  was still at v42.
- Ran `tools/studio/rebuild-edit-world.luau`. The MCP reply was lost ("target not reachable"). After it,
  `Workspace.World` read `BuildComplete=true`, `LintFails=0` and signature `v48;...`. `ReplicatedStorage.Shared` is present once (restored).
- **LintFails = 0. Ball/Cylinder parts in Workspace.World: 0 / 0.**
- Lighting: ClockTime 14.5.

## 1. Radiant Scar crater

The crater centre is about (-30, 0, -3686). There are 335 ejecta cells (`Ground.Ejecta`, Snow material,
top at 0.03). Every cell is rotated, the smallest is 3 studs wide, and they span x -105..49, z -3761..-3601.
They use 6 tones: ffd36c, ffe6a2, f2b64a, fff0c8, plus 64 darker cells in e9a033 and c98a2e. The zone's
`Ground.Patches` use the same ffd36c / ffe6a2.

- **Flicker:** an oriented-rectangle overlap test found 0 coplanar overlaps between ejecta cells and the
  ground patches (radius 140), and 0 between ejecta cells of different colours. No z-fighting is possible.
- **Thin lines:** none. The smallest cell is 3 studs; no streaks or worms are visible.
- **Tail:** none. The near-side furrow seen in the owner's `19.jpg` is gone.
- **Hidden Shrine:** gone. The only shrine in the world is the Heartwood `KeeperShrine` at (50, 0, -3985),
  which is a separate area.
- **Lantern 4** (`sec.lanternPath#4`, `Dressing.StoneLantern`, (21.6, 0, -3632.5)): it stands on open snow
  beside the entry path, about 74 studs from the crater centre and outside the crater footprint (r 56).
  Its placement is sensible.
- **Pit, pool, beam:** unchanged (Pit Neon ffa22e, Pool Neon ffe15a, StarCore, and the beam with its
  floating rocks).

| View | Camera | Verdict | Defect / location / severity |
|---|---|---|---|
| crater_top | (-1.9,145.2,-3647.9) -> (-30.4,0,-3686) | MINOR | The two broad lobes left and right of the crater, with gaps along the beam axis, read roughly as butterfly ejecta. The lobes are wide blocky fields with ragged edges rather than tapered wings (low). Gold reads mustard/khaki, the same as the zone patches and not orange (OK). |
| high 3/4 (owner `19.jpg` angle) | (5,62,-3630) -> (-30,0,-3690) | MINOR | From this angle the ejecta wraps the near and far sides too, so it reads as a square apron round the pit rather than wings (low-medium). The darker e9a033/c98a2e cells read as brown dirt spots in the left lobe (low). |
| wing_low (ClearEye moved) | (40.9,20.7,-3708.1) -> (1.3,0,-3704.8) | MINOR | Up close the cells form a 5-tone checker quilt. With the Snow texture the yellow looks dull and dirty khaki rather than a glowing "infection" yellow (low). |
| entry_eye | (73.4,6,-3629) -> (-28,2,-3682.8) | MINOR | At player eye level the flat ejecta (0.03 high) is only a thin yellow band. The crater reads by its beam and rocks, not by the wings (low). ClearEye reported "blocked", but only the crater's own `StarCore.ShellA` at the target was in the way; the eye itself is clear. |

## 2. Forge lava fall, round 4

`LavaFall` pivot (91, 0, -2314.8), facing +Z. `sec.lavaFall:eye25` = (91,5,-2283.8) -> (91,7,-2308.8) and
`:far60` = (91,5,-2248.8) -> (91,7,-2308.8). All 7 cameras are in open air (`GetPartBoundsInRadius` 0.6 = 0).
Lights: `LavaCrag.Source` PointLight (b 2.2, r 9), `LavaCrag.PoolCore` (b 2.4, r 18) and
`LavaFall.EmberA.FireLight` (b 5, r 15).

| View | Camera | Verdict | Defect / location / severity |
|---|---|---|---|
| eye25 | `sec.lavaFall:eye25` | MINOR | Reads as a lava fall: a glowing source at the top, a yellow stream down the crag's slot, and an orange-red fan with seated crust. The black crust squares on the vertical stream read as holes or stickers (low). |
| far60 | `sec.lavaFall:far60` | OK | Now reads as a fall from a source to a pool, no longer a campfire (R3 issue fixed). The stream is still narrow at this distance. |
| front | (91,7,-2290) -> (91,4,-2312) | MINOR | The source is a pale square cap at the top of the stream and still reads as a separate block (low). Crust squares on the stream face (low). |
| oblique | (99,6,-2296) -> (91,4,-2309) | OK | The stream segments follow the crag. The crust plates sit on the pool (no hovering seen) and the pool spreads naturally. |
| nook inside | (94,4.5,-2311) -> (90,1.5,-2316) | MINOR | Still dim blue-grey. The anvil, hammer and kettle are readable, but the ember is hidden under the kettle from this camera and FireLight (b 5) barely lights the walls in Edit (medium: the round-4 "lit nook" does not show). |
| way in | (106,5.5,-2312.4) -> (90,3,-2312.4) | OK | A dark slot passage with orange seams and the kettle visible inside. The pool corner no longer pokes past the crag (R3 issue fixed). |
| east icicles | (95,12,-2090) -> (120,28,-2077) | MINOR | The caps are now orange (`EIcicleRoot` d9610c, `EIcicleMelt` ffaa3c, SmoothPlastic, 6 each) but render as matte peach/salmon blocks: warmer than R3's tan, yet still caps rather than glazed amber melt (low). Spacing is organic: an uneven clump of 4 plus a separate pair (OK). |

## 3. Small ponds removed

Count of models with PropKind containing "pond" in Workspace.World (the kinds present are `FrozenPond` and
`LavaPool`):

| Area | Ponds |
|---|---|
| Birch, Amber, Coral, Pine, Forge, Grotto, Polar, Scar (sanctum) | 0 each |
| Hub | 0 (no pond PropKind) |
| Heartwood | **2** (`Heartwood.Dressing.Pocket1.Pond` (106,0,-4208), `Pocket2.Pond` (-114,0,-4217)) |

- **Open item (MINOR):** two Heartwood ponds remain. They are outside the hub, and the owner order says
  "except the hub". `design/DECISIONS.md` (build 46) kept the Heartwood on purpose as "another agent's
  area". The offline count was 1, but Studio's Random lays out 2. The owner should decide whether they stay.
- **Freed spots:** `Dressing/PondSpots` exists in 8 biomes with 13 spots in total (birch 0, amber 2, coral 2,
  pine 2, forge 1, grotto 1, polar 2, sanctum 2 plus 1 pocket spot).

| View | Camera | Verdict | Notes |
|---|---|---|---|
| Polar Spot1 (IceShard, 2 Drift) | (52,18,-3355) -> (72,1,-3379) | OK | The spot has an ice shard on a snow base and drift steps beside the snow mound and firs. It does not look bare. |
| Coral Spot1 (Palm, 2 Starfish) | (-66,16,-1480) -> (-88,1,-1500) | MINOR | A single thin palm and two starfish on a wide patch of open snow. It is sparse and reads a bit empty (low). |

The first polar camera (90,12,-3360) sat behind a fir canopy, so the view was retaken from the other side.

## Images

Session `tool-results` directory: `C:/Users/User/.claude/projects/C--Noctivane/b392d24d-9cd7-4eea-a49d-6eb8307edf7d/tool-results/`

- crater_top: `mcp-plugin_roblox-agent-kit_roblox-studio-blob-1796837279326-wwymhb.jpg` (best crater image for the owner)
- crater high 3/4: `mcp-plugin_roblox-agent-kit_roblox-studio-blob-1796837322341-u9hscx.jpg`
- wing_low: `mcp-plugin_roblox-agent-kit_roblox-studio-blob-1796837331993-vtza22.jpg`
- entry_eye: `mcp-plugin_roblox-agent-kit_roblox-studio-blob-1796837343256-v20waz.jpg`
- lava eye25: `mcp-plugin_roblox-agent-kit_roblox-studio-blob-1796837355339-kqwke7.jpg` (best lava image for the owner)
- lava far60: `mcp-plugin_roblox-agent-kit_roblox-studio-blob-1796837361704-m7kzw9.jpg`
- lava front: `mcp-plugin_roblox-agent-kit_roblox-studio-blob-1796837365921-tvp21s.jpg`
- lava oblique: `mcp-plugin_roblox-agent-kit_roblox-studio-blob-1796837366923-pv6sr3.jpg`
- lava nook: `mcp-plugin_roblox-agent-kit_roblox-studio-blob-1796837370870-3jbp9j.jpg`
- lava way in: `mcp-plugin_roblox-agent-kit_roblox-studio-blob-1796837371971-nd1a2j.jpg`
- east icicles: `mcp-plugin_roblox-agent-kit_roblox-studio-blob-1796837392504-qrm0oe.jpg`
- polar Spot1: `mcp-plugin_roblox-agent-kit_roblox-studio-blob-1796837415638-l5an91.jpg`
- coral Spot1: `mcp-plugin_roblox-agent-kit_roblox-studio-blob-1796837419787-rmvzcq.jpg`

## Suggested follow-ups (not done here)

1. Crater: taper the lobes into wing shapes with a clear gap fore and aft of the pit, so the 3/4 view does
   not read as an apron. Drop or lighten the two darker tones (e9a033, c98a2e). Consider a faint raised
   edge or a brighter tone so the wings read at eye level.
2. Lava: seat the crust only on the pool and fan, not on the vertical stream. Blend the source cap into the
   stream. Make the nook visibly lit (move the ember out from under the kettle, or add a light the camera
   can see).
3. Icicles: use a glossier or Neon-tinted amber melt band instead of a matte block cap.
4. Ponds: get an owner decision on the 2 Heartwood ponds. Dress Coral Spot1 more densely.
