# Heartwood | Four illuminated openings

12 December 2026 | Studio Edit and mock Play | v79 to v80 | SCAR-05-AC5

The player reported that only two shafts had amber light where they met the canopy. The [old light positions](../card182/p6-shafts.json) were selected by pad height and distance from the court. The [old surface check](p6-ray-occlusion.txt) also found every beam origin inside solid parts. The first visible point along the beam depended on the angle.

| Shaft | Old nearest lamp, studs | View A | View B |
| --- | ---: | --- | --- |
| 1 | 37.27 | [Before](p6-shaft1.jpg) / [After](p7-shaft1.jpg) | [Before](p6-shaft1b.jpg) / [After](p7-shaft1b.jpg) |
| 2 | 272.73 | [Before](p6-shaft2.jpg) / [After](p7-shaft2.jpg) | [Before](p6-shaft2b.jpg) / [After](p7-shaft2b.jpg) |
| 3 | 63.27 | [Before](p6-shaft3.jpg) / [After](p7-shaft3.jpg) | [Before](p6-shaft3b.jpg) / [After](p7-shaft3b.jpg) |
| 4 | 156.11 | [Before](p6-shaft4.jpg) / [After](p7-shaft4.jpg) | [Before](p6-shaft4b.jpg) / [After](p7-shaft4b.jpg) |

All eight pairs have identical camera transforms. See the adjacent JSON files. View B shows the new amber pools on 2 and 4. Sources 1 and 3 moved far enough to fall near the edges of the original close cameras. The court beam still aims at the pool. The three outward beams retain their individual slopes.

[Strict Edit build](p7-rebuild.txt) and [Play](p7-Play.json) agree on v80 and the full world signature. Heartwood retains 2,954 parts. The [four lights](p7-shafts.json) are 14 studs below the openings along the beams, with a 42-stud range, brightness 2.4, warm #FFC86E color and shadows off. Five other lights remain. No extra emitters.

## From below and from a distance

| [1](p7-shaft1settled.jpg) | [2](p7-shaft2settled.jpg) | [3](p7-shaft3settled.jpg) | [4](p7-shaft4settled.jpg) |
| --- | --- | --- | --- |
| ![Opening 1](p7-shaft1settled.jpg) | ![Opening 2](p7-shaft2settled.jpg) | ![Opening 3](p7-shaft3settled.jpg) | ![Opening 4](p7-shaft4settled.jpg) |

[Approach](p7-approach.jpg), [looking up](p7long-below.jpg), [wide](p7-rays.jpg), [east](p7-raysEast.jpg), [north](p7-raysNorth.jpg) and [elevated](p7-elevated.jpg). After moving a long distance instantly the ground camera still showed [dim lights](p7-below.jpg) at about two seconds. The four-second view shows the amber pools. All close comparisons use the settled shots. Source clarity 5/5, consistency 4/5, composition 4/5. A foreground crystal is visible beside shaft 4.

The [spatial check](p7-ray-occlusion.txt) finds all four centres 0.05 studs below their respective faces with no initial occlusion at either angle. The [color test](p7steady-color.json) measures warm pixels in the central half of each view. It is sensitive to camera angle, visible foliage and framing. The regression test checks each axis continuously for the first 40 studs against solid part bounds, plus light color, reach and enablement.

## Regression found in Studio

World v80 offline DOM suites passed 101 checks, three Studio-only checks skipped. The [Studio build](p7-HW.json) passed 25/26. [Backups](p7-prior-grove.txt) show that the grove lost its second sapling in v78. [v79 and v80](p7-compare-grove.txt) have the same grove contents. [Counts](p7-groveCounts.json) and [individual prop costs](p7-groveBudget.json) show that 2,927 parts were already allocated before trying the 27-part rowan. The builder kept 70 slots for later objects, of which it used 27. The offline generator and Studio draw different layouts.

## World v81

[Original surfaces and collisions](p7-basepart-parity.txt) matched across v79 and v80. In v81 only the second accepted sapling can use up to 27 of the 70 reserved slots. The [installed grove](p8-compare-grove.txt) added a 16-part fir, retaining both leaves, the willow and the same roots. The [strict rebuild](p8-rebuild.txt) counts 2,970 of 3,000 parts. [Spatial audit before](p7-audit.txt) and [after](p8-audit.txt) retain the same category counts, including existing warnings about joined structures, backdrop and decor. These warnings are outside the beam change. Source review found no blockers. The final offline Heartwood, HeartwoodWorld and WorldLimits suites passed 45 checks with 3 Play-only skips. The format, type, lint, compilation and Rojo checks passed for 552 files.

[Play v81](p8-play.json) has the same full world signature as Edit. The [v81 beam data](p8-shafts.json) matches all three fields of the [v80 capture](p7-shafts.json) including beam and lamp positions. This preserves the four illuminated openings shown above. See the [restored second sapling](p8-fir-eye.jpg).

The [Studio HeartwoodWorld rerun](p8-HeartwoodWorld.spec.json) passed 26/26 with no skips, including grove placement and the continuous 40-stud shaft check. [Elevated view of the fir](p8-fir-top.jpg). The world change was tested in Studio with local mock data. No publication or production changes.

[Heartwood access](p8-Heartwood.spec.json) passed 16/16 in Studio, including the three server cases omitted by the offline runner. SCAR-05 still depends on SCAR-02. These results cover the reported ray defect and the grove regression.

[Both saplings](p8-fir-angle.jpg) and [spatial check](p8-nsie.txt). All 16 fir pieces connect to the trunk. The trunk touches ground and one shard enters the soil by 0.56 studs. Edit retained v81 after stopping Play and restoring local settings. Pre-existing Studio output includes the asset type warning for 203785492 and missing ConfigService keys killswitch, security_tuning and liveops_paused. No new runtime errors observed.
