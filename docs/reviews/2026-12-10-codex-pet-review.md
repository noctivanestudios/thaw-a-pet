# Codex pet review 2026-12-10: model fixes

Codex reviewed the pet audit of 2026-12-10 (`C:/Noctivane/Sandbox/thaw-a-pet/pet-audit/2026-12-10/codex/CODEX-REVIEW.md`, sheets and `metrics.json` beside it).
The fixes are on branch `fix/pet-models-codex` from `integration-10` at 32e7c1e, in code commit 6279fc8. The branch is not merged. The work was offline, without Studio.

Method:

- Each finding was treated as a claim.
- The species' sheet was viewed first, then the views and part geometry were zoomed (`pet-audit/fixtools/`: per-view montages, ray profiles of the first part hit, part dumps).
- Fixes were iterated in `pet-audit/fixwork/it1`.
- The final render of the 27 changed species is in `C:/Noctivane/Sandbox/thaw-a-pet/pet-audit/2026-12-10-fix`.
- A full export of all 151 species against the 2026-12-10 dump shows that only these 27 changed.

Two shared changes affect more than one species:

- Kit finishes `mark` and `solid`, applied in `PetBuilder.applyVariant`.
  - `mark` is an opaque species marking. It takes only about 35% of the variant tint, like neon.
  - `solid` takes the full tint but never turns see-through.
- `Kit.seat` takes an optional `core` box.

## Broken and least-cute faces

| Species | Claim | Verdict | Evidence | Fix |
|---|---|---|---|---|
| stripefin | Crystal loses the three stripes; the mouth nearly vanishes | CONFIRMED | Crystal sheet: the bands and lips took the full crystal tint and transparency. | Fish bands (`white_bands`) and the fish `Lips` use finish `mark`. Crystal now shows 3 pale bands and a dark mouth. This also applies to the fish plan's lips on hammerhead_pup, jade_carp, glowlure_angler and pale_cavefish (variants only). |
| pale_cavefish | Least cute: the face does not read at phone size | CONFIRMED | Pale eyes on a pale head (about 1.05:1 contrast). | The blind eye is a closed arch: an `Eye` bar over two `EyeLid` legs in deep rose `Features.BLIND_EYE` #B8506E, about 3.5:1. The lips are the same rose. |
| gilled_hellbender | Least cute | CONFIRMED | Long, flat body; the head is small at 64 px; no mouth. | `bl` 1.5 to 1.2, new `hs` 1.2, and a small cream smile (`skin_folds` sets `mouth` 0.22 low on the face, painted with the cream rim). |
| olm_drifter | Least cute | CONFIRMED | A long body with a small head and small eyes. | Plan `olm` body length 2.6 to 2.2, eyes 0.85 to 1.05, `hs` 0.9 to 1.15. |
| scaleroll | Least cute | CONFIRMED | Dark eyes on a brown head with no frame. | `hs` 0.74 to 0.9, and `scales` adds cream eye frames and eyes ×1.3. |
| wiggle_grub | Least cute, and ring bands overlap | CONFIRMED | The ring ridges cut through the inner curl and showed as slabs in crystal (8 pass-throughs). The face had no frame and no mouth. | `ring_bands` builds outer ridges only, 0.035 proud (0 pass-throughs). The face gets cream frames, eyes 1.2, a small smile and `hs` 1.15. |

## Visible overlaps

| Species | Claim | Verdict | Evidence | Fix |
|---|---|---|---|---|
| tidestar | Ragged seam under the disc | CONFIRMED | The tilted arm undersides crossed the disc's flat underside (Arm~Body coplanar 0.05 to 0.12 st² each). | Arms re-centred at 0.295/0.335 and 0.40 thick, so they sit inside the disc's top and bottom faces at the joint. Arm~Body coplanar is now 0. The remaining Arm~Arm 0.0105 st² at the centre is same-colour and was 0.008 before. |
| inky_octopus | Sucker slivers on the arm tips | CONFIRMED | The upright pads crossed the slanted tip faces. | Each pad lies flat on the tip face that faces most down and out. |
| nightveil_kitsune | Five tails merge into one fan | CONFIRMED | Yaw 26° apart with 0.54 tips. | Yaw −66 to 66 in 33° steps, tips 0.48/0.46/0.44 wide (narrower tips first made TailTip~Tail coplanar; widened until 0). |
| ember_ram | Horn passes through the ear | CONFIRMED | Horn4/Horn8 through Ear 0.059. | `horns_curl` path moved outside the ear. Pass-through is now none. |
| frillgill_axolotl | Gills show through the crystal head | CONFIRMED in render | The far gills were drawn over the see-through head (transparent parts sorted per object). | Gills use finish `solid`. |
| polar_cub | Scarf shows through the crystal head | CONFIRMED in render | Same cause. | The scarf's crossing band, tails and stripe use `solid`. |
| sphinx_cat | Headdress shows through the crystal head | CONFIRMED in render | Same cause. | Headdress, lappets and stripes use `solid`. |
| grotto_hydra | Coil end over the hind foot | CONFIRMED | Right view: the coil end lay along the foot. | The coil end turns outward behind the leg, a gap clear of it. |
| comet_seal | Comet trail prongs coplanar | CONFIRMED | CometTrail coplanar 0.99 st². | The prongs are splayed. Coplanar is now 0.035 st². |
| spore_dragon | CapSpot crosses the wing panels | REJECTED | By design: `PetBuilder.spec` `WING_BONES` allows spots through panels. Each face shows a clean square, with no sliver. | none |
| starlight_moth | WingStar crosses the wing panels | REJECTED | Same rule and the same view check. | none |
| aurora_leviathan | HeadCore intrudes into the cyan belly at the mouth corners (underside) | REJECTED | The underside profile shows no HeadCore there. The navy beside the belly is the first neck segment, which by the shared serpent design overlaps the jaw's back half (`Plans.serpent`: "its back half sinks into the first neck segment"). The Belly~HeadCore coplanar strip (0.217 st²) lies at y 2.0 to 2.17 on the belly's back face, covered by the neck segment at all 246 samples, so no z-fight is visible. | none. Changing it would mean changing the jaw or the belly for every raised-head serpent. |
| shrine_sparrow | Tail feathers cross at the fan root | CONFIRMED | TailFeather2/3 roots crossed under the middle feather (coplanar 0.041). | The side feathers start further back (0.7 instead of 0.55) and are 0.72 long, so the tips stay in place. Coplanar is now 0. |
| halo_unicorn | Horn runs through the front halo bar | CONFIRMED | Left and ¾ views. | Halo centre set back (z −0.4) and 0.6 up. The horn now clears the bar by 0.078. The halo is now a separate group, which is fine: it is `Detached`, by design. |
| dawnmane_qilin | Sun spikes pass through the ears | CONFIRMED | SunSpike2/3 through Ear 0.193. | The inner pair moved in front of the ears (d z 0 to 0.36). Pass-through is now none. |
| glintfox | TailGlow sliver under the tail crystals | CONFIRMED, different part | Ray profile from the side: the sliver is the root of TailCrystal (0.92 wide) under and over the 0.72 fur bar, not TailGlow. TailGlow shows only as its intended tip above the stack. | Fur bar `Tail2` 0.72 to 0.94 thick. The profile now shows no exposure. The TailGlow>TailShard metric remains: blades crossing at their shared root, hidden. |
| gildhorn_stag | Tines cut across the antler beams | CONFIRMED | Top and back views: the low tine's buried end poked out of the beam's inner face, and the high tine's root corner poked out of its back. | Tine sink 0.1 to 0. Low tine root 0.3 to 0.26 wide, high tine 0.26 to 0.21 at 0.46 of the beam. AntlerTine>Antler2 0.213 to 0.134: the branch leaving the beam, as designed. |
| lumenbark_bear | Arm corners poke out of the flanks | CONFIRMED | `Kit.seat` found no seat (the shoulder corners rose above the slab), so the root stayed 0.056 outside the flank. | `Kit.seat(..., core)`: a corner may also sit inside the stepped mass's core. Generic `arms` branch only. The other 3 `arms = true` species are unchanged (checked by full export). Arm>BodyCore is now gone. |
| snapbloom | Sepals cut through the lower petal | CONFIRMED | The tipped petal's raised end cut a pink notch through the sepal slope. | Sepal back sinks 0.02 into the petal (was 0.08). |
| mist_steed | Mint fleck between the mane puffs | CONFIRMED | The 1.08-wide aurora streak was buried in the wider lower puffs (1.17/1.26). Only its top corner showed. Recessing it left a part hidden in all 8 views. | The buried streak was removed. The mane looks the same, without the fleck. |
| birch_fawn | Four dark squares on the back (show-through?) | NOT show-through | They are the intended `Spot` patches, on the coat and 0.04 proud. They were dark because `contrast` picked the accent #3B2A1E, against the card text "White birch-bark spots". | Recipe `spot = "s"`: cream spots for the fawn only. The other `spots` species is unchanged. |

## Left open

- The variant-too-close minors are the next batch:
  - Species: reedling, tide_seal, bubble_jelly, tusk_narwhal, night_moth, sugar_glider, gorge_possum, spark_gecko, spore_snail, axolotl_king, arctic_kit, snow_hare, beluga, ice_wyvern, golden_monkey, moon_rabbit, sap_slime, glowcap_slime, crowned_slime, frost_slime, gilded_slime, shardling, will_o_wisp, honey_queen, drift_pika.
  - Variants named in other findings: mist_steed Frost/Starfall, ember_ram Radiant, dawnmane_qilin Golden, comet_seal Starfall, halo_unicorn Frost, gildhorn_stag Radiant, polar_cub Frost/Radiant, spore_dragon Crystal, olm_drifter Frost, lantern_watchcat Radiant, glowlure_angler Starfall.
- The other Codex minors were not in this batch's brief, which covered the 22 overlaps and 5 faces. There are 32:
  - Coplanar or near-flush joins: puddlehop, lilynewt, ripple_otter, hootlet, silverbirch_stag, minecart_rat, coral_seahorse, masked_raccoon, moon_owl, magma_slime, cap_toad, glow_newt, puffcap_frog, fungus_tortoise, aurora_reindeer, seraph_owl, giltbun, lantern_watchcat.
  - Face legibility: barkquill, mosscoat_badger, elderbark_bear, dusty_mole, tunnel_ferret, porcupine_grump, lava_crab, anvil_bull, puffin_scout, star_mammoth, glimmeye, cloud_crane.
  - Framing and crowding: antler_moose, bellows_beetle.
- The offline renderer draws transparent parts sorted per object (EEVEE blended), which exaggerates crystal show-through. A tooling follow-up is possible.
- wiggle_grub: the three same-colour `Mouth` blocks share a front plane (0.006 st²). It is invisible: one colour.
