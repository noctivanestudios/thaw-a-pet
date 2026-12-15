# Studio visual check: Forge lava fall round 3 (2026-12-09)

Scope: the Forge lava fall in its basalt crag after round 3 (commit 5043af7, merged in 29bcf3e), plus
the nook, the way in, the amber icicle roots and the warm loose rock. Visual only; no source edits.

## Setup

- Studio `c5468cd4-7a94-48b8-8eae-8b3193ee5b0e`, Edit, Team Create; worktree `integration-10` at 29bcf3e,
  Rojo on 34880.
- Synced `ServerStorage.WorldBuilders.World`: `BUILD_VERSION = 42`.
- `tools/studio/rebuild-edit-world.luau` run; the MCP reply was lost (target not reachable), then
  `Workspace.World` read `BuildComplete=true`, `BuildVersion=42`, signature `v42;...forge=c56b3308:2295...`.
  `ReplicatedStorage.Shared` and `ServerStorage.WorldBuilders` each present once (the script restored them).
- Every camera was checked for overlap (`GetPartBoundsInRadius` 0.6, terrain voxel): all 8 in open air,
  no camera moved.
- `sec.lavaFall:eye25` = (91,5,-2283.8) -> (91,7,-2308.8); `sec.lavaFall:far60` = (91,5,-2248.8) -> (91,7,-2308.8)
  (computed with the `secret-views.luau` formula).
- Lighting: ClockTime 14.5. Lights near the fall: `LavaCrag.PoolCore` PointLight (b 2.4, r 18) and
  `LavaFall.EmberA.FireLight` (b 3.4, r 14).

## Key question: does it read as LAVA?

- **25 studs: yes.** An orange stream with a pale-yellow hot core comes out of a dark basalt crag and spreads
  into a pool on the ground, with dark crust plates on it. It is no longer a cabinet or a stepped block.
  Weak points: flat Neon with no surface variation; the crust plates read as loose black tiles at random
  angles, and some stand proud of the flow or float in front of it; the bright yellow top bar looks like a
  separate block.
- **60 studs: mostly yes, but weaker.** It still reads as something hot and molten in a rock crag, but it
  shrinks to a narrow orange triangle with black specks, which can read as a campfire or bonfire rather
  than a lava fall. The stream does not visibly start from a source at the top.

## Verdicts

| View | Camera | Verdict | Notes |
|---|---|---|---|
| eye25 | `sec.lavaFall:eye25` | MINOR | Reads as lava (see above). Crust tiles look scattered, flat Neon. |
| far60 | `sec.lavaFall:far60` | MINOR | Hot and molten, but the triangle and specks look like a campfire; no visible source. |
| front | (91,7,-2290) -> (91,4,-2312) | MINOR | Same read as eye25. Tilted crust plates sit outside the flow edge; the yellow core stripe is a straight bar. |
| oblique | (99,6,-2296) -> (91,4,-2309) | MINOR | The flow is one flat tilted slab; the yellow top bar and left stripe are separate thin slabs; several crust plates hover off the surface. The pool reads well. |
| nook inside | (94,4.5,-2311) -> (90,1.5,-2316) | MINOR | Anvil with hammer and kettle over a small yellow ember are readable, but the inside is still dim blue-grey. The fire light barely shows. |
| way in | (106,5.5,-2312.4) -> (90,3,-2312.4) | MINOR | A dark slot in the crag with thin orange seams reads as a passage. The pool corner pokes past the crag wall as an orange triangle on the ground (left). |
| east icicles | (95,12,-2090) -> (120,28,-2077) | MINOR | Amber band visible on every root (yes). It reads as a matte tan cap, like a cork, not warm melt. The left four hang in an almost even row. |
| warm loose rock | (-24,6,-2077) -> (-32.8,4.5,-2085.2) | OK | `Grove1.rock1` (LavaRock): three tilted grey chunks, no snow. Reads as a rock, no longer an ice slab on a cube. No visible warmth. From this camera it lines up with the frozen tree trunk behind it. |

No FAIL. The round 3 goal (read as lava, not a cabinet) is met at 25 studs and partly met at 60 studs.

## Suggested follow-ups (not done here)

1. Seat the crust plates flush on the flow surface (no hovering, no edge overhang). Use fewer, larger plates
   that follow the slope.
2. At 60 studs: widen the stream's top or show a glowing source or lip at the top, so the silhouette reads
   as a fall, not a campfire.
3. Merge the yellow top bar into the flow.
4. Nook: increase the fire light's brightness or lighten the linings more.
5. Hide the pool corner behind the crag at the way in.
6. Icicle band: use a warmer, more saturated amber (or a faint glow) so it does not read as a tan cap.

## Images

Session `tool-results` directory: `C:/Users/User/.claude/projects/C--Noctivane/b392d24d-9cd7-4eea-a49d-6eb8307edf7d/tool-results/`

- eye25: `mcp-plugin_roblox-agent-kit_roblox-studio-blob-1796834164816-rjs3ux.jpg` (best image for the owner)
- far60: `mcp-plugin_roblox-agent-kit_roblox-studio-blob-1796834169784-449ze0.jpg`
- front: `mcp-plugin_roblox-agent-kit_roblox-studio-blob-1796834175416-zd6brb.jpg`
- oblique: `mcp-plugin_roblox-agent-kit_roblox-studio-blob-1796834179265-qsifk7.jpg`
- nook: `mcp-plugin_roblox-agent-kit_roblox-studio-blob-1796834184364-yn4ry0.jpg`
- way in: `mcp-plugin_roblox-agent-kit_roblox-studio-blob-1796834193081-of9ob4.jpg`
- east icicles: `mcp-plugin_roblox-agent-kit_roblox-studio-blob-1796834196548-55vmb0.jpg`
- warm rock: `mcp-plugin_roblox-agent-kit_roblox-studio-blob-1796834201014-mj6taw.jpg`

The place was not saved or published. The Edit world was rebuilt to build 42.
