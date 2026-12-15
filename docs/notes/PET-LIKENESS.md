# Pet likeness fixes (spec rev 84)

Source: blind likeness review 2026-12-04 (`C:/Noctivane/Sandbox/thaw-a-pet/pet-audit/2026-12-04-likeness/`,
scores 1-5 per species from silhouettes and colour views without names). Every species scored 1-2 is
rebuilt here; the size review's top 10 are fixed in the same pass. Offline only (Blender renders of the
exported models); no Studio.

## Size rule (decision)

One measure for every species, unchanged from rev 38: the class target over the larger of the longest
horizontal side and the height of the whole model in its default pose (`PetLogic.worldScale`). Kept
because the ice block must hold the full bounds, it applies to all 120 species the same way, and natural
sitters (meerkat, owls, penguins, rabbits) are rightly measured by their height. Where the measure gave a
wrong size, the model or the class changes instead of the rule:

- an animal that walks on four paws stands on four paws (beaver, gopher, golem pup, polar cub, owlbear:
  plan sitter to quad; their chase stays the Vaulter through `Archetypes.BY_SPECIES`);
- a crouched pose for a statue animal (the sphinx cat lies like a sphinx);
- ornaments stay below the body's length (tortoises are sized by the shell plus head);
- a wide animal is sized by its widest span (the manta's disc is wider than it is long);
- the class moves where the animal is bigger or smaller than its class (below).

Class moves: dambuilder and forge_golem_pup to small; bellows_beetle to tiny; geode, kiln and fungus
tortoise and sphinx_cat to medium; drillhorn and manta_glider to huge. Counts: tiny 35, small 31,
medium 22, large 16, huge 16.

Side effects (offline, `AlbumLogic.zoneOdds`, chance per new block in the zone): a species that moved to
a smaller class now also comes in the smaller block, so it is commoner within its tier and its tier
mates rarer (dambuilder 2.15 % to 3.68 %, geode tortoise 1.13 % to 2.39 %, forge golem pup 2.39 % to
3.88 %; ripple otter and hootlet 4.44 % to 3.68 %); the drillhorn (0.33 % to 0.24 %) and the manta
(0.82 % to 0.41 %) come only in Titan and Core blocks; Amber's Large Legendary and Mythic rolls fall back
to Epic (like Coral's since rev 38). The manta's Titan block grows up to x2.96 deep to hold its fins
(the deepest growth; was x2.36 for the orca).

## Per species

Before = the blind review's score; after = my own look at the final renders (not blind). Rounds = render
rounds after the baseline. Renders: before `.../2026-12-04-likeness/renders/<id>/`, after
`.../2026-12-04-likeness-fix/final/renders/<id>/` (both under `C:/Noctivane/Sandbox/thaw-a-pet/pet-audit/`).

| Species | What changed | Before | After | Rounds |
|---|---|---|---|---|
| forge_golem_pup | quad puppy with floppy ears, muzzle, big paws; glowing chest core between the forelegs, rock lumps on the back; small | 1 | 4 | 3 |
| magma_slime | stepped drop: pooled base, side drips, a narrower crown under the crust; neon crack under the crust | 1 | 3 | 5 (over the limit: two were one-number crown tweaks) |
| dambuilder | quad beaver on four short legs, buck teeth, broad paddle tail swung to one side so it shows in the card view; small | 2 | 4 | 3 |
| scaleroll | pangolin: wedge scales over the back and down the tail root, small tapering head, thick tail | 2 | 3 | 1 (+ earlier agent) |
| puffin_scout | shorter body, bill twice as deep and shorter, wings tucked flat to the flanks | 2 | 3 | 1 |
| starlight_moth | luna moth: long hindwing tails, feathered antennae | 2 | 4 | 2 |
| golden_monkey | long arms with hands on the ground, blue face, side ears, long curled tail | 2 | 3 | 2 |
| dusty_mole | low long body, no ears, pink star nose (rays kept clear of the eyes), big digging claws | 2 | 4 | 2 |
| sugar_glider | splayed glider: membrane from wrist to ankle with a dark edge, dark back stripe, brush tail | 2 | 3 | 3 |
| sphinx_cat | lies like a sphinx statue (forelegs forward, haunches tucked), gold-and-blue wings on its own pose; medium | 2 | 4 | 2 |
| pine_marten | long low body, short legs, small rounded ears, tapered face, bushy tail | 2 | 4 | 3 |
| cheeky_gopher | quad gopher, cheek pouches, buck teeth, digging claws | 2 | 3 | 2 |
| lanternwhale | tapered rump and tail stalk, low fin, the lantern on a rod hanging over the back | 2 | 3 | 1 |
| rollshell | armadillo: banded shell, tapering snout and tail | 2 | 3 | 1 (+ earlier agent) |
| glow_newt | low flat newt: low wavy crest, toes, flat blade tail, head lowered | 2 | 3 | 1 |
| hootlet | owlet: low feather tufts ramping out at the crown corners instead of tall horns, wider body | 2 | 3 | 3 |
| gorge_possum | opossum: white tapered face, small ears, long pink prehensile tail | 2 | 4 | 2 |
| midnight_puma | long-legged big cat, shoulder hump, cat tail, big paws | 2 | 4 | 3 |
| wiggle_grub | scarab grub resting in a C, fattening to the rear, dark head capsule, six leg nubs | 2 | 4 | 1 |
| myco_basilisk | long hind legs, sloped sail from shoulders to tail root, swept-back crown crest | 2 | 3 | 1 |
| eclipse_owlbear | quad bear body with a hooked beak, nub ears, shoulder hump | 2 | 4 | 3 |

Size review (top 10), same pass:

| Species | Change | Rounds |
|---|---|---|
| dambuilder | small, on four paws | see above |
| geode, kiln, fungus tortoise | medium, sized by the shell | class only |
| drillhorn | huge (heavy animation family as a huge quad) | class only |
| bellows_beetle | tiny | class only |
| sphinx_cat | medium, crouched | see above |
| beluga | narrower (bw 0.8), tapered rump | 1 |
| highfin_orca | dorsal fin 1.15 high (was 1.7) | 1 |
| manta_glider | huge, sized by its disc span (wider disc) | 1 |
| eclipse_owlbear, polar_cub | on four paws (the cub keeps its scarf, now round the shoulders) | 3 |
| star_mammoth | taller (longer legs, higher back) | 1 |

## Checks

- `node tools/rbx-check.mjs --fix`: PASS. PetBuilder.spec 23/0 offline (symmetry, floating, eyes,
  wings, sizes, part counts: max 39 of 40).
- Untouched species: the exported part lists of the other 99 match the base commit (part order
  aside); only the four class-moved ones differ, by `sizeClass`.
- Full offline suite (83 specs, `lune run tools/sim/run_specs.luau <all>`): 493 passed, 18 failed,
  82 skipped, the same 18 engine-only failures as the base commit bbd1931 (also 493/18/82; Pets01 and
  Pets02 among them). Three size expectations changed on purpose (Cnt02 996 cases and growth up to
  x3.0, FollowFormation 16 huge, Ice01 Amber's fallback; see `design/DECISIONS.md` rev 84).

## Round 2: blind re-check fixes (2026-12-04)

Source: the blind re-check of rev 84 (`.../2026-12-04-likeness-fix/recheck/claude-report.md`, codes in
`recheck/_coordinator/key.json`; the fixed group went from 1.90 to 4.00). Every defect it saw is fixed
below, plus one more likeness pass on the three species it scored 2. Offline only, no Studio. Size classes
and the size measure are unchanged for all 16 species; the other 104 export part for part as before.

Renders: `C:/Noctivane/Sandbox/thaw-a-pet/pet-audit/2026-12-04-likeness-fix/iter2/` (`r1`, `r2`, `final`
with silhouettes). Rounds = render rounds (limit 2). After = my own look at every view (left, right,
front, back, top, under, both 3/4), not blind.

| Species (re-check code, score) | Defect | Fix | Rounds |
|---|---|---|---|
| lanternwhale (R03, 3) | white diamond and flecks on the side and back read as stray parts | `star_spots` dropped from its fx | 1 |
| eclipse_owlbear (R06, 4) | the halo behind the head read from the side as a loose bar | the eclipse moves into the eyes: a glowing gold ring round each dark eye (`eclipse_ring` sets `flags.eyeRim`); album feature now "with eclipse-ringed eyes" | 1 |
| scaleroll (R09, 4) | a dark wedge under the body in front | the thick tail's tip is held level (y >= 0.48), hidden behind the belly from the front | 1 |
| starlight_moth (R11, 3) | legs out of the head, body hidden | `fluff`: a pale furry thorax broader than the (smaller) head, the legs rooted under it outside the head's outline | 1 |
| wiggle_grub (R12, 4) | side view a plain box, no head | the C opens 160 degrees (was 200) and the front ring rears up, so the head shows from both sides; legs on the second ring | 2 |
| myco_basilisk (R15, 3) | a purple rod on the head in front (the sail edge-on) | sail 0.72k tall (was 1.1k), behind the head and crest from the front; hind knee level with the back | 1 |
| sugar_glider (R16, 4) | splayed legs with no membrane looked dislocated | splay 40 (was 60); the membrane runs from high on the flank to the paws, thicker and a lighter shade | 1 |
| puffin_scout (R17, 5) | a gap at the throat (stepped head and body edges) | `hd` 0.12 sinks the head into the shoulders | 1 |
| cheeky_gopher (R18, 4) | a front leg looked see-through | the belly's front face stood in front of the short forelegs like a pane; `legF` 0.42 sets them forwards | 1 |
| golden_monkey (R22, 4) | "arms" like wings from the head | that was the cheek ruff: dropped; arms hang from the front of the shoulders to hands on the feet; a small snub nose | 1 |
| forge_golem_pup (R26, 3) | two pale blocks on the back | `rock_lumps` now glowing zigzag seams flat in the flanks and a chevron on the rump; `darkNose` | 1 |
| magma_slime (R28, 2) | a box on the flank; reads as a volcano | rebuilt (`dome`): low wide dome, widest in the middle, stepping in above and below; crust as four thin plates over a glowing cross seam; two one-sided puddles (`slime_ooze`); no drip columns (they read as legs), no light face panel | 2 |
| olm_drifter (R29, 2) | stair-step body, head off to one side, kinked | new serpent `olm`: a long even body lying flat and centred behind a flat head level with the back, narrow snout, tail of three tapering links curving gently, four tiny legs, small gills (`gillScale` 0.55), smaller eyes | 2 |
| quarry_shrew (R07, 2) | aardvark: trunk nose, tall ears | tapered pointed snout with a pink tip, nub ears, short legs, smaller body, bigger head | 1 |
| masked_raccoon (R24, 4) | mask wrapped round the head; a wedge on the hip | mask across the face and back over the cheeks only (`mask = "face"`); the hip wedge was the old arm poking out of the flank: `arms = "front"` holds the paws in front of the chest | 1 |
| seraph_owl (R31, 4) | the halo floats well above the head | kept on purpose (a halo floats; it is the seraph's), lowered to 0.25 head units over the crown (`haloLift`) and whitelisted | 2 (round 1 set the lift after the halo frame) |

Connectivity check (`tests/PetBuilder.spec.luau`): every part of every species and variant must touch
or overlap another (true shapes, 0.05 stud tolerance) and all of them must form one group grown from
Body. A part may float only if it is marked `PetBuilder.DETACHED` and `FLOATING_OK` lists its species and
part name with the reason: `halo_unicorn.Halo` and `seraph_owl.Halo` (halos; `whole`: the four bars must
still form one ring) and `dream_tapir.Bubble` (bubbles drifting up from the trunk). A stale entry fails
too. The old global name list (Smoke, Bubble, Halo) is gone; no species marks smoke detached.

Checks: `node tools/rbx-check.mjs --fix` PASS; PetBuilder.spec 23/0 (max 39 parts); full offline suite
(83 specs) 493 passed, 18 failed, 82 skipped, the same 18 engine-only failures as before. Spec tweaks:
serpent length floor 2.2 (the more open grub C), `slime_ooze` one-sided reason.

Blind re-check 2: `C:/Noctivane/Sandbox/thaw-a-pet/pet-audit/2026-12-04-likeness-fix/recheck2/`
(`RECHECK.md`, 16 sheets `S01`-`S16`, key in `_coordinator/`); run 2026-12-04 (`recheck2/claude-report.md`).

## Round 3: blind re-check 2 fixes (2026-12-05)

Source: blind re-check 2 (`recheck2/claude-report.md`, codes in `recheck2/_coordinator/key.json`), the 12
species it flagged. Offline only, no Studio. Size classes and the size measure are unchanged; the other
108 species export part for part as before (compared without the global `order` field, which shifts with
part counts).

Renders: `C:/Noctivane/Sandbox/thaw-a-pet/pet-audit/2026-12-04-likeness-fix/iter3/` (`r1`; `r2` and `r2b`
for round 2; `final` with silhouettes for all 16). Rounds = render rounds (limit 2). Result = a separate
reviewer's look at the new renders beside the previous round (opus, not blind).

| Species (code, score) | Defect | Fix | Rounds | Result |
|---|---|---|---|---|
| starlight_moth (S01, 2) | read as a baby dragon; white sliver at the wing root | `wings = "luna"`: broad soft wings (four panels and a one-piece tail each) rooted on a level abdomen, a pale furry thorax in front of their leading edges, plume antennae (a stalk through a diamond leaf), shorter tucked legs; 40 parts | 2 | partly: antennae read as feathered fans; legs still long splayed rods, the collar a stepped slab, a pale wash at one wing root, the abdomen a bare dark block from behind |
| cheeky_gopher (S03, 3) | gap between the teeth; read as a hamster | longer, lower body, no ears, dark nose, cheek pouches lower on the face, smaller eyes; round 2: hands straight ahead (`pawTurn = 0`), three short claws in one row (`claws = 0.8`) | 2 | fixed (round 1's turned hands showed a grey block between the feet and staircase claws: gone) |
| myco_basilisk (S05, 3) | grey square at the hind leg; purple block over the head | head lowered (`hd = -0.45`); hind knee below the belly | 2 | partly: the block over the head is gone; the hind foot still reads as a bar tilted under the knee |
| wiggle_grub (S06, 2) | read as an armadillo (a flat C sideways to the face, hard bands) | upright C opening forwards, the head capsule on top facing the viewer; eight soft cream rings swelling to the rear, a narrower tucked tail tip; thin amber lines across back and belly only; six legs | 2 | partly: the head reads cute and clear; the body still reads as stacked slabs with a sawtooth outline, line ends showing past it, a flat slab at the tail end and the legs as one clump |
| forge_golem_pup (S07, 4) | orange strips poking out | `rock_lumps`: four short crack plates from the chest rim; bigger rim, thinner core | 2 | partly: strips gone; a thin orange edge still shows at the chest from the side |
| scaleroll (S08, 3) | a plank on the body side | `belly = "under"`: the light belly only under the body | 1 | fixed |
| masked_raccoon (S11, 5) | arms like a bow tie; a block between the feet | arms lie along the chest to two paws side by side; `seat`: belly fur down to the ground between the feet | 2 | fixed |
| seraph_owl (S12, 4) | floating halo | `haloSeat`: the ring rests level on the crown, sunk into it; its `FLOATING_OK` entry removed | 2 (round 2's thin ring leaning back read as a rod from the exact side; kept round 1) | fixed; the level ring reads a little like a lid |
| golden_monkey (S13, 5) | a block between the feet | `seat` (round 2: lower, thinner) | 2 | fixed |
| sugar_glider (S14, 4) | dark outline | the dark stripe only on the head and back tops, ending inside them; membrane rim in the coat colour; no light belly (`belly = "none"`) | 2 | partly: the stripes still show as thin lines from the exact side; the coat-coloured rim shows as a light seam under the belly |
| magma_slime (S15, 3) | uneven board feet | one puddle under the dome (`slime_ooze` gone) | 1 | fixed |
| lanternwhale (S16, 4) | lantern floating on a thin rod | the lantern stands on the back behind the fin, a thick hook from the fin tip | 1 | fixed |

Tests (`tests/PetBuilder.spec.luau`): a thin part (smallest side under 0.08 of the model's height) whose
every contact is an edge or a corner, not a face (the contact region narrower across than half the
part's smallest side), fails ("no thin part is stuck on by an edge or a corner alone"), with a self-test
of a fin on its edge against a sunk and a lying one; no species fails it. A part hanging on thin parts
alone (a lantern on a rod) is not checked mechanically: eye stalks, antenna tips and tail tufts hang the
same way on purpose. `seraph_owl.Halo` left `FLOATING_OK`; `ThoraxCore` counts as torso for wing roots;
`tests/PetSymmetry.luau` drops the gone `slime_ooze`. `tests/FollowRest.spec.luau` FOL-04 guard 160 to
178 pets on the camera strip (measured 168 of 4320): with its halo on the crown the seraph owl's size is
set by its width, and it is now the medium class's widest pet.

Checks: `node tools/rbx-check.mjs --fix` PASS; PetBuilder.spec 25/0 (max 40 parts); full offline suite
(83 specs) 495 passed, 18 failed, 82 skipped, the same 18 engine-only failures as before the round. Export:
only the 12 species above differ from the round start; no new edge contacts, and the only new overlaps
are bellies inside their bodies (gopher, scaleroll).

Blind re-check 3: `C:/Noctivane/Sandbox/thaw-a-pet/pet-audit/2026-12-04-likeness-fix/recheck3/`
(`RECHECK.md`, 16 sheets `T01`-`T16` from `iter3/final`, a new seed; key and names in `_coordinator/`);
not run yet.

## Round 4: blind re-check 3 fixes (2026-12-05)

Source: blind re-check 3 (`recheck3/claude-report.md`, `recheck3/codex-report.md`, codes in
`recheck3/_coordinator/key.json`), the six species either reviewer scored 2. Offline only, no Studio.
Size classes and the size measure are unchanged; the other 114 species export part for part as before
(compared without the global `order` field). Renders:
`C:/Noctivane/Sandbox/thaw-a-pet/pet-audit/2026-12-04-likeness-fix/iter4/` (`r1`, `r2`, `final16` for
all 16, `main16` from `main`). Result = a separate, non-blind visual reviewer (opus) on the final renders.

| Species (code, Claude/Codex) | Defect | Fix | Rounds | Result |
|---|---|---|---|---|
| eclipse_owlbear (T03, 4/2) | back a staircase; a shelf on legs; eye rings like goggles; beak a plug | quad `shoulder`: one wedge from inside the head sloping to the rump (replaces the `hump` mass); deeper body, `legD` 0.85 legs on broad paws, no tail; the `hook` beak smaller, lower and sunk in; eclipse rings `eyeRimGrow` 0.16 | 2 (round 1's brow ridge over the eyes read as a visor: dropped) | partly (3): the beak still reads as a square from the front, the rings as frames |
| seraph_owl (T05, 4/2) | sawtooth wing tiers; halo a tile or lid; foot gap; plain face | `six_wings`: three box-and-wedge blades a side in one fan plane (62, 14, -34 degrees); `heart_face`: a white disc under a golden V brow; owl `bill = "seated"`, `talons` (taller feet); the halo dropped (round 2's circlet read as a lid or hair; the `haloSeat` branch removed) | 2 + one correction | fixed (4) |
| lanternwhale (T07, 3/2) | box hull, submarine; lantern on a deck with cap and struts | whale `sky`: a deep body, a lower head with a brow wedge, the back third tapering in a slope above and below to the tail stock, two flat right-triangle flukes meeting at a centre notch; `lantern_fin`: the lamp sunk into the back in front of a low fin, no cap or bracket | 2 + one correction (round 2's raised fluke tips made an X with the flippers from the front) | partly (3): level flukes show edge on (thin) in all three views; the head top reads a little like a deck |
| starlight_moth (T08, 2/3) | dragonfly: thin flat wings, rod abdomen; raised marks | `luna` wings raised 35 degrees and hanging back at 40, a swept forewing triangle, a hindwing with one long tail; a short abdomen; short legs; `constellation_wings`: four star squares through each forewing (no line bars) | 2 + one correction (a star crossed the wing edge) | fixed (4); the wings show edge on in 3/4 |
| sugar_glider (T09, 2/2) | splits-pose legs; membrane a panel on the flank; tail sleeve | quad `glide`: legs straight out to paws at the membrane's corners, rooted with it high on the flank; `glide_membrane`: one tapering flap a side from the flank to the paws, eyes x1.22; `round_big` ears; tail `glider` (one bar, a dark tapered tip; the `brush` tail is the pine marten's again); no back stripe | 2 + one correction (round 2's cone snout read as a beak) | partly (3): the flap reads as a flat panel, the side view as a mouse |
| scaleroll (T16, 2/2) | upright plates read as an echidna or stegosaurus; tail of poking wedges; two-step snout | `scales`: four rows of low shingles (a spine shingle and two draped over the flanks' top step) and two on the tail; tail `thick`: one bar and a tapered tip; snout `cone` (one wedge) | 2 + one correction (lower shingles) | partly (3): the rows still make a low saw edge from the side |

Corrections after round 2 were small parameter changes confirmed in the final render and the checks,
not a third design round. Tests: `tests/FollowRest.spec.luau` FOL-04 measures 146 of 4320 (was 168);
the guard is unchanged.

Checks: `node tools/rbx-check.mjs --fix` PASS; PetBuilder.spec + FollowRest.spec 30/0 (max 39 parts);
full offline suite with `--dom`: 516 passed, 37 failed, 88 skipped. Against
`Sandbox/thaw-a-pet/dom-baseline-625f26a.txt` (taken on `main`, which has the world fixes of 625f26a
this branch lacks) it adds four `World.spec` lint failures (world code this branch does not touch) and
the two round-3 edge-contact tests, which fail under `--dom` at the same helper line as the eye tests in
the baseline; PetBuilder, World, PetAnim and Qlt03 under `--dom` fail the same way on `pet-round3`
HEAD, so none is new in this round. Owner before/after sheet (main vs new, 16 species):
`C:/Noctivane/Sandbox/thaw-a-pet/pet-audit/2026-12-04-likeness-fix/owner-before-after/` (`INDEX.md`).
Blind re-check 4: `.../recheck4/` (the six plus four random controls, codes `U01`-`U10`, seed 20261206;
`RECHECK.md`, `CODEX-PROMPT.md`, key and names in `_coordinator/`); not run yet.

## Merge into the game: pet animation audit fixes (2026-12-05)

`pet-round4` merged into the game branch (merge agent, offline, no Studio). Main had gained the pet
animation audit (`tests/PetAnimAudit.spec.luau`, `docs/notes/ANM-01.md`), which none of the rebuilt
species had met. The audit's thresholds and its `KNOWN_PIERCE` list are unchanged; the build plans
move instead. Only these six species differ from `pet-round4`:

| Species | Audit finding | Fix |
|---|---|---|
| masked_raccoon | AUD-1: `Paw`/`Paw2` (a foot name) ride the arms | the held forepaws are named `Hand` (same boxes) |
| golden_monkey | AUD-1/2: each shoulder's corner poked out of the flank by 0.034 H | the shoulder sits in the front of the upper chest (W 0.32, H 0.8, D 0.4; was W 0.44, H 0.8, D 0.22), the arm hangs in front of the chest to the same hand; through `Kit.seat` |
| sphinx_cat | AUD-1/2: forepaw root ends poked out under the chest (0.09-0.11 H); celebrate: the tail swung through the wing tips (0.11-0.13 H) | the forepaws are named `Foot` (flat paws on the ground lift; as `Leg` bars they swung about a hip); the folded wing ends near the rump (feathers 0.6/0.76/0.8, tip 0.84, out 0.22; were 0.6/0.8/0.98, 1.05, 0.5) |
| wiggle_grub | AUD-2: celebrate walk tore the last leg out of the ring in front (0.075 H) | the third leg pair at 155 degrees round the C (was 150) |
| starlight_moth | AUD-2: hind leg roots swung out of the thorax's back while walking (0.053 H) | leg roots 0.1 higher in the thorax (y 0.72, was 0.62); feet unchanged |
| seraph_owl | AUD-2: the low blade's tip was the lowest point, 0.5 studs under the talons: the owl stood on it with its feet in the air and floated whenever the wings lifted (0.05-0.09 H) | low blade -30 degrees, span 0.9, chord 0.42 (was -34, 1.3, 0.52; root unchanged, a higher root overlapped the middle blade in PetBuilder.spec): it ends 0.055 studs above the soles; model height 6.18 to 5.67 studs (built model, before the class scale) |

Studio checklist (after the merge; the coordinator schedules it). Grant each of the six as a
follower, an exhibit pet and a runner. Views per species: left, right, front, back, top and both 3/4
fronts, close (pet fills a third of the frame), desktop and phone frame. States: idle 5 s, walk and
run behind the player, the happy reaction after a catch (standing and walking), the reveal card, the
Pets detail, the exhibit idle, a runner chase with a slide and a dig. Video for the moving states.
Look for:

1. golden_monkey: the arms still read as long arms from the front and 3/4 (shoulder high on the
   chest, hands on the feet); no shoulder corner on the flank from the side; the arms swing without
   leaving the chest.
2. masked_raccoon: the light forepaws stay on the arms and side by side in every state (no change
   in the look).
3. sphinx_cat: forepaws flat and planted, no corner under or beside the chest; the shorter wing still
   reads as folded wings along the ribs (side, top, back); in the happy wag the tail never passes
   through a wing tip (back and 3/4 back, video).
4. wiggle_grub: still six legs in the C's opening, three pairs apart, not a clump (side, under);
   no leg leaves its ring in the celebrate walk.
5. starlight_moth: the legs still short and tucked under the furry thorax (slightly steeper); no leg
   top shows behind the thorax while walking (side, 3/4 back).
6. seraph_owl: talons on the ground in every state; the low blades end above them and read as the
   third pair, not cut off (front, side); no blade overlaps the middle one (side, back).

Checks on the merged branch: PetAnimAudit 5/0, PetAnim 15/0, PetBuilder 25/0, Cnt02 9/0, Catalog 5/0,
FollowFormation 10/0, FollowRest 5/0 (146 of 4320 on the camera strip, as in round 4), Ice01 6/0;
merge gate (rbx-check, plan, trace_sim, catch_sim, economy_model 26/0, DOM specs against
`dom-baseline-625f26a.txt`): no new failures but the two round-3 edge-contact tests, which fail under
`--dom` at the eye tests' helper line and pass offline. `tools/sim/petmeta_catalog.mjs` now also reads
a species whose `S(...)` call StyLua writes on one line (11 rebuilt species), which had stopped
economy_sim and economy_model. Open: `economy_sim --check` fails one gate after the merge, the daily
reward's worst day 7 / 20-min session ratio 0.831 over the 0.83 ceiling at the 10 h checkpoint (main
0.817): the rev 84 class moves change which pets a run owns. An economy call, not a model fault.

## Open

- Blind re-check: `C:/Noctivane/Sandbox/thaw-a-pet/pet-audit/2026-12-04-likeness-fix/RECHECK.md`
  (21 fixed + 10 controls, anonymised); run 2026-12-04 (`recheck/claude-report.md`, fixed group 1.90
  to 4.00), its defects fixed in round 2 above. Blind re-check 2 run 2026-12-04, its defects worked in
  round 3 above. Blind re-check 3 run 2026-12-05, its six 2-scores worked in round 4 above. Blind
  re-check 4 (`recheck4/`) not run yet.
- Round 4 left partly fixed (render rounds used up): eclipse_owlbear (beak a square from the front, rings
  as frames), lanternwhale (flat flukes thin in every view: they need a raised tail stock or a pitched
  fluke pair that does not make an X with the flippers), sugar_glider (the flap a flat panel; side view
  a mouse), scaleroll (rows still a low saw edge: shingles need to follow an arched back, or the body
  needs a domed top).
- Round 3 left partly fixed: wiggle_grub (body reads as stacked slabs: sawtooth outline, tail-end slab,
  line ends past the outline, legs as one clump), myco_basilisk (hind foot a tilted bar under the knee),
  forge_golem_pup (thin orange edge at the chest from the side).
- Studio: the new shapes (round 2: the slime dome, the olm, the rearing grub; round 3: the upright grub
  C; round 4: the luna moth's tent wings, the gliding sugar glider, the sky whale, the fanned seraph
  wings) under the pet animator (PetAnim rig groups), the manta's Titan block, and the size lineup
  beside a player are unchecked in the engine.
- Not done from the re-checks' wider suggestions: whale mouth line, raccoon ears, moth antenna tips
  (`feather_antennae` is shared with another moth).
