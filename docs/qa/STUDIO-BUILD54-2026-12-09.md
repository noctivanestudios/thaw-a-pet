# Studio visual check: build 54 (Heartwood round 3, Scar spread, Forge round 5), 2026-12-09

## Setup

- Studio `801bee2d…` (Edit, Team Create). Worktree `integration-10` at 723bcba, Rojo 34880.
- Rojo sync: the synced `ServerStorage.WorldBuilders.World` reports `BUILD_VERSION = 54`. All 24 world modules
  are present and `World.luau` matches the file on disk byte for byte (20914).
- Ran `tools/studio/rebuild-edit-world.luau`. The MCP reply was lost ("target not reachable"). After it,
  `Workspace.World` showed BuildVersion 54, BuildComplete true and one `ReplicatedStorage.Shared`.
- **LintFails = 0. Ball/Cylinder parts in Workspace.World: 0 / 0.**
- The Studio window was minimized twice, which gave blank captures. It was restored, the second time
  without taking focus.
- Two Play sessions were started and stopped by this check. The owner was not seen in Studio. Setup in
  Play: QA `unlockAll`, `set(areas = {inner = now})` for the Heartwood, QA `teleport`, the camera held by a
  RenderStep binding, and the HUD hidden.
- Nothing was saved or published, and no source was edited.
- **Head moved during the check.** Commit db87894 ("switch off the far gold Highlight", owner rejected
  the flat cut-out) landed at 22:01, after the first Play started. Play 1 ran build 54 with the Highlight
  on. Play 2 ran with the Highlight off (Rojo had synced `FAR_GLOW_ON = false`).

Images are in `C:/Users/User/.claude/projects/C--Noctivane/b392d24d-9cd7-4eea-a49d-6eb8307edf7d/tool-results/`
under the names `mcp-plugin_roblox-agent-kit_roblox-studio-blob-<id>.jpg`. The tables below give only `<id>`.

## A. Heartwood

| id | view | verdict | defect / location / severity | image |
|---|---|---|---|---|
| A1 | Polar far end (100,7,−2986), Play 1 (Highlight on) | MINOR | The tree reads gold and the fog does not cover it. But it is a flat, solid gold cut-out with no shading, and the beam crosses it. The owner has already rejected this look (db87894). | 1796846466353-apr7co |
| A2 | Same view, Play 2 (after db87894, Highlight off) | **FAIL** | The tree is an almost invisible blue ghost; only the beam reads. Right after loading, one frame showed it as a black silhouette (transient). The far view has no working approach now. High. | 1796846816839-bg2mq2 (black frame: 1796846803974-8ns0jo) |
| A3 | Scar entry, Play (gold air D 0.30 / O 0.60 / #F7D27C) | OK | The whole tree is gold, the crown has volume, and the light shafts and beam read. | 1796846483771-x9xeo1 |
| A4 | Massive roots at eye level, Play (−115,6,−4005) | OK | Wide, low, stepped tiers flow out of the trunk. They read as massive roots, not sticks. In Edit (95,6,−4000) they read more like flat stacked slabs (low). | 1796846532302-5puz54, Edit 1796846393059-29vnlr |
| A5 | Roots from above, Play (−110,80,−3970) | MINOR | The big roots and saddles are massive. The secondary surface runners out towards the walls still read as thin brown strips from above (low). | 1796846537219-taiucl, Edit 1796846398923-4x4k7c |
| A6 | Saddle crossing (SurfaceRoot2.Saddle5, top 0.86) | OK | The character walked (−82,−3975)→(−54.8,−3974.9) with 0 jumps. The root part rose 0.86 over the saddle. | 1796846514268-0l06zh |
| A7 | Keeper shrine, Play approach (20,14,−3955) | OK | It faces the court and gate (front −0.92, 0.39), sits between roots and has stepping stones. The bell is present (`KeeperShrine.Bell`) and the lantern is lit. 0 parts intrude into its box. | 1796846544153-ve5ztw |
| A8 | Court, Play (−20,6,−3946) | MINOR | Not gloomy: dappled shade with warm light. The trunk foot is blown out to near-white yellow (low). A flat neon-yellow square on the cobble court reads as a decal (low). A thin seam line crosses the cobble (low). | 1796846519989-cj2bz6 |
| A9 | Gold ground vs ice blocks | OK | The ice blocks read clearly as blue translucent cubes on the gold ground (A6, A7, A5). | 1796846537219-taiucl |
| A10 | Crown from below, Play (60,6,−4000) | OK | It has volume: layered, tilted gold blocks with depth, not flat plates (owner 28 is fixed). It is a bit jumbled (low). In Edit it is blue under the cold air. | 1796846526668-gs516l, Edit 1796846380105-t8d43d |
| A11 | camera root_top (Edit) | MINOR | The trunk and root wall fill the left ~45% of the frame (the camera, not the world; the same as R2 E05). | 1796846362437-3dnr72 |
| A12 | camera shrine_close (Edit) | OK | The shrine faces the camera. Bell, candles, lantern and moss are visible, and the base is grounded. | 1796846366425-luuv7t |
| A13 | camera leaf_close (Edit) | OK | It now reads as one leaf with pointed tips, a midrib and a stem (R2 D02 is fixed). | 1796846370691-e8o3p6 |
| A14 | Bracket fungus (shelf_close, Edit) | MINOR | Three brown caps with white undersides and neon-yellow rims, now against the root. They read as stacked trays or drawers more than fungus, and the lowest tier hovers just above the snow (low-medium). | 1796846374972-ka1etx |
| A15 | Wall roots (seen in A7) | MINOR | They are still zig-zag plank posts on the wall (R2 D05, unchanged, low). | 1796846544153-ve5ztw |

## B. Radiant Scar

`crater-views` (ClearEye): `crater_34`, `crater_top` and `zone_polar` kept their eyes. `path_wing` and `wing_low`
were moved (path_wing to (−41,37,−3647), no longer eye level). `entry_eye` is "blocked".

| id | view | verdict | defect / location / severity | image |
|---|---|---|---|---|
| B1 | zone_polar, Play (gold air) | OK | Compared with owner shot 27, there is far more yellow. One big gold cluster stretches from the Polar side across the zone into the crater, with blocky stepped edges. | 1796846571953-5iyhkn |
| B2 | zone_polar, Edit | MINOR | The same cluster reads as muted khaki under the cold Edit air (Edit only, low). | 1796846702894-jlazrs |
| B3 | crater_top, Edit | MINOR | The spread is a two-tone pixel blanket all round the pit, and the two wings no longer stand out from it (low). | 1796846707414-4nemex |
| B4 | crater_34, Edit | OK | The pit, rim masses, thrown blocks and gold ground read clearly. | 1796846712411-sm5xsm |
| B5 | Stone path at eye level, Play (50,6,−3570)→(78,0,−3665) | OK | The cobble path with its snow verge and lamps reads clearly at eye level. | 1796846685280-ayqs5q |
| B6 | path_wing / entry_eye cameras | MINOR | The raw path_wing eye is blocked by a gold tree in Play. ClearEye moves it up to 37 studs, and entry_eye stays "blocked" with the player in front. Camera tooling only (low). | 1796846577951-ffv7b6, 1796846591684-t5ka05 |
| B7 | Flicker: spread, ejecta, moss | OK | Among 475 ground and path parts, 1508 touching pairs were checked: 0 real coplanar overlaps of different colours. A 12×12 sample found only edge contacts. The 23 moss parts sit on props and overlap no ground part. | 1796846679747-0i4cky |
| B8 | `Ground/Spread` | info | `Trimmed = 0` (163 cells, so no cells were dropped for the budget). Ejecta has 223 cells. | — |
| B9 | Ejecta steps walkable | OK | Navigation (40,−3712)→(5,−3706) crossed the ejecta with 0 jumps; the root part stayed at 3.03..3.43. The highest raised cells are 0.63 (83 raised). A first route (60,−3700) jumped once over a decor boulder (`Cluster39.Hero`), not over ejecta. | 1796846679747-0i4cky |

## C. Forge round 5

| id | view | verdict | defect / location / severity | image |
|---|---|---|---|---|
| C1 | `sec.lavaFall:eye25` (91,5,−2283.8) | OK | A clean stream down the crag slot. The crust sits only on the pool and fan, none on the vertical stream (R4 is fixed). | 1796846722910-wxjaqj |
| C2 | front (91,7,−2290)→(91,4,−2312) | MINOR | The source is still a square pale-orange cap and reads as a separate block (low, unchanged from R4). | 1796846727309-ry4pym |
| C3 | far60 | OK | It reads as a fall from the source to the pool. | 1796846730524-1whdaz |
| C4 | Nook inside, Edit (94,4.5,−2311)→(90,1.5,−2316) | MINOR | The ember is now visible beside the kettle, and the anvil, hammer and kettle read. It is still dim blue-grey in Edit: NookGlow (b 5, r 14) and FireLight (b 9, r 16) do not show in the Edit render (Edit only). | 1796846733575-i5zzhe |
| C5 | Nook inside, Play | MINOR | It is lit, but too much: the basalt walls turn cream and the anvil loses its iron look (cream). Lower the brightness (medium-low). | 1796846829004-xwwwcj |
| C6 | East icicles (95,12,−2090)→(120,28,−2077) | MINOR | The amber is a thin, flat, matte orange stripe down one edge of each icicle, so it reads as tape rather than melt (low). The placement is organic: a clump of 4 and a pair. | 1796846752276-2t6l0h |
| C7 | Coral freed spot (−66,16,−1480)→(−88,1,−1500) | MINOR | Now a real clump: a palm, a starfish, a shell, a crystal shard and drift steps (R4 "sparse" is fixed). The tan posts on a small base are ambiguous (coral?) (low). | 1796846756326-9kmtwk |

## Totals

OK 16, MINOR 14, FAIL 1.

Console (both Plays): no game errors. The only errors were `rbxassetid://203785492 … Asset type does not
match` ×3 (pre-existing) and one error from this check's own script.

## Defects

1. FAIL A2: with the Highlight off (db87894), the tree from the Polar far end is an almost invisible ghost
   again. With it on (A1) it is gold, but it is the flat cut-out the owner rejected.
2. MINOR A14: the bracket fungus reads as stacked trays; its lowest tier hovers over the snow.
3. MINOR C5: the Play nook is overexposed (cream walls, cream anvil).
4. MINOR A8: the trunk foot is blown out, a neon-yellow square sits on the court, and a seam line crosses it.
5. MINOR A5 / A15: the outer runners read as thin strips from above, and the wall roots are zig-zag posts.
6. MINOR C2 / C6: the square lava source cap; the icicle amber is a matte stripe.
7. MINOR B2 / B3: the spread is khaki in Edit air, and in the top view the wings merge into the blanket.
8. MINOR A11 / B6: camera framing (root_top half blocked; path_wing and entry_eye blocked or moved).
9. MINOR C7: the tan posts at the Coral spot are ambiguous.

## Best images for the owner

- Heartwood from the Scar entry in Play: `…-1796846483771-x9xeo1.jpg`
- Heartwood roots at eye level in Play: `…-1796846532302-5puz54.jpg`
- Scar zone_polar in Play: `…-1796846571953-5iyhkn.jpg`
