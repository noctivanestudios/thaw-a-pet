# Bestiary 148 batch B1: living objects and the Clockwork Centipede (BST-02)

Branch `feat/bst-02-objects` from `integration-10` (02e3aa2). Offline, no Studio. Spec: `BESTIARY-148.md` §2 (briefs),
§3 (the `object` plan and `serpent` + `p.centipede`), §8 batch B1.

> Spec rev 159 (owner 2026-12-09): the Mimic Crate is shelved (`Config/Pets.SHELVED`). Its crate form, the
> `mimic_tongue` fx and the verdict below stay as built; the species is not in the game and BST-07 is blocked.
> `tests/PetBuilder.spec` still builds it (its pass over `Pets.shelved`), so the model keeps passing for its return.

## Design

**`object` plan** (`PetParts/PlansObject.luau`, animation family slime: it hops and squashes as one body). `p.form` picks the
object; the object's body is the head. Each form puts two big eyes in fixed frames (`A.eyeMode = "fixed"`) on its face
carrier, so the eyes lie flat on exactly the part the form chose, and (except the crate) a small smile under them. The
plan records the lid (`ctx.flags.objLid` / `objLidSize`, crate `objMouth`) and the bell's hook (`bellHook`, `bellDrop`) for
the fx in `PetParts/FxConstruct.luau`. Every piece is mirrored or on the centre line.

**Centipede** (`Plans.serpent`, new `p.centipede` branch before `curl` and `olm`; every other serpent takes the old path
unchanged). Segments on the centre line (no winding in the static pose), so every leg pair mirrors; the snake family's
wave animates it (segments are `Seg` / `Body` / `TailTip` links, legs and rings ride their segment).

| # | Species | Recipe | Parts | Size L x H x W | Design line |
|---|---|---|---|---|---|
| 124 | jarling | `object`, `form = "jar"`, fx `jar_beads` | 21 | 2.08 x 2.99 x 2.10 | Terracotta jar on two dark stubby feet: a narrow foot ring, a wide stepped belly with a cream glaze band round its widest step carrying the eyes, a smile on the clay under it, a stepped shoulder, a narrow neck under a flared lip, a dark lid cap inside the rim with a knob and two amber bead cubes either side of it |
| 131 | mimic_crate | `object`, `form = "crate"`, fx `mimic_tongue` | 24 | 2.33 x 2.33 x 2.24 | Wooden crate on four dark stubby legs, a dark band round the top of the box, iron caps on the box's bottom corners and the lid's back corners; the lid (hinged at the back, two dark hinges) stands open 10 degrees like a smile, with a dark band on its lower edge, a soft pink lining under it and a pink inside rising into the gap; a little tongue lies on the inside and its tip hangs over the front edge (no teeth); two big eyes on the lid's front panel, above the smile, so the face reads the right way up |
| 133 | clockwork_centipede | `serpent`, `centipede = true, segs = 5, hs = 1.0`, fx `antennae`, `wind_key`, `gear_plates` | 39 | 5.12 x 2.10 x 1.91 | Wind-up toy centipede crawling low and straight: a round-faced brass head (a well-stepped mass, big eyes, a smile, the two antenna bars with copper tips) and five brass segments, smaller towards the tail, set apart by recessed copper joint rings; one dark leg pair per segment splayed to the ground; on the middle segment a gold wind-up key (dark shaft, a two-lobed bow along the body, each lobe a square turned 45 degrees) and an eight-toothed copper gear plate (two squares, one turned 45 degrees) on each flank |
| 152 | wandering_bellshrine | `object`, `form = "shrine"`, fx `shrine_bell` | 35 | 2.49 x 4.01 x 2.75 | Little walking shrine: a pale-stone plinth on four stubby feet, the stepped base block with the face on its front and a stone ledge over it like a brow, two pillars with gold caps, a stepped gold roof with an upturned wedge on each corner and a gold finial with a pointed gable tip; a bronze bell (cap, stepped body, flared lip) hangs from the roof between the pillars, its glowing clapper free above the ledge |

Brief deviations, each on purpose:

- **Centipede: five segments and a head**, not six segments and a head: one more segment (a leg pair and a ring) would
  pass the 40-part cap (39 now). The brief's "square gear plates" are one gear a side, on the middle segment, for the same
  reason.
- **Mimic Crate: the eyes are on the lid's front panel**, not the box's: with the lid open a crack in front as the smile,
  eyes on the box would sit under the mouth (a face upside down). No caps on the lid's front corners (interim check
  round 1: they read as ears at card and phone size).
- **Jarling's beads** sit on the lid either side of its knob (the dex's "shiny pebbles under its lid"; a bead tucked under
  the lid's edge would not read at phone size).

**Core ice and the seam metric (BST-00's note).** The centipede stays low and straight: H / L = 2.10 / 5.12 = 0.41, against
the BST-00 placeholder's 3.52 / 4.95 = 0.71 (the raised S-serpent) and the curled form BST-00 rejected. The key, the
antennae and the head are the only parts above the segments. `SeamLayout.spec` (every zone's block faces at every species
and class size, Forge included) passes with it.

**Existing serpents.** `p.centipede` returns before the old code, so wiggle_grub, amberheart_wyrm, pearl_leviathan,
olm_drifter, aurora_leviathan and star_koi_dragon (and magma_slime, templeback) export byte-identical to integration-10 in
every variant (pet-audit dump of the base vs the branch, `bst-02/serp-base` vs `bst-02/serp-branch`).

**Outside the owned files (one line):** `tests/PetBuilder.spec.luau` RANGES gains `object = { h 1.8-4.5, l 1.6-4.0,
w 1.6-4.0 }`, placed beside `blob` (the size test indexes RANGES by plan and errors on a missing plan; B2 and D add theirs
for golem, plant and spirit).

For BST-07 (the mimic twist): the hiding crate and the decoys (`Shared/MimicCrateProp`) should match this crate's look
(box 2.0 x 0.96 x 1.9 on legs, the dark band, iron corner caps, the lid); a decoy is the same crate with the lid shut and
no face or tongue.

## Visual audit

Renders: `node tools/pet-audit/run.mjs --out C:/Noctivane/Sandbox/thaw-a-pet/bst-02/<round> --ids` the four plus the species
they live among: Forge magma_slime, coal_piglet, lava_crab, kiln_tortoise, bellows_beetle; Amber wiggle_grub, geode_tortoise,
amber_beetle, amberheart_wyrm; olm_drifter (serpent); templeback and shrine_sparrow (Scar temple, the shrine's look-alikes).
Each round folder holds the sheets (`sheets/013-016_*.png`: eight views, card view, variants, phone 64 px x3 and actual,
silhouette), `lineup_q34f.png` (card view, all 16), `lineup_views.png` (rows: front, 3/4 front, right, back, 3/4 back, top),
`lineup_phone.png` (64 px x3 and black silhouettes = the ice read) and `b1_views.png` / `b1_phone.png` (the four only).
Lineups are composed by a scratch script (not committed).

| Round | Folder | Change before it |
|---|---|---|
| 1 | `bst-02/r1` | first build (the tongue rebuilt from one bar cutting the front wall into a flat tongue and a hanging tip; the key shaft lengthened so the bow touches it) |
| 2 | `bst-02/r2` | jar: narrower neck, the lid cap inside the flared lip (r1: a lid wider than the lip stacked the top into a stepped pyramid); crate: lid caps under the lid's top line; shrine: the finial's turned cube replaced by a gable of two wedges (r1: a tilted block from the card view), gold pillar caps; centipede legs 0.13 to 0.16 |
| 3 | `bst-02/r3` | crate: no caps on the lid's front corners (r2: still ears or brows beside the eyes at phone size) |

**Verdicts.** Rounds 1 and 2 had no independent judge: four attempts to spawn the opus/high visual-review subagent were
refused ("Concurrent subagent limit reached": the wave's parallel agents held every slot, owner rule max 5 agents), so
those fixes came from the implementing agent's interim check of `b1_views.png` and `b1_phone.png` only. The fifth attempt
ran: a fresh opus/high reviewer judged round 3 blind (every sheet, the zone lineup, the views grid, the phone and
silhouette row). That is the verdict of record. No fourth round was made (cap of three).

| Species | Independent verdict (round 3) | Low notes (open) | Geometry (pet-audit, r3) |
|---|---|---|---|
| jarling | **PASS**: terracotta, cream band and face read at card size; a cute pot at phone size | can read as a beehive or stacked cake (three even steps under the band, two above; the neck only a little narrower than the shoulder); the dark feet hide under the bottom step in 3/4 views; the eyes show as thin black slivers past the band in the side and top views; generic blob silhouette (geode_tortoise 0.69) | clean; eyes 0.44 tall, 12.8:1 on the glaze, about 6 px at phone 64 |
| mimic_crate | **PASS**: cheerful, big eyes, pink smile gap and hanging tongue, no teeth, nothing scary | closest silhouette the Magma Slime (IoU 0.79, also Forge), told apart by the tilted lid, legs and tongue notch; no plank seams or braces, so a chest more than a supply crate at phone size; the bottom corner caps beside the legs can read as extra feet | clean; eyes 0.50 tall, about 8 px at phone 64 |
| clockwork_centipede | **PASS**: low, long and straight, key and antennae read; silhouette unlike all 16 in the lineup | gear plates only on the middle segment; the copper rings vanish at phone size; eyes small at 64 px (about 5 px), the dark band under them a little like goggles; the last segment a plain block | clean; 39/40 parts; closest silhouette amberheart_wyrm 0.47 |
| wandering_bellshrine | **PASS**: clearly a little shrine with a face; tall roof, corner flicks and finial unique in the lineup (not templeback or shrine_sparrow) | the bronze bell is a dark lump under the roof in the card and phone views and the clapper's glow shows only from the front; pale feet barely show; the smallest eyes of the four (about 4.5 px at 64) | clean; eyes 0.46 tall |

The reviewer found nothing creepy, broken, floating, sunk or eye-hiding in any view. Its suggested next changes (not
made, round cap): jar, a narrower and taller neck under a wider lip, two belly steps and longer feet; crate, a dark plank
seam or X brace on each side panel; centipede, a slightly bigger head and eyes, a tail cap (needs a part swapped, 39/40);
shrine, a lighter, larger, lower bell with the glow visible from 3/4, darker feet, eyes about 15 % larger.

Best images: four-species grid `C:/Noctivane/Sandbox/thaw-a-pet/bst-02/r3/b1_views.png`; zone lineup
`C:/Noctivane/Sandbox/thaw-a-pet/bst-02/r3/lineup_q34f.png`; phone and ice read `C:/Noctivane/Sandbox/thaw-a-pet/bst-02/r3/lineup_phone.png`.

## Checks (final geometry)

- `node tools/rbx-check.mjs`: PASS (format, lint/types 0/0, compile 456 files, Rojo build).
- `lune run tools/sim/run_specs.luau PetBuilder.spec PetAnim.spec PetAnimAudit.spec SeamLayout.spec`: 50 passed, 0 failed
  (40 parts, Block/Wedge only, z-fight, connected, edge-held, eyes on a forward face and uncovered, size ranges with the
  new `object` row, plan distinctness, symmetry at 1 and 2.6 in every variant, rig groups per family, slime squash volume,
  every zone's seam layout at every species' block size). The first build failed one test (the key bow floated 0.05
  above its shaft), fixed before round 1's final render.
- `lune run tools/sim/run_specs.luau --dom Cnt02.spec IceSilhouette.spec ExhibitSize.spec`: 16 passed, 2 failed, 2 skipped;
  the 2 are the known Cnt02 `--dom` baseline (the sparkle emitter and the trade preview in the stand-in DOM), the same as
  batch A.
- Pet-audit export: 0 of 4 species with unmirrored parts in every round; the six other serpents byte-identical to
  integration-10. Gallery regenerated (`C:/Noctivane/Sandbox/thaw-a-pet/pet-gallery`, 152/152, 0 export failures,
  0 asymmetric species).

Open (Studio batch): the low notes above; the renders approximate Roblox (the bell's neon clapper, the crate's pink gap
in real light).

## 2026-12-12 | BST-02 at e84e99b4

[Astra review at card and 64 px sizes](../qa/dec12-184/gallery/BST-02.png) | [Front, side, back and top](../qa/dec12-184/gallery/views-02.png) | [Audit notes](../qa/dec12-184/README.md)

- **Jarling — pass.** Terracotta vessel with a banded face and distinct lid. Its feet are clearer from the front.
- **Clockwork Centipede — pass.** Top view shows a straight chain and paired legs. Key and antennae hold the silhouette at 64 px.
- **Wandering Bellshrine — pass.** Upturned roof, finial and smiling front read. The four feet and suspended bell are clear across angles, though the clapper is lost in the phone card.
