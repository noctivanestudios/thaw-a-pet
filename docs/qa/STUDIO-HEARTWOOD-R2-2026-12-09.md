# Studio QA: Heartwood look round 2 (2026-12-09)

Build: worktree `integration-10` at de9a4df, Rojo 34880. Synced `ServerStorage.WorldBuilders.World.BUILD_VERSION` = 49;
`tools/studio/rebuild-edit-world.luau` run in Edit (the reply timed out; then `Workspace.World` BuildVersion 49,
BuildComplete true, one `ReplicatedStorage.Shared`). Studio `c5468cd4…` (Edit, Team Create); the owner was not active,
and the Play session was started and stopped by this check. Nothing saved or published, no source edits.

Cameras: `Heartwood.cameras` / `Heartwood.decorCameras(workspace.World)` (run from fresh clones of the builders and
Shared). Images are in `C:/Users/User/.claude/projects/C--Noctivane/b392d24d-9cd7-4eea-a49d-6eb8307edf7d/tool-results/`
(file names below, `mcp-plugin_roblox-agent-kit_roblox-studio-blob-…`).

Note: Edit uses the global cold air (Atmosphere Density 0.46, Offset 0.10, Color #CFE0EE). The golden air and the aura
are client-side, so the Edit views show the colours and shapes, not the look the player gets. Play views decide the
gold and fog questions.

## Edit views (16)

| id | view | verdict | defect / location / severity | image |
|---|---|---|---|---|
| E01 | scar_entry | MINOR (Edit only) | The crown is a blue-grey ghost under the global air. In Play it reads gold (P02) | `…-1796837959664-q6bxnd.jpg` |
| E02 | crater_rim | MINOR (Edit only) | The crown is blue under the global air; the trunk foot is warm | `…-1796837963748-f9wyco.jpg` |
| E03 | heartwood_gate | OK | The trunk is gold with visible Neon veins. The crown is blue here (Edit air) | `…-1796837964847-aul6do.jpg` |
| E04 | court | OK | The trunk is gold with asymmetric veins and forks, two radiant trees frame it; crown blue in Edit | `…-1796837979613-m5j21h.jpg` |
| E05 | root_top | MINOR | A root fills the left half of the frame (camera framing, not the world). A radiant tree, the lamp and the field are visible | `…-1796837980862-gy98hx.jpg` |
| E06 | polar_far_end | FAIL | The tree is a faint blue ghost behind the ice; same in Play (P01) | `…-1796837982365-fhv4uh.jpg` |
| E07 | high overview (230,170,−3820) | MINOR | The zone is filled round the tree (radiant trees, shrine, leaf, roots winding to the walls). The south half by the court is bare snow (the block field, by design). The trunk is grey-blue in Edit | `…-1796838017662-7pq5bs.jpg` |
| D01 | shrine_close | OK | The ruin reads well: the bell hangs on the yoke, candles, lantern, plaque, broken posts. The base is grounded (lowest bottom Y −0.5) | `…-1796837987947-bshs33.jpg` |
| D02 | leaf_close | MINOR | The fallen leaf reads as stacked gold planks with sticks, not clearly one leaf, at eye level. The snow drifts are not visible from here | `…-1796837989080-id71p3.jpg` |
| D03 | shelf_close | FAIL | The shelf fungus (Shelf1, −65, 3, −4070) reads as three floating grey steps with yellow strips. Gaps between the tiers, not a fungus. The bounds touch the root (checked), but from this view it does not look attached | `…-1796837994896-apqw6o.jpg` |
| D04 | radiant_tree_eye | OK | A radiant tree with a gold crown beside the gold trunk with veins; the grove continues to the far wall | `…-1796837996396-hfk8ck.jpg` |
| D05 | wallroot_eye | MINOR | The wall root reads as a straight pale post with a plank at its foot, not a root gripping the wall | `…-1796837997781-t5lz9x.jpg` |
| D06 | Scar-side root tips by the gate (14,14,−3815) | MINOR | Both tips are visible on the Scar side (WallRoot5 −46, WallRoot6 73), but read as straight planks/posts on the wall. The gate walk stays clear | `…-1796838007747-pzgwq3.jpg` |
| D07 | bow_walk | OK | The root bow arches over the walk, the court is clear and the gold trunk with veins is behind it | `…-1796838008981-1cpioz.jpg` |
| D08 | runner_eye | OK | Surface runners wind over the field towards the wall; the NW field is open snow (block field) | `…-1796838010363-gyr0j0.jpg` |
| D09 | grove_high_far | MINOR | The grove is dense round the trunk's far side. The far side of the trunk is grey in Edit air with only 2 to 3 veins | `…-1796838018878-n9i8m7.jpg` |

## Play views (client golden air and aura)

Setup: QA `unlockAll`, Heartwood opened (`areas.inner` stamp, QA-marked profile), QA `teleport`; the camera was held
by a RenderStep binding with the HUD hidden for the captures (then restored).

| id | view | verdict | notes | image |
|---|---|---|---|---|
| P01 | Polar far end (100,9,−2994) | FAIL | The tree is a faint blue ghost on the horizon in the Polar air; only the beam reads | `…-1796838119708-dvo4la.jpg` |
| P02 | Scar entry, settled gold air | OK | The tree reads gold, crown and trunk. The beam is clearly readable, the light shafts are visible under the crown and the walls take a warm gold tint | `…-1796838137259-6io89k.jpg` |
| P03 | Polar side of the Scar gate (6,8,−3385) | OK | The Scar through the gate is warm gold, the Polar wall stays cold blue | `…-1796838172225-kceqx3.jpg` |
| P04 | Scar entry, start of the transition | OK | The tree is mauve-grey while the air blends (evidence that the gold depends on the air) | `…-1796838194789-uuedf8.jpg` |
| P05 | Court, aura near the trunk | OK | The trunk is gold with bright asymmetric veins and forks; motes and leaves are visible but small; radiant trees on both sides | `…-1796838234138-lt16bu.jpg` |
| P06 | Trunk foot, wide (118,30,−3930) | MINOR | The zone looks full and gold (radiant trees, shrine, leaf, roots, blocks). The aura is subtle: sparse specks, no obvious foot glow | `…-1796838241455-8ccryt.jpg` |

Transition (Atmosphere sampled 1 s apart on entering the Scar): D 0.45→0.40→0.34→0.30, Offset 0.16→0.60, Glare
0.04→0.35, Color #C9D4DB→#F7D27C: about 4 s, as designed. Back in Polar (60,3,−3150) the global air returns (D 0.46,
O 0.10). Near the Polar side of the gate (z −3395) the air was still gold (a blend margin near the gate, not a defect).

Counts: Frozen pond models in the Heartwood **0** (the only name with "pond" is `Dressing.Pocket1.PondBoulder`, a
mossy boulder: Sandstone stones and Grass moss). Heartwood emitters 7 (all on), light-shaft beams 4.

Passages: `character_navigation` from the Scar side of the gate (0,3,−3870) to the court (−12,3,−3970), then to the far
west field (−110,3,−4200: arrived −109.1,3,−4201.1), then to the east field (115,3,−4010: arrived 114.7,3,−4010.6). All
Success.

Console: no game errors. `rbxassetid://203785492 failed: Asset type does not match` ×3 (pre-existing, not Heartwood);
`[zones] returned … from locked zone polar` was the first teleport before `unlockAll` (expected).

## Answers

- **Gold, not ghost:** from the Scar entry in Play **yes**, the whole tree reads gold (P02). From Polar **no**: a faint
  blue ghost (P01, E06). The Polar air (Density 0.46, Offset 0.10) still ghosts it at about 1,000 studs.
- **Zone full:** **mostly yes**. The ring round the trunk is dense (radiant trees, saplings, shrine, leaf, outcrops,
  roots). The open field areas are the block field (by design). It reads full in Play (P06).
- **Roots asymmetric:** **yes**. The big roots differ in size, runners fork unevenly, the bows and the wall roots vary.
  The wall roots and the Scar-side tips are straight posts, so they do not read as roots (D05, D06).
- **Fog golden, tree/beam readable:** **yes**. The air is gold-tinted and the tree and beam are crisp (P02, P05). The
  "fog" reads as a warm tint and a light haze rather than visible fog; the sky stays blue.
- **Passages clear:** **yes** (navigation gate→court→far W→E all succeeded; the bow over the walk is clear).

## Defects

1. FAIL: from Polar the tree is still a faint blue ghost (P01/E06); only the beam reads.
2. FAIL: the shelf fungus (Shelf1) reads as floating grey steps, not fungus (D03).
3. MINOR: the wall roots and the Scar-side root tips read as straight posts or planks, not roots (D05, D06).
4. MINOR: the fallen leaf reads as stacked planks at eye level (D02).
5. MINOR: the aura is subtle; the motes and leaves are sparse specks and there is no clear glow at the trunk foot (P06).
6. MINOR: the root_top camera has a root filling half the frame (E05).

Best images for the owner: P02 Scar entry in Play with the gold air (`…-1796838137259-6io89k.jpg`) and P05 court with
the aura (`…-1796838234138-lt16bu.jpg`).
