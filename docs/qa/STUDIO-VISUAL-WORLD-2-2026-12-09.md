# Studio visual review 2: Heartwood x3, Forge fixes, point fixes, moths (2026-12-09)

- Branch `integration-10`, head `59996c0`. Rojo-synced `World.BUILD_VERSION` = 40. The Edit world was rebuilt
  with `tools/studio/rebuild-edit-world.luau`: the call timed out on its reply, and afterwards Workspace.World
  showed `BuildVersion` 40, `BuildComplete` true and `LintFails` 0. One `ReplicatedStorage.Shared` was present.
- Studio `c5468cd4` (Team Create, Edit). There was one short Play session for the moths. The console then
  showed `QA changes dropped`. Nothing was saved or published, and no source was edited.
- The Studio window was minimized twice, which made the captures blank. It was restored (`ShowWindow`), and
  every capture below rendered.
- Screenshots: `C:/Noctivane/Sandbox/thaw-a-pet/qa-visual-world-2-2026-12-09/` (53 JPGs, names in the
  table).
- Counts measured in the Edit world:
  - `LintFails` = 0.
  - Ball or Cylinder parts under Workspace.World = 0 (0 Ball, 0 Cylinder).
  - Heartwood = 1,573 BaseParts (signature `heartwood=c81e55b6:1573`).
- Scar checks:
  - `Biome_sanctum.LandmarkSide` = -1.
  - The beam (`LightColumn`) stands at x = -31.0.
  - The tree's bounding box centre is (29, 318, -4054), size 491 x 642 x 446.
- Caveat: the Edit world has no runtime Field ice blocks. In Play, the 16 inner blocks fill part of the empty
  ground seen in D07 and D08.

## Verdict: 28 OK, 19 MINOR, 6 FAIL (53 views)

| # | View | Verdict | Defect / note | Image |
|---|---|---|---|---|
| H01 | Heartwood from the Scar entry | MINOR | The tree stands centred; the beam rises left of the trunk and crosses about the left third of the crown (the offline sight test said 7.4 % of crown rays). Haze turns the gold crown blue. Debris floats along the beam. | H01-scar-entry |
| H02 | crater rim | FAIL | The tree reads as a monochrome blue-grey ghost. Its gold/cream colours (`e5a92e`, `f2c14e`, `ffedbe` ...) are lost to the Atmosphere (Density 0.46, Haze 2.4). From below, the crown is a jumble of tilted flat plates. | H02-crater-rim |
| H03 | Heartwood gate | MINOR | The trunk reads as grey stacked boxes with stepped seams (its own shade plus haze); the crown's underside is a blue block mass. | H03-heartwood-gate |
| H04 | court cam | OK | It frames the trunk again, not the court; no new defect | H04-court |
| H05 | root top | OK | The court for the Great Ice is clear and the roots read cream. The field between the court and the gate is bare. | H05-root-top |
| H06 | Polar far end (computed cam) | MINOR (tool) | In Studio the eye picked by `polarCamera` is 2 studs in front of a pine's foliage, which fills half the frame. | H06-polar-far-end |
| H06b | Polar path (0, 9, -2990) | FAIL | The crown is not visible through the haze, only a faint ghost behind Polar's landmark. The beam is visible. | H06b-polar-path |
| D01 | fallen pad | MINOR | Two crossing yellow slabs on the snow. They do not read as a fallen crown pad because the crown above reads blue. | D01-pad-close |
| D02 | grove, willow | OK | Gold willow, rowan, crystals and snowdrops; grounded | D02-grove-willow |
| D03 | grove, rowan | OK | Rowan with berries. A crystal bloom's translucent gold shard encloses a glowing cube (odd, but it reads). | D03-grove-rowan |
| D04 | grove, fir | OK | Gold fir and boulder | D04-grove-fir |
| D05 | Keeper shrine | MINOR | Plain white SmoothPlastic blocks (plinth, two posts, a slab, lantern); low detail; reads unfinished | D05-shrine-close |
| D06 | shelf cam | MINOR (tool) | The camera is inside the root geometry | D06-shelf-close |
| D06b | shelf 5 (alt eye) | MINOR | The shelves are grey slabs in a narrow crevice. The gold rim shows only as a sliver. Flush joint. | D06b-shelf5 |
| D06c | shelf 1 (alt eye) | MINOR | The shelf follows the root's sloping underside (diagonal). It reads as a glowing slot, not a bracket fungus. | D06c-shelf1 |
| D07 | grove overview, east (110, 45, -3930) | FAIL | The zone reads empty: wide bare snow, and the clumps are small and far apart beside the 640-stud tree. The trunk is a stack of grey boxes. | D07-grove-overview-east |
| D08 | grove overview, west (-120, 40, -3960) | FAIL | Same from the west: bare snow round the trunk; the trunk reads as a stack of cardboard boxes. | D08-grove-overview-west |
| F01 | lava fall, front | FAIL | Near-black stepped blocks with thin orange lines. It reads as a dark cabinet or bookshelf, not a frozen lava fall (the liquid does not read). | F01-fall-front |
| F02 | lava fall, oblique | FAIL | As F01. A loose blue slab leans on the crag's right side and has no clear identity. | F02-fall-oblique |
| F03 | nook inside | MINOR | The kettle now reads as a kettle and the anvil with its hammer is fine. Still very dark: the ember light barely shows. | F03-nook-inside |
| F04 | nook way in | OK | Reads as a dark passage | F04-nook-way-in |
| F05 | east icicles | OK | Pale ice icicles under the ledge | F05-east-icicles |
| F05b | icicle collar, close | MINOR | The amber collar shows only as a thin tan outline round the icicle tops. It looks like a seam; the warmth does not read. | F05b-icicle-collar-close |
| F06 | charred tree | MINOR | The trunk reads as charred. The ice case cuts it mid-height. In front, an ice slab tilts on a dark cube with no clear identity. | F06-charred-tree |
| F07 | `forge.cart:eye` | OK | Open tub with ore inside, on rails | F07-cart-eye |
| P01 | birch.fence:gate | OK | Posts, open gate, dock | P01-birch-fence-gate |
| P02 | birch.fence:break | MINOR | The fallen rail is fine. The pond water shows a straight seam between two water slabs (left edge). | P02-birch-fence-break |
| P03 | grotto.spring:close | OK | Kerb, pool, glow, crystal | P03-grotto-spring-close |
| P04 | grotto.spring:source | MINOR (tool) | The camera is inside the crystal cluster | P04-grotto-spring-source |
| P04b | spring source (alt eye) | MINOR | The trickle is a thin pale strip that barely reads as running water; the source is a plain dark box. | P04b-grotto-spring-source-alt |
| P05 | grotto.mushroom:cap | OK | Tiered cap, frosted top, square spots | P05-grotto-mushroom-cap |
| P06 | grotto.echo:mouth | OK | Cave mouth with mushrooms | P06-grotto-echo-mouth |
| P07 | polar.igloo:door | OK | Clean rectangular door fill (V11 fixed) | P07-polar-igloo-door |
| P08 | pine.gate:approach | OK | Gate, lamps and footings read | P08-pine-gate-approach |
| P09 | hub.crater:mitre | MINOR | At the mitre the rim shows a jog (a notch) where two segments meet. | P09-hub-crater-mitre |
| P10 | hub.court:kerb | OK | Thin joint lines only | P10-hub-court-kerb |
| P11 | amber.flight2:under | OK | Treads sit on the stringer; rail post | P11-amber-flight2-under |
| P12 | pine.house:veranda | OK | Deck and sill on one plane | P12-pine-house-veranda |
| P13 | pine.bush:eye | OK | Blocky bush with a berry and a snow top | P13-pine-bush-eye |
| P14 | forge.drift:eye | MINOR (tool) | The camera is inside the charred tree's ice case | P14-forge-drift-eye |
| P14b | forge drift (alt eye) | OK | Stepped drift with crystals | P14b-forge-drift-alt |
| P15 | coral.patch:low | OK | Flat blocky sand patch | P15-coral-patch-low |
| P16 | pine.crag:ledge | OK | Two courses, snow strip on the ledge; very dark | P16-pine-crag-ledge |
| P17 | grotto.crag:ledge | OK | As P16 | P17-grotto-crag-ledge |
| P18 | pine.barrier:eye | MINOR | The crest chunks read as beige/pink blocks stuck under the lintel. | P18-pine-barrier-eye |
| P19 | polar.barrier:eye | MINOR | The same, in grey | P19-polar-barrier-eye |
| M01 | moths on pads, player distance | MINOR | Both are tiny on the pads (Night Moth 1.45 x 0.70 x 0.91, Starlight 0.96 x 0.55 x 0.91). Night Moth is now lilac and visible. | M01-moths-player-distance |
| M02 | Night Moth 3/4 | OK | Cute: big eyes, antennae; one wing raised mid-flap | M02-nightmoth-34 |
| M03 | Starlight Moth 3/4 | OK | Cute: star-spotted wings, no stick artefact | M03-starmoth-34 |
| M04 | Night Moth side | OK | Wings folded behind | M04-nightmoth-side |
| M05 | Starlight Moth side | OK | The wing reads as a wing | M05-starmoth-side |
| M06 | Night Moth in its block | OK | Silhouette mid-height in a 4.6 x 6.5 x 4.2 block | M06-nightmoth-block |
| M07 | Starlight Moth in its block | OK | Silhouette centred in a 6.3 x 4.6 x 3.5 block | M07-starmoth-block |

## Defects ranked

1. **FAIL, high: the Heartwood tree loses its colour to haze (H02, H06b; also H01, H03).**
   - The tree is gold/cream SmoothPlastic, but from about 100 studs out it reads as a blue-grey ghost, and from
     Polar (about 1,080 studs) it is not visible at all.
   - The x3 size does not beat Atmosphere Density 0.46 / Haze 2.4.
   - Close up, the trunk sits in its own crown's shadow and reads grey.
   - The owner's "majestic tree" does not read from the Scar or Polar.
2. **FAIL, high: the Heartwood still feels empty (D07, D08).**
   - At x3 the tree dominates.
   - The eight grove clumps are small and spread round a 120-stud keep-out, and wide bare snow remains.
   - Runtime field blocks will fill some of it (not seen in Edit).
3. **FAIL, medium: the Forge lava fall (F01, F02).**
   - The rebuild replaced the orange glass cabinet with a black stepped cabinet with orange lines; it still
     does not read as a frozen lava fall.
   - A loose blue slab leans beside the crag.
4. **MINOR, medium: the beam crosses the crown from the Scar entry (H01).**
   - It crosses about the left third of the crown, as the offline sight test predicted. Owner-accepted.
5. **MINOR, medium: Heartwood decor readability (D01, D05, D06b, D06c).**
   - The fallen pads read as yellow slabs.
   - The shrine is plain white blocks.
   - The fungus shelves are grey slabs: one tilted with the root, one hidden in a crevice, the gold rims
     barely visible.
6. **MINOR, medium: the Forge nook is still very dark (F03).**
7. **MINOR, low:**
   - The Forge icicle collars read as a seam outline (F05b).
   - The charred tree's foreground ice slab on a cube (F06).
   - The pond water seam at the Birch fence (P02).
   - The spring trickle barely reads (P04b).
   - The hub crater mitre jog (P09).
   - The frost-barrier crest chunks under the lintels (P18, P19).
   - The moths are tiny at player distance (M01).
8. **MINOR, QA tool:** four fixed cameras sit inside geometry in Studio's layout:
   - `Heartwood.polarCamera` (eye against a pine);
   - `shelf_close` (inside a root);
   - `grotto.spring:source` (inside the crystal);
   - `forge.drift:eye` (inside the charred tree's ice case).

   Alternative eyes (in the table) were used.

## Fixed since review 1

- V11: the igloo door fill.
- V24: the cart is an open tub.
- V43: the kettle now reads as a kettle.
- V38: the crater side is now pinned (`LandmarkSide` -1, beam x -31).
- The Starlight Moth wing no longer reads as a stick; the Night Moth is no longer beige-on-grey.
