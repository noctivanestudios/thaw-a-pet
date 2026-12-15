# Pet review round 2: 30 P1 species, Codex and Claude blind, one fix pass (2026-12-03)

Scope: the 30 species flagged P1 in the round-1 audit, re-rendered at `80dea56` with the offline
pet audit (`tools/pet-audit` in the `thaw-a-pet-petaudit` worktree). Two independent blind reviews of
the same 30 sheets: Codex (gpt-6.2-sol, medium, read-only, 2 batches) and two Claude subagents
(15 sheets each, no other files). Rubric: OK / minor / broken against the owner's bar ("every pet
cute, never broken"). Bounded loop: the defects behind a "broken" verdict were fixed once; minor
items go to the M3 polish backlog, with no further review rounds except one Codex re-check of the
broken items.

Sheets and raw reviews: `C:/Noctivane/Sandbox/thaw-a-pet/pet-audit/2026-12-03-80dea56-p1/`
(`sheets/`, `codex/codex_result.md`). After the fixes: `.../2026-12-03-r2fix/`.

## Verdicts

The verdict was the same for 21 of 30 species. They differed on these 9:

| species | Codex | Claude | reconciled |
|---|---|---|---|
| hammerhead_pup | broken | broken | broken: fixed |
| drillhorn | broken | minor | broken (cut-pipe snout, 90%/42% open ends measured): fixed |
| tusk_narwhal | broken | minor | broken (flat-cut tusk, rings flush with the tusk, measured): fixed |
| highfin_orca | broken | minor | broken (patches read as a second pair of eyes, both reviewers): fixed |
| obsidian_drake | broken | minor | broken (wing joins and BackPlate z-fight 0.17 st², measured): fixed |
| beluga | broken | minor | broken (melon hides the far eye, 12 px, both reviewers): fixed |
| lanternwhale | broken | minor | broken (StarSpot3 through the fin, open rod and cap ends, measured): fixed |
| puddlehop, stripefin | minor | OK | minor |
| shrine_sparrow | OK | minor | minor (crystal shows the band ring through the head) |

Rule used: a "broken" verdict stands when both reviewers name the defect, or when the metrics
confirm a geometry fault behind it (pass-through, open cut end, large coincident surface).

## Fixes (one pass) and measured effect

| species | change | before -> after |
|---|---|---|
| hammerhead_pup | `hammer_head`: hammer 2.7 -> 2.25 x head width, 0.42 -> 0.6 high; eyes on its front face (`Kit.surf`/`Kit.normal`), scale 1.1 -> 1.3 | Eye through Hammer 0.05 -> none; card eyes 32/75 -> 149/249 px; phone 1.6-2.5 -> 3.6-4.5 px |
| drillhorn (+5 `snout = "flat"` species) | `Features` flat snout: disc 0.32 -> 0.48 deep, centre 0.12 -> 0.04 | Snout open ends 90%/42% -> none |
| tusk_narwhal | `front_tusk`: root 0.22 deep, rounded `TuskTip`, rings 0.05 proud in darker ivory | Tusk open ends 71%/100% -> none; TuskRing~Tusk coincident -> none (new TuskTip~Tusk 0.02 st²) |
| highfin_orca | `eye_patch_white`: patches behind and above the eye, sunk; eye scale x1.2 | card eyes 9/65 -> 20/132 px; EyePatch2~EyeShine2 -> none |
| obsidian_drake (+ ice_wyvern via `wings_bat`) | outer `WingSkin` starts 0.14 w past the elbow, 0.025 in front; `back_plates` alternate widths | WingSkin2~WingSkin 0.0116 -> none; BackPlate overlap 0.172 -> 0.049 st² |
| beluga | `melon_head`: lower, 0.62/0.56/0.7 of the head | far eye 12 -> 26 px, near eye 233 -> 280 px |
| lanternwhale | `lantern_fin`: rod starts in the fin, knob end, dome cap; `star_spots` moves spot 3 off a top fin | StarSpot3 through Fin -> none; LanternRod/LanternCap open ends -> none |

Checks: `node tools/rbx-check.mjs` PASS; Studio Play `QA runTests` 174 passed, 0 failed, 1 skipped
(the placeholder product ids release blocker); `PetBuilder.spec` (40-part budget, no floating parts,
eyes and face, every fx visible) all pass. The 13 affected species were re-rendered and inspected.

## Still open (minor, M3 polish backlog)

Both reviewers named these, so they are confirmed, but not broken:
- Tiny faces at phone size (eyes under 2 px): ice_wyvern, spore_dragon, obsidian_drake,
  minecart_rat, pine_bat, drillhorn, tusk_narwhal (far eye).
- Named features hidden in all views: hootlet and moon_owl `FaceDisc`, inky_octopus `Sucker`.
- Near twins: pinch_crab/lava_crab (IoU 0.96), puddlehop/puffcap_frog (0.93), snow_penguin/puffin_scout (0.87).
- Flat tail discs that read as dropped pucks: snow_penguin, puffin_scout, seraph_owl, moon_owl.
- Plain cubes as stars or crystals: axolotl_king, lanternwhale star spots, ice_wyvern `TailCrystal`.
- Coincident surfaces (z-fight risk, Studio check needed): Body~Belly on most whales and fish,
  Eye~EyeRim (shared eye design), seraph_owl `GoldWing` roots, BackPlate2~BackPlate3 (0.049 st²).
- Variants: frost too close to normal on cool species (beluga dE 9.4, ice_wyvern, tusk_narwhal);
  golden swallows yellow features; crystal shows hidden ring halves (scarf, collar, gold band).
- beluga melon still reads as a separate dome; segmented mouths on the whales.

## Codex re-check of the seven (one pass, the last review of this round)

Codex (gpt-6.2-sol, medium, fresh thread: `--resume-last` found none) saw the seven new sheets.
Answer: drillhorn, hammerhead_pup, tusk_narwhal, lanternwhale no longer broken. Three residuals:

| species | Codex residual | resolution |
|---|---|---|
| obsidian_drake | BackPlate2~BackPlate3 still coincident | **Fixed.** Plates also alternate height (+0.03); the excerpt at `2026-12-03-r2fix2/` lists no BackPlate pair. The shared face was the plate bottoms, inside the body |
| highfin_orca | EyePatch merges with the white eye rim in the card | **Adjusted once more, then deferred.** Patch moved further back and smaller (`V(s, 0.42, -0.5)`, 0.34); in the card it still sits next to the rim. It reads as a cartoon eye with an orca marking, not a broken part; the M3 polish pass may drop the rim for this species |
| beluga | Melon still reads as a separate bulb in profile | **Deferred (disagreement recorded).** The Claude reviewer called the melon cute and the verdict minor; the far eye now shows (12 -> 26 px). The melon is the species feature; an owner look decides whether to blend it further |

Checks after the residual fixes: `rbx-check` PASS; Play `QA runTests` 174 passed, 0 failed, 1 skipped.
No further review round (bounded loop).

## Owner decision and Codex fix spec (2026-12-04)

- The owner keeps the cream eye ring on dark heads (decision recorded in `design/DECISIONS.md`).
- The owner: "if Codex thinks they are broken, let it say exactly how, and you fix it". Codex gave a
  fix spec for the two deferred residuals and it was applied as given (`530b3fe`):
  - highfin_orca: `EyePatch` becomes a flat white cap on the body (`cap(..., V(s, 0.50, 0.25), 0.38, 0.075)`)
    behind and above the eye, so it reads as the orca marking, not a second eye rim.
  - beluga: the `Melon` is a broad bulge of the body itself (an 80 % copy of the body pushed out 0.12
    at the brow) instead of a bulb on the head. The far eye in the card view grew from 26 to 57 px.
- Checks: `rbx-check` PASS; offline sheets `Sandbox/thaw-a-pet/pet-audit/2026-12-04-codexfix/`;
  Play `QA runTests` 174 passed, 0 failed, 1 skipped.
- Note: until 2026-12-04 the game itself still drew every pet as the placeholder body-plan
  silhouette (`Shared.Silhouette`); the owner saw no shapes or eyes. `1147e1f` switches ice, reveal,
  cards and the follower to `PetBuilder`, so these reviewed models are what players now see.
