# Heartwood v76 and the fairies · 2026-12-12

Work in `integration-10`, branch `fix/playtest-1212`. Keep the [earlier multiplayer and security findings](RESUME-2026-12-12.md) open. Use GPT-6.3 Astra exclusively for QA agents, Studio, and asset/model construction and placement. Only one Studio driver at a time.

## Heartwood

Each wall root now has two sloping toes buried in the ground, five tapering segments and a fork that sinks into the wall. Removed gold strips from the walls. The giant tree carries 28 inlays on the bark, distributed 8/7/6/7 by quadrant. On the roots, 113 short untextured beams keep the gold visible in shadow. Buried ends use Neon. The Great Ice pulse recolours both and restores their original colours. Wood can still hide a short section at a joint or a change of bark depth.

| View | Comparison |
| --- | --- |
| Wall root | [Ground view](img/1212/wall76.jpg) |
| Shoulder | [v74](img/1212/shoulder74.jpg) · [v76](img/1212/shoulder76.jpg) |
| Reverse | [v74](img/1212/return74.jpg) · [v76](img/1212/return76.jpg) |
| Trunk | [Front](img/1212/trunk76.jpg) · [Side](img/1212/trunk-side76.jpg) · [Back](img/1212/trunk-back76.jpg) |

The wider roots in v74 interrupted the path to the bell and allowed a boosted jump to a buttress. The shrine moved two studs outward, the entrance widened and the surrounding ledges and collision surfaces changed. The path now reaches the shrine and court. With a 13-stud hop, zero standing spots on any of the seven buttresses are reachable in the climb simulation.

- Studio Edit rebuilt v76 from fresh modules. BuildComplete true. HeartwoodWorld 23/23 in Studio and Lune with `--dom`. The isolated GreatIceController paint probe checked 16 pulse and reset cases. Camera restored. No save or publish.
- Studio measured 2,954/3,000 parts, tree 364/450, 103/125 Neon, 7 lights, 8 emitters and 7 materials. PlacementLint had zero failures. LogicLint reported zero errors and four warnings. The bell is visible from 11/18 nearby samples. The other three warnings concern HeatTower, a Polar pine at a door and StarStone.
- SpatialAudit flagged 13 possible floating objects, 0 sunk, 213 overlaps (v74 had 233), 0 tilted, 12 scale, 2 rows, 2 mirrors and 21 density findings. These are heuristic candidates including intentional interlocking scenery. The dedicated connection and coplanar tests passed. The separate NSIE sandbox was not used to edit this place.

## Fairy profiles

[Profile and strap reference](img/1212/fairies76.jpg) at 734f18a. The side locks now meet the back hair, the courier's bag strap runs over the shoulder and across the back to the hip. Her skirt uses one piece to stay within 40 parts. Moon Maid's lashes no longer force the iris to grow over the catchlight. PetBuilder and PetFairyArt passed 29/29 in Lune and PetFairyArt passed in Studio. Three species × six colour variants, with identical geometry within each species. The initial profile pass still had a maximum silhouette IoU of 0.911 between Moon Maid and Aurora Princess.

## Fairy silhouettes and motion, v10c

[Model comparison and phone silhouettes](img/1212/fairies-v10.jpg) · [Profiles and back straps](img/1212/fairies-v10-profiles.jpg) · [Reaction poses](img/1212/fairies-v10-apex.jpg)

The wing panels are wedges with two colours. Both wings fold backwards from the shoulders. The fit check samples the same arc that the animation uses. Each fairy uses 40 parts across all six variants.

- Moon Maid wears a ruffled headband and white petticoat. Her low lilac wings draw in as she curtsies.
- Cloud Courier has a short bob, buns, a postal cap and a gold visor. Her swept wings flick twice as she turns away. The strap and the bag stay with the torso throughout the turn.
- Aurora Princess has a high diadem, a long side braid, a gold waistband and a layered skirt. Her tall butterfly wings gather and open as she rises. Each wingtip leaves a mint to violet trail for 0.16 s. A separate budget selects the nearest four visible Auroras within 75 studs of the camera. Low effects and reduced motion disable the trails. Only runners, followers and exhibits use them. Ice and UI previews have no trails.

Mean silhouette IoU uses four views (phone, front, left and top). Lower values indicate less overlap. These comparisons use the same three species and framing as the earlier profile pass.

| Pair | Mean v9 | Mean v10c | 64 px v9 | 64 px v10c |
| --- | ---: | ---: | ---: | ---: |
| Maid / Princess | 0.911 | 0.775 | 0.931 | 0.784 |
| Maid / Courier | 0.876 | 0.771 | 0.885 | 0.731 |
| Courier / Princess | 0.858 | 0.763 | 0.870 | 0.732 |

The motion audit caught clothing following a wing or leg. The rig now assigns the clothes and bag to the body and hair and hats to the head. The audit also flagged two empty bounding-box corners at the narrow end of Aurora's lower wing. It now uses the true wedge vertices and their centroid at either end, with a regression for box faces, wedge ridges and triangular faces. No tolerances changed. All 51 cells of the 3 × 17 motion matrix passed. The full catalogue audit ran 1,386 sequences at 30 Hz.

Local Blender preview from the game poses, 150 frames at 30 fps, without Roblox trails, is at `C:/Noctivane/Sandbox/thaw-a-pet/pet-audit/fairies-v10-motion/Fairy-Reactions.mp4`. Metrics and the state matrix are under the same pet-audit folder in `fairies-v10c/metrics.json` and `anim-fairy10/table-final.md`.

### Studio and integration checks

[Hair and satchel](img/1212/fairies-v10-back.jpg) · [Poses](img/1212/fairies-v10-react.jpg) · [Three-quarter](img/1212/fairies-v10-angle.jpg) · [Wings](img/1212/fairies-v10-wings.jpg) · [Moving trail](img/1212/fairies-v10-trail.jpg) · [Both trails](img/1212/fairies-v10-trails.jpg)

Studio Edit used fresh module copies in a temporary scene. PetFairyArt passed across 18 builds. Three runner models each measured 3.4 studs tall. The captures above predate the last trail visibility filter and Courier motion adjustment.

Independent review identified three issues. The fixes were rechecked in source and with targeted tests.

- A warm rig reacted before the card revealed its colours. The three fairies now react when the viewport reaches full colour. In an isolated Studio test, normal completion and skipping each signalled once. Closing the card or removing the model during the tween suppressed the signal. Other pets keep the original 0.35 s delay.
- Faded followers could leave bright ribbons and offscreen followers could exhaust the budget. Studio selected the first four of six test bodies at 5, 10, 20, 30, 45 and 76 studs. Moving the closest behind the camera gave its slot to the fifth. A fade of 0.15 immediately cleared both trails. Low effects left zero active.
- The audit estimated the generic flyer beat. It now uses the runtime frequency and checks the Courier's double kick and Aurora's wing gather separately. A regression covers 10 Hz sampling.

The Studio tests isolated controller functions. The camera was restored and temporary models were removed. No save or publish. Check the full catch-to-reveal sequence, a partial fade during a chase and mobile effect settings in the next client playtest. The offline suites skip the trade viewport and two live rare-find tests.

### Final Courier motion

[Studio front](img/1212/fairies-v10-front.jpg) · [Studio side](img/1212/fairies-v10-side.jpg)

The first Courier fold reached only about 9.5° at idle. Pitching the wing back as it folds doubled its travel without changing the rest silhouette. In the final Studio runner test over 600 frames at 60 Hz the mirrored folds reached 19.96° at idle and 21.71° in flight at 16 studs/s. The open wing already sits 0.165 stud inside the bun at rest. The new arc never went deeper and separated them at peak fold by 0.035 stud at idle and 0.063 in flight. No visible poke-through in the inspected poses. The Blender clip, profile sheet, reaction sheet and two Studio images in this section include the final arc.

## Launch scope

Revision 176 records the requested release mechanics in [the spec](../../design/GAME_SPEC.md) and [the build plan](../../design/features.json). HP-01, CAT-07, FOL-07 and QA-01 are required for launch and remain to implement or test after the urgent visual work. The plan passed validation and the revision guard. No gameplay completion is claimed for those features. B71 still needs an independent review and the [remaining release checks](PLAYTEST-2026-12-12.md).
