# PetBuilder (CNT-01)

Canonical part-built model for every species in `src/shared/Config/Pets.luau`, made of cubes and rectangles since spec rev 32 (see Shapes).

## API

`PetBuilder.build(speciesId, variant?, opts?) -> Model`. It is pure Instance construction: no assets, no services, and it runs the same on the server, the client and in tests.

- `variant`: `"normal"` (default), `"frost"`, `"golden"` or `"crystal"`.
- `opts` fields:
  - `scale`: multiplies the recipe `p.s`.
  - `cframe`: where the pivot goes.
  - `parent` and `name`.
  - `tint`: one flat colour for the ice silhouette; it turns off glow and sparkle.
  - `sparkle`: default true. Turn it off for ViewportFrames, which do not render particles.
  - `castShadow`.
- `PetBuilder.buildSpecies(recipe, ...)` builds from a recipe table. Tools and the spec use it.
- Exports:
  - lists: `PLANS` (25), `FX` (137), `EARS`, `SNOUTS`, `TAILS`, `VARIANTS`
  - `MAX_PARTS` (40)
  - `speciesScale(id)`
- An unknown species, variant, plan, ear, snout, tail or fx id is an error.

### Model contract

- Every part is anchored, with CanCollide, CanQuery and CanTouch off, and is Massless.
- `PrimaryPart` is `Body`. The model pivot is the bottom centre of the true shape bounds, faces -Z, and equals `opts.cframe`.
- Attributes: `Species`, `Variant`, `Plan`, `PartCount`, `Height`, `Length`, `Width` (in studs, after scale). Cards and the exhibit can frame pets with these without calling `GetBoundingBox`.
- Rig groups (for ANM-01): every part of a wing (and the markings on it) carries the part attribute `Rig` (`PetBuilder.RIG`) = `"WingL"` or `"WingR"`. The model carries `RigWingL` / `RigWingR` (`PetBuilder.RIG_PIVOT .. group`): the wing's shoulder pivot as a Vector3 in the model pivot's space, in studs after scale. A flap turns the group's parts about that point around the pet's forward axis. Every winged species (16) has both groups.

## Files

| File | Contents |
|---|---|
| `src/shared/PetBuilder.luau` | Orchestrator, variants, pivot, scale |
| `src/shared/PetParts/Kit.luau` | Types, palette, primitives (block, stepped `mass`, `wedge`, square bar `seg`, `plate`, `chain`, `collar`), surface helpers, the z-fight guard in `Kit.add` |
| `src/shared/PetParts/Plans.luau` | 25 body plans; each records an `Anatomy` (head, neck, feet, tail base, wing root, segments, joints, snout top) |
| `src/shared/PetParts/Features.luau` | Ears (12), snouts (9), tails (14), eyes, mouth |
| `src/shared/PetParts/Fx.luau` | One handler per recipe fx id |
| `tests/PetBuilder.spec.luau` | 18 tests |
| `tools/studio/pet-gallery.luau` | Review grid: four views per species, row shots, head close-ups |

## Shapes (spec rev 32, owner 2026-12-04: cubes and rectangles, not ovals or balls)

- Block parts only, plus a Wedge where a slope reads better (pointed ears, beaks, spikes, fins, roofs). No SpecialMesh, Ball or Cylinder; the spec fails on any other shape.
- A round mass (body, head, shell) is `Kit.mass`: a full-width slab (`Name`) and a narrower, taller core (`NameCore`), stepped by 12 % of the smallest side (0.04 to 0.4 studs).
- Limbs, necks, trunks and tails are square bars (`Kit.seg`, chains of them); ball tails and paws are cubes.
- Eyes: a flat dark rectangle (0.78 × its height wide) on a forward face, a square white highlight (0.3 of the eye height, up and to the side), and a cream square frame (`EyeRim`) on heads with luminance below 0.3. Glow eyes are neon with a pupil; stalk eyes are a white cube with the eye on its front. Eye size and shape follow one rule (see Decisions, "One eye style").
- The eye row has a budget: box snouts drop, then flatten, to stay under a ceiling below the eyes (`Features.hatTop`, `Anatomy.snoutTop`); eyes sit above the snout top and below a hat brim (`ctx.flags.hatLine`).
- Z-fighting: `Kit.add` moves a new face that would lie within 0.03 studs of an overlapping parallel face (also one turned about the normal) to the nearest offset 0.045 clear of every nearby plane, preferring to grow the part.

## Build order

1. fx `pre` hooks (flags only):
   - `eye_stalks`, `glow_eyes`, `no_eyes`
   - `striped_beak` (no default beak), `wide_mouth` (no default mouth), `dorsal_fin`
   - `wings_*` and `six_wings` (no default wings)
   - `headdress`, `helmet_lamp` (the hat line the eyes stay under)
2. Plan.
3. Ears, snout, tail (recipe value or the plan default).
4. fx `shape` hooks, which run before the eyes so that face patches sit under them and eye positions can move:
   - face patches: `blue_face`, `eye_patches`, `eye_patch_white`, `face_disc`, `face_stripe`, `mask_band`
   - eye positions: `hammer_head`, `cone_eyes`, `headdress`, `helmet_lamp`
5. Eyes (with lift over the patches), mouth.
6. fx `post` hooks.
7. Finalize: bounds, pivot, scale, variant, attributes.

## Decisions

- **Eyes on every pet.**
  - `no_eyes` (pale cavefish) gets closed eyes, not missing eyes: each a deep-rose arch (a bar over two short legs, no shine), with rose lips of the same colour (Codex pet review 2026-12-10: the pale squares vanished on the pale face).
  - On dark heads, eyes get a cream square frame.
  - Stalk eyes (crabs, snail) are white cubes with a dark eye on the front. The cube is at least 0.07 studs taller than the eye, so the eye's top and bottom stay clear of it (the snail's eye stuck out of its cube).
- **One eye style** (owner 2026-12-10: "the eyes are not quite one style"):
  - Size: `Features.eyeHeight` holds the plan's eye height (`A.eyeScale` × 0.32 of the head's short side) between `Features.EYE_BAND` = 0.30 and 0.42 of the face height.
    - The face is the head, or the body on a plan without a Head part (whales, fish, octopus, jelly, slimes), whose eyes sit on the body's front.
    - The band restates the brief's 0.40–0.55 of the head slab (the pet audit's `ratio_to_head`) on the full head.
    - `Features.eyePlan` gives the eye height and frames to the eyes and to the face patches drawn before them (`Fx`). `snoutCeiling` uses the same height for the snout's room under the eyes.
    - An eye the band makes bigger keeps its bottom edge where the plan drew it and grows upwards, so it never reaches further down towards the mouth. Grown in place, the whales' larger eyes ran into their smiles.
  - Kept as the plan draws them:
    - eyes the plan places itself (`A.eyeMode = "fixed"`: frog bumps, the chameleon's turrets, the hammerhead, the jar and the shrine);
    - stalk eyes;
    - the cavefish's closed eyes;
    - the Glimmeye's one eye.
    - A species whose likeness needs other eyes sets `ctx.flags.eyeOwnSize` in an fx `pre` hook. The Magma Slime (`crust_cap`), the Frost Slime (`slime_snow_cap`) and the Beluga (`melon_head`) do: in the Codex blind review their plan-size eyes looked better (friendlier, a clearer expression, more room for the melon).
  - Shape: an eye keeps its drawn outline. Where the z-fight guard in `Kit.add` would grow it (an edge flush with a face patch, a mask or a body step), `Kit.snug` moves it, and its frame with it, by the smallest step (0.015 to 0.075 studs) that leaves its width and height alone. The step tries inward first, so the two eyes stay mirror images.
  - The highlight keeps its sides more than `Kit.FLUSH` inside the eye.
  - Before this change, the guard had:
    - made 9 species' eyes wider or taller (aspect 0.96 to 1.94 instead of 1.28);
    - pushed 14 highlights out past the eye's edge;
    - stood the snail's eye out of its cube.
  - Frames may still be grown by the guard, for example a top edge on the head's top step. Moving the eye and frame together for every species gave even borders, but it moved 26 more species and grew the marks and smile ends built after the eyes into them (dropped, `docs/reviews/pet-eyes-blind-key.md`). A species opts in with `ctx.flags.eyeFrameSnug`: `Kit.snug` then keeps the frame's outline too, or the eye's alone where no spot keeps both. The ray and the sky whale plans set it.
  - Clear faces (Codex blind review 2026-12-10, on both builds): on 8 faces the eyes touched the smile, the blush, the melon or the pale front, or had lopsided frames. Each now keeps a gap of face colour (0.05 studs or more, front view, recipe scale 1) and an even frame:
    - tidestar and clockwork centipede: eyes a little wider apart (`eyeSpread` 0.52), a smaller smile (0.24, 0.25);
    - manta glider: even frames (`eyeFrameSnug`), eyes wider apart (0.5), a smaller smile (0.26), head fins rooted lower;
    - lanternwhale: even frames, eyes a little higher (`eyeY` 0.16), a smaller, lower smile (0.5 at -0.7);
    - shell hermit (a crab with face eyes): the pale front is lower and the virtual head is the body's front, so the eyes sit on the shell colour and a smaller smile (0.25) on the pale front; eye size and height are unchanged;
    - will-o'-wisp: the blush is back at the default height, beside the smile;
    - ironclad golem: a narrower face plate (0.75 of the head) whose sides pass under the eyes, clear of their edges, so eyes and frames stay as drawn; a smaller smile (0.26);
    - beluga: a narrower melon (0.34 of the body width), so the far eye shows from the card view, and its smile a little lower (-0.5).
    - Other species with the same contacts (measured, not yet reviewed) are listed in `docs/reviews/pet-eyes-blind-pairs.md`.
  - Checks and review:
    - `tests/PetBuilder.spec` "one eye style": the band, the drawn shape, and the highlight and eye inside their frame. `EYE_UNIT_OPEN` is for faces where `Kit.snug` finds no spot; it is empty.
    - `tests/PetBuilder.spec` "eye faces": the 8 faces above keep the gap to the smile, the blush and the melon, and centred frames.
    - Tools: `tools/pet-audit/eyes.py` (eye metrics per species, and a before/after diff); `tools/pet-audit/metricsdiff.py` (geometry facts of two audit runs); `tools/pet-audit/eyepairs.py` (blind before/after face pairs).
    - Review: `docs/reviews/pet-eyes-blind-pairs.md`.
- **Variants** (GAME_SPEC §3):
  - Each variant lerps colours toward a tint: frost #BFE6FF, golden #F2C440, crystal #C9A7FF.
  - It adds reflectance; crystal also adds transparency 0.22.
  - Each variant gets a `VariantSparkle` emitter using the built-in `rbxasset://textures/particles/sparkles_main.dds`.
  - Eyes, eye rims and stalk eyeballs keep their colours. Neon parts get only about 35% of the tint.
  - Two Kit finishes change this (Codex pet review 2026-12-10). A `mark` part (a marking that names the species: a fish's bands and lips) also gets about 35% of the tint and stays opaque, so the crystal Stripefin keeps its three bands and its mouth. A `solid` part takes the full tint but never turns see-through: far parts that sit behind a crystal head (frill gills, the scarf's crossing band and tails, the sphinx headdress), which the renderer otherwise drew over the head.
- **Legs:** short square posts under the body (`Kit.post`) or square bars from hip to foot (`Kit.seg`); their thickness and length come from the recipe (`bw`, `ll`).
- **Detached on purpose:** smoke puffs, bubbles and halo bars carry the `Detached` attribute (`PetBuilder.DETACHED`); the connectivity test skips them.
- **Recipe data:** `Config/Pets.luau` is unchanged.
  - Every recipe key is read by its plan (a script checked every species against its plan).
  - Every fx id has a handler.
  - No data errors were found.

## Wings (owner report 2026-12-04: "what's with the wings")

- **One wing is one flat plane.** `Kit.wingFrame(root, side, along, hang)` gives the plane: X out along the leading edge, Y up in the plane, Z its normal. The left frame mirrors the right. Panels are laid in it edge to edge (`Kit.wingBox`, `Kit.wingTri`), so they cannot cross. Bones and coverts are thicker than the panels (`WING_PANEL` 0.08, `WING_STRUT` 0.18, `WING_BONE` 0.27), so they stand proud of them instead of z-fighting.
- **Kinds:**
  - `Kit.batWing` / `Kit.batWings`: an arm bone along the leading edge, two finger struts and two membrane panels between them; `Kit.BAT_POSE` per plan. Used by `wings_bat` (wyvern, drake), the bat plan and `wings_cap` (spore dragon, with two cap spots).
  - `Kit.featherWing`: a covert band, flight feathers edge to edge and a pointed wedge tip; `FEATHER_POSE` in `Fx.luau` per plan. Used by `wings_feather` (griffin, phoenix with flame feathers, sphinx with blue coverts over gold) and `six_wings` (three gold tiers a side down the seraph's back, all at one angle; three fanned layouts tried on 2026-12-04 were judged worse, as legs, spider legs or a staircase, so the tiers stay until a new six-wing design is chosen).
  - `Kit.foldedWing` / `Kit.foldedWings`: a folded wing on the flank (the covert band, the flight band under it and a tip), hinged at the shoulder with the bottom held 7 degrees out (14 stood the flight feathers off the flank like a tray) and the trailing edge optionally held open. Used by the bird and crane plans. `split` (the crane, 0.58): the covert covers the full height on the front part and the dark flight feathers only end the wing at the back, a crane's bustle; a dark band along the whole bottom edge read as a tray under the body.
  - `Kit.owlWing` / `Kit.owlWings`: an owl's wing folded upright on the flank: a thick covert cap from the shoulder and three thinner flight feathers hanging from it, longer towards the back (the middle one thinnest so each shows), the last ending in a point reaching back past the body over the tail; held 4 degrees off the flank, the hinge on the flank. From the front it tapers from a shoulder to a thin tip. Used by the owl plan (hootlet, moon owl). The folded songbird wing held 14 degrees out splayed like arms from the front and lay as a shelf from the side; an even upright slat still read as an arm.
  - Insect wings (moths, the Honey Queen's bee wings): a forewing and a smaller hindwing, each a panel plus a pointed tip, in one plane. Seated, not rooted inside (owner report 2026-12-09: the queen's wings ran through her abdomen): `seatedWing` (Plans) puts the leading edge's inner end on the body a hair deep (the bee and the night moth on the abdomen's top step at its outer edge behind the ruff or thorax, the luna on the furry thorax's back face) and makes that seat the rig hinge, so the panels hang out and away from it and the flap never takes them in. `tests/PetAnimAudit` AUD-6 holds every winged insect to 0.03 studs of box depth into the body and head at rest and across the fitted flap range.
  - Glimmeye (spec rev 145): an upper and a lower lobe in one plane, each a light panel and a deeper outer step, hinged on the back face of the body and swept back, every panel starting at the hinge. Only their root edge sits in the body, so the flyer beat turns them about 38 degrees (the zone's bat about 32) without crossing it; round 2 rooted them inside the body and they beat about 16.
- **Bat wing colours:** the darker of `a` / `b` is the bone; the membrane is `s` (or `s` lerped toward `a` if `s` is very dark).
- **Verification (2026-12-04, no Studio):**
  - `tests/PetBuilder.spec`: 21/21 in the Lune harness. Wing checks on every winged species at scales 1 and 2.6: panel overlap at most 0.02 (SAT depth), mirror within 0.01, every wing part chained to the torso, span within the plan width limit, both rig groups pivoting at the shoulder. Before the fix the same overlap measure found 0.11–0.62 studs of crossing on 9 species.
  - Offline renders (Blender, 13 views per species), before and after: `C:/Noctivane/Sandbox/thaw-a-pet/pet-audit/wings-2026-12-04/{before,after1,after2,after3}/sheets/`.
  - Blind visual judge (opus), "cute, reads as a wing, nothing broken": round 1 12 PASS / 7 FAIL, round 2 17 / 2, round 3 16 / 3. No high-severity defect is left.
  - Open (medium, round cap reached): the hootlet and moon_owl folded wings read as arms or oars from the front and as a shelf from the side; the cloud_crane's black flight band reads as a tray under the body from the side. Watch list: the bird wing-tip wedge reads as a skirt from the side; sphinx wings sit low; seraph tiers read as a stepped stack; spore_dragon does not read as mushroom caps and shares obsidian_drake's silhouette.
- **Exporter:** `tools/pet-audit/export.luau` writes Vector3 model attributes (the rig pivots) as arrays, each part's `rig` group and `oneSided` reason, and each model's `asymmetric` misses from `tests/PetSymmetry.luau`, with a summary line per run. Each model also carries `face`: the head and body boxes, whether the plan has a Head part, the eye mode, style and scale, and the eye height `Features.eyes` used (for `eyes.py`).

## Symmetry (owner report 2026-12-04: the hootlet's eye plates, the beaver's legs)

- **Rule:** every part off the centre plane has a mirror twin: mirrored place, same size, colour and material, mirrored turn. `tests/PetSymmetry.luau` checks it about the plane through the Head (the Body when a plan has none; a serpent's body winds behind its centred head), tolerance 0.012 studs times the pet's scale. `PetBuilder.spec` runs it on all 120 species at scale 2.6 and in every variant at scale 1; a synthetic model proves it catches a missing, nudged, wrongly turned or wrongly painted twin, a crooked centre part and an unknown reason.
- **How to build mirrored pieces:**
  - `Kit.pair(fn)` calls `fn(-1)` then `fn(1)` and lays each right part on the exact mirror image of its left twin (`Kit.mirror`), as long as the right part is the left one nudged (centre within 0.12 studs). The z-fight guard in `Kit.add` moves whichever part comes second, so twins meeting at the middle (face disc plates, feet) came out different before. Twins painted alike cannot show z-fighting, and the z-fight spec skips them.
  - `Kit.sides(list, build)` builds a placement list holding the centre line and one side: entries with x = 0 once, the others through `Kit.pair` on both sides. Use it for spots, quills, moss, crystals, scales and any other scattered pieces; never hand-place "irregular on purpose" lists, which came out lopsided.
  - `Kit.loop` pairs the bars of a symmetric loop (the corona). A swirl that turns one way (jelly tentacles, octopus arms) cannot mirror; build such pieces as pairs.
- **One-sided on purpose:** `Kit.oneSided(reason, parts)` sets the part attribute `OneSided`; the reason must be a key of `PetSymmetry.ONE_SIDED`: `one_light` (the eye highlight, the pearl shine), `tail_side` (a tail lying on the ground, curled round a sitter or swinging, and what grows on its tip: lantern, comet trail, the wyvern's tail crystal), `winding_body` (serpent segments and what grows on them), `scarf_knot`, `drift` (dream bubbles, the bellows beetle's smoke), `crescent` (a crescent moon mark opens to one side; turned horns-up it read as a crown or a strap), `orbit` (an orrery's planets sit at different places on their orbits; on the centre line they stacked under its sun). Anything else unmirrored is a bug.
- **Placing on a face:** `Kit.surf` and `Kit.patch` take a direction from the box centre, so on a low or long body a direction like `(0.3, 1, 0)` lands close to the spine and twins crowd into one slab. Where pieces must stay apart, pass the point on the box instead (`Vector3.new(x * B.X, B.Y / 2, z * B.Z)`), as `scales`, `moss_back` and `ember_spots` do.
- **Before and after (Lune export, normal variant, deliberate one-sided parts excluded):** 56 of 120 species had unmirrored parts before; 0 after. The worst: face disc plates (hootlet, moon owl), feet (dambuilder, snow hare), halo, corona, mane curls, star spots, moss, quills, bark marks, shell shine, ember spots, gold scales, smoke, octopus arms and jelly tentacles.
- **Verification (2026-12-04, no Studio):** `tests/PetBuilder.spec` 23/23 in the Lune harness; `node tools/rbx-check.mjs` PASS. Offline renders before and after: `C:/Noctivane/Sandbox/thaw-a-pet/pet-audit/symmetry-2026-12-04/{before,after1,after2,after3,final}/sheets/`. Blind visual judge (opus), "cute, symmetric where it should be, nothing broken": no symmetry defect on any of the 58 species judged (round 1: 58 species, round 2: 16, round 3: 6). Item results: the crane's bustle no longer reads as a tray and its eyes read at phone distance; the wyvern's eyes pass; the owl wings read as folded wings from the side and the card view.
- **Open (round cap reached):** the owl wings still read as arms from the front (hootlet medium, moon owl low); the seraph's fanned wings and the beetle's new horns were judged worse (high: legs, a staircase, a periscope, vents), so both are back to their earlier look (judged PASS with a medium note: a stepped stack, a scorpion's tail) and still need a new design; the sparrow's band reads as a bib or bow tie in the card view and the bird wing as arms or a tray (reedling, cinder chick, sparrow); the bear's tree reads from the back but as green hair in the card view. Readability findings unrelated to symmetry (feature does not read, eyes small or low contrast) are listed in the round-1 judge notes in the handoff report.

## Animation rig (ANM-01, spec rev 78)

`Logic/PetRig` reads the animation groups from the part names, so a rebuilt or new species animates
without animator changes as long as it keeps the kit's names: `Body`/`BodyCore`/`Belly` (body),
`Head` (one group per head part and what overlaps it), `Leg`/`Thigh`/`Shin`/`Haunch` bars and `Foot`
(legs), `Arm`/`Tentacle`, wings with the `Rig` mark (WingL/WingR) or named `Wing`, `Fin`/`Flipper`/
`RearFlipper` pairs, `Tail` bars (one link each, from the body outwards), `TailFin`/`Fluke`/
`TailFeather(s)`/`TailPlume`/`TailFlame` (one link per name), serpent `Seg`/`Body`/`TailTip`. Any other
part rides the group it overlaps most. `tests/PetAnim.spec` fails when a species lacks the groups its
family needs, and checks no limb crosses into the body when the rig moves.

## Verification (block rework, spec rev 32, 2026-12-04, no Studio)

- `node tools/rbx-check.mjs`: PASS (StyLua, selene, luau-lsp strict, Rojo build).
- `tests/PetBuilder.spec.luau`: 18/18 pass in the local Lune 0.11 harness; not yet run in Studio.
  - Parts per pet: min 14 (hammerhead_pup), median 25, max 38 (grotto_hydra); 3,020 parts for all 120: 2,848 blocks, 172 wedges, nothing else.
  - A box has 12 triangles, so a pet of at most 40 parts stays far under the 1,500-triangle budget (geometry, not measured in Studio).
- Offline preview: the parts of all 120 species, exported from Lune, were rendered in Blender from four views (`C:/Noctivane/Projects/thaw-a-pet-petaudit/tools/pet-audit`). Fixes made from it: muzzles, beaks, hats, fins and the mushroom cap covering eyes; wings and bat wings too wide; the snail shell without a spiral. The preview approximates a Roblox render; it is not one.

## Verification (phase 1, no Studio; superseded shapes)

- `node tools/rbx-check.mjs src tests tools/studio`: StyLua, selene and luau-lsp strict all clean; Rojo build ok.
- `tests/PetBuilder.spec.luau`: 11/11 pass in a local lune 0.11 emulation of the Rojo tree (`@lune/roblox` Instances).
  - That harness is not the Roblox engine, so the spec must also run in Studio.
  - Parts per pet: min 10 (magma_slime), median 22, max 35 (halo_unicorn, dawnmane_qilin); 2,711 parts for all 120.
  - Shapes across all 120 pets: 2,349 ellipsoids, 212 cylinders, 89 wedges, 61 blocks.
- Offline preview: the built parts were rebuilt in Blender (workbench) as front three-quarter renders of all 120.
  - Fixes made from the preview:
    - Lizard heads were too flat and their eyes unseen.
    - Crab, star and stalk eyes were too small or hidden inside the eyeball.
    - Quad legs read as table legs.
    - Ram horns looked like a jester hat.
  - The preview approximates a Roblox render; it is not one.

## Not verified yet (Studio must check)

1. Sync with Rojo, then run the `TestRunner` in Studio. The PetBuilder spec must pass in the real engine.
2. **Gallery screenshots** of all 120 (rows) and the head close-ups: eyes clear of muzzles and beaks, the snail's square spiral, manta_glider's small eyes, magma_slime, the hat species (minecart_rat, sphinx_cat), puffin, grotto_hydra, cap_toad.
3. **Wedge orientation:** `Part.Shape = Wedge` is assumed to have its full face at the back (+Z) and its slope facing front and up. Check this on:
   - ears: tuft, pointy, huge, bat
   - fins: back_fins, dorsal_fin, tall_fin, lantern_fin
   - back_plates and the temple roof
4. Variants on several plans: tint readability, crystal transparency, sparkle size.
5. The silhouette (`silhouette = true`): pets in ice must still read by outline.
6. The judge (AC2) checks for twins at phone scale, pet about 60–80 px tall, especially within quad (40 species), sitter (15) and lizard (10).

Face patches, snouts, beaks and hats covering eyes are now caught offline by the spec's eye test.

## Gallery

Run `tools/studio/pet-gallery.luau` with Studio MCP `execute_luau` in the Edit datamodel.

- Pets are built from a fresh clone of Shared, so module caching does not use stale code.
- Layout:
  - Each species is a strip of four copies, as the camera sees them from left to right: front, three-quarter (35°), side (its right flank) and back.
  - Every copy is scaled so its longest side is `unit` (5) studs. With `normalize = false` the copies keep their true relative sizes.
  - Three species per row, in catalogue order, at (6000, 400, 6000), on a light floor. Rows are stacked so far apart that one shot frames exactly one row.
  - A SurfaceGui sign on each strip names the species and its plan. Studio captures skip `AlwaysOnTop` billboards.
- `SETTINGS`:
  - `shot = 0` builds the gallery and lists every shot.
  - `shot = n` moves the camera to that shot. Shots 1–40 are the rows (all 120 species); the shots after them are head close-ups of `closeups`, square on the face.
  - `ids`: a subset of species.
  - `variant`: one of the four variants.
  - `silhouette`: one dark tint, for the ice read.
  - `clear`: removes the gallery.
- The folder is not Archivable, so saving the place never stores it.
