# Bestiary 148 batch D: plants and spirits (BST-05)

Branch `feat/bst-05-spirits` from `integration-10` (02e3aa2), offline (no Studio). Five species get
their own builds in place of the BST-00 placeholders: three forms of the `plant` plan
(`PetParts/PlansPlant.luau`), the `spirit` plan's wisp (`PetParts/PlansSpirit.luau`) and the Mist
Steed on the `quad` plan with its own head, mane, tail and hooves (`PetParts/FxSpirit.luau`). Only the
recipe fields `plan`, `c`, `p` and `fx` of the "-- rev 148 batch D" block in `Config/Pets.luau`
changed; names, rarity, size, numbers, text, talents, conditions and areas are untouched.

**Status: three species pass the independent judge (sproutling, capling, snapbloom); the
Will-o'-Wisp and the Mist Steed fail after the three judged rounds the batch allows, and again after
the four judged rounds of the follow-up art rounds (BST-05/06 rounds 4 to 7, branch
`fix/bst-05-06-r4`, see "Follow-up art rounds" below). By owner decision a pet still failing after
round 7 is accepted as open.** Their builds are committed (all checks green) but still need art work
before they ship; see "Open" below.

## Design (final geometry: plants r5; wisp follow-up round 7; steed follow-up round 4)

| # | Species | Plan / form | Palette (b, s, a) | fx | Parts | Design line |
|---|---|---|---|---|---|---|
| 122 | sproutling | plant / `seed` | tan `#C9A26B`, cream `#F2E3C4`, leaf `#7CC15A` | `soft_blush` | 26 | Stepped tan seed with a cream belly patch, a stepped crown, a short stem and two leaves in a V; three short stubby root toes a side on a little foot slab, face and blush on the seed front |
| 129 | will_o_wisp | spirit / `wisp` | pale teal `#9FF5E6`, deep teal `#4FC7C0`, glow `#2FE0CC` | `soft_blush` | 26 | Matte pale-teal body block with the face (1.6 x 1.16 x 1.36), its underside sloped on all four sides into a flat bottom and its top by a low slope on all four sides into the flame's foot (the hip corners a low step; Block/Wedge only); one glowing flame leaning back: a foot filling the top, a wedge as wide as the top rising from its front edge to the back and a narrower wedge tip leaning back 22 degrees from its back edge; a deep-teal tail from under the body curling out to the pet's right (one-sided, `tail_side`) to a big glowing tip on the ground beside the body; big eyes high on the face, small smile, blush beside the eyes' lower corners (`ctx.flags.blushX` / `blushY`); no legs |
| 135 | capling | plant / `mushroom` | cream `#EDE1C8`, raspberry `#C04A6A`, spots `#F4E8D0` | `soft_blush` | 22 | Stout cream stem body on a foot slab and two root feet, face under the brim; a wide raspberry cap with deep bevels and a smaller dome on top, pale pink gills under the brim, cream spots on the dome top and on the brim's top either side |
| 136 | snapbloom | plant / `bloom` | magenta `#E0508A`, green `#4FAA5A`, inner pink `#FFB3C8` | none | 27 | Brown stepped root ball on two root feet, a green stem with two big leaf arms and a green calyx with two sepals; a magenta bud of two petal halves (lower petal tilted down, upper petal = head tilted up) open on a soft-pink inside, no teeth and no mouth part; tulip points along the top (a front-centre gable, a point each side); eyes on the upper petal |
| 141 | mist_steed | quad (bl 0.82, bh 0.95, bw 0.88, ll 1.95, hs 1.25, hw 0.76, hl 1.18, neck 1.15; ears, snout, tail none) | silver-blue `#A9BCD6`, belly `#E6EEF6`, hooves `#5E6F86` | `mist_foal_head`, `mist_mane`, `mist_tail`, `mist_hooves` | 36 | Long-legged silver-blue foal with a big head on a visible neck: a short plain muzzle in the coat colour tapering in one step, slim upright ears (thicker, tilted out); a white mist fringe over the forehead, a mane of three mist puffs of one width (a little wider than the neck) laid along the line from behind the ears to the withers, standing out behind the neck, with a thin aurora-green band along that line just proud of their flanks; a tail of three bigger mist puffs sweeping back and up and curling forward, dark hooves under mist ankle puffs |

Fixed colours (not from the recipe): blush `#F5A3B8`; mist `#FAFCFF` at Transparency 0.06 and
Reflectance 0.05; aurora `#7FE8C0`; root browns `#6B4A2E` / `#563A22`; capling gills `#F3D6CB`.

Deviations from the briefs (§2 of BESTIARY-148.md), each a readability call from the rounds:

- Will-o'-Wisp: no cream eye rims (they read as spectacles on the teal face); the body is matte and
  only the flame tongues and the tail tip glow (an all-neon body rendered as a white blob). The flame
  curls back, not to one side: the symmetry spec requires every pet to mirror left to right, so the
  judge's "step the tip off to one side" fix is not available. The tail is the one deliberate
  asymmetry (follow-up round 6 on): it curls out to the pet's right (`tail_side`), the card camera's
  side, so it shows there.
- Mist Steed: the recipe's `c` is coat, belly and hooves; the mist and the aurora streak are fixed
  colours (Kit's glass finish at 0.35 made the mist vanish on the pale coat). The kit's long snout and
  pointy ears read as a wolf, so `mist_foal_head` builds a muzzle and slim ears instead; a pale muzzle
  end with dark nostrils read as a pig and was dropped.
- Snapbloom: no mouth part; the open bud (pink inside between the petals) is the mouth, so
  `ctx.flags.noMouth` is set.
- Capling: `ctx.flags.hatLine` keeps the eyes under the gills; no spots on the brim's flanks (they
  stuck out past the brim as tabs).

Animation families: plant forms ride the `slime` family (body and head), the wisp the `flyer` family
(`spirit` plan), the steed `quadruped`. The rig seeds from part names (Body, Head, Leg, Tail,
TailPlume); the steed's hooves and ankle puffs are named `Foot` and ride the legs.

Spec change outside the batch's files: `tests/PetBuilder.spec.luau` RANGES gets `plant` and
`spirit` entries (the "sizes are sane per body plan" test indexes RANGES by plan, and these two plans
had no live species before this batch). Batches B1/B2 add their plans on neighbouring lines.

## Visual audit

Renders: `node tools/pet-audit/run.mjs --out C:/Noctivane/Sandbox/thaw-a-pet/bst-05/<round> --ids
<the five + relatives>`. Relatives: moss_bun (Birch sitter), cap_toad, glowcap_slime, fungus_tortoise
(mushroom look-alikes), bubble_jelly, firefly_beetle (floating glow look-alikes), halo_unicorn,
aurora_reindeer (Polar and horse quads). Lineups and ice silhouettes (from the id masks at 64 px) by a
scratch compositor (gitignored `build/bst05/lineup.py`): `grid_views.png` (seven views x five),
`lineup_q34f/front/side.png`, `lineup_phone.png`, `family_{plants,spirit,steed}_lineup_*.png`.

| Round | Folder | Change before it |
|---|---|---|
| dev | `bst-05/dev1`-`dev3` | first builds; sproutling toes shortened (read as spider legs), wisp matte with glow only on tips and no eye rims, capling cap bevels deepened (read as a tiered cake), snapbloom leaves bigger, sepals, tulip gable; steed mist given fixed colours, own foal head |
| r1, r2 (not judged) | `bst-05/r1`, `r2` | wisp flame curls back, side flicks tried and dropped; steed mane bigger, aurora streak a band |
| judge 1 | `bst-05/r3` | steed mane a crest behind the head (round 2: hidden inside head and body), coat deepened |
| judge 2 | `bst-05/r4` | wisp: stepped taper of five blocks (gable tip removed), shoulder tongues; steed: plain muzzle without nostrils, fringe, crest rising behind the ears, bigger curling tail, dark hooves under mist ankle puffs, head narrower and longer; capling flank spots removed |
| judge 3 (final) | `bst-05/r5` | wisp: the pale steps above the face replaced by a crown of glowing tongues; steed: legs 30 % longer, shorter muzzle, crest with a tall two-step puff and the aurora band round it, four tail puffs, mist nearly opaque and brighter, coat deeper |

The judge (a fresh visual-review subagent, opus, high, read-only) could not be spawned for r1 and r2:
the session's concurrent-agent cap (5) was full with the parallel batches; those rounds were checked
by the author only and carry no verdicts.

| Species | Judge 1 (r3) | Judge 2 (r4) | Judge 3 (r5, final) |
|---|---|---|---|
| sproutling | PASS; low: the right leaf edge-on in the card view, shared face template | PASS; low: leaf edge-on, belly patch small (reads a little as a potato) | PASS; low: splayed toes a little like bird claws |
| will_o_wisp | FAIL medium: gable tip reads as an ice crystal or gem; near-cube body with stepped top reads as soft-serve; low: eyes not sleepy, mouth like a moustache | FAIL medium: a wide pale step on the body reads as soft-serve or a lamp; symmetric block stack reads as a pine tree | FAIL medium: square-shouldered cube body reads as an ice cube with a crown; three prongs read as a crown or spiky hair; low: mouth, eyes not sleepy |
| capling | PASS; low: flank spots stick out as tabs, mouth like a moustache | PASS; low: spots tiny at phone size, foot slab a little like a pedestal | PASS; low: tiers a little like a pagoda hat, spots tiny |
| snapbloom | PASS; low: bud a box with three points (cat ears or crown), root ball reads as a pot | PASS; low: same | PASS (borderline); low-medium: in the card view perspective makes one leaf a big square and the other a stick |
| mist_steed | FAIL high: mane and tail nearly invisible; medium: pig snout, near-recolour of halo_unicorn, side mane like a folded wing | FAIL high: mist pale grey on the coat, mane hidden behind the head; medium: streak a glow stick, dog or donkey head, short legs, recolour of halo_unicorn | FAIL high: the tall crest puff with its green band reads from the front as a unicorn horn or a top hat (collides with halo_unicorn); medium: crest a chimney behind a neckless head; mist faint at 64 px |

Every round: no teeth, cracks, menace or floating parts; glow modest; the three plants distinct from
moss_bun, cap_toad, glowcap_slime and fungus_tortoise, the wisp distinct from bubble_jelly,
firefly_beetle and glowcap_slime.

### Follow-up art rounds (BST-05/06, 2026-12-08)

Branch `fix/bst-05-06-r4` (from integration-10 at 431dd70), offline, together with the Orrery
Beetle of batch E (BESTIARY-148-E.md). Four fix and review rounds (4 and 5 on 2026-12-08, 6 and 7
on 2026-12-09; the owner capped the follow-up at round 7), each judged by one fresh visual-review
subagent (opus, high, read-only) given only the renders, the design intent and the earlier misreads
to check. Renders: `C:/Noctivane/Sandbox/thaw-a-pet/bst-05-06/<round>`
(`grid_views.png`, `lineup_phone.png`, `family_{spirit,steed,beetle}_lineup_*.png`,
`renders/<id>/<view>.png`); dev iterations in `bst-05-06/dev1`-`dev29` (not judged; dev7-dev15 are
a round-6 session that ended before judging, kept as WIP commit fb73462: wisp forms B to F, a comet,
a ghost flame, a gumdrop, a candle drop and a face inside an outer flame, all dropped).

| Round | Folder | Change before it |
|---|---|---|
| 4 | `bst-05-06/round4` | wisp: the three prongs replaced by one wide-based glowing flame of four steps leaning back, the core narrowed to 0.76 of the slab, tail swept back; steed: the tall crest puff and its band deleted, neck 0.55 to 1.15, three mane puffs of one width along the line from behind the ears to the withers with a thin aurora band just proud of them, three bigger tail puffs, thicker ears tilted out (40 to 36 parts) |
| 5 | `bst-05-06/round5` | wisp: one body block narrowed by wedges above (into the flame) and below (into the tail), flame of a foot, a front slope, a back step and a wedge tip leaning back (1.5x taller), tail longer behind, blush beside the eyes; shoulder flicks tried in dev6 and dropped (read as horns); steed: neck 1.4, four mist cubes stepping down the neck with an aurora strip on each, tail tip tinted aurora (40 parts) |
| 6 | `bst-05-06/round6` | wisp: body top and underside each sloped on all four sides (`hipSlopes`, the corners a low step), flame foot as wide as the sloped top with round 5's front slope, back step and tip, the tail curling back and out to the right (one-sided `tail_side`), a taller face (1.16) with bigger eyes and the mouth clear of them (26 parts); steed: head 1.0 forward on its neck (new quad option `headF`), coat `#8FA7CB`, the mane a mist strip on the back of the neck along its slope with a deeper puff over its lower half and a tuft on the crown, a thin aurora strip on the forelock, the mist glowing (Neon `#EAF4FF`; 36 parts) |
| 7 | `bst-05-06/round7` | wisp: the top slope low (0.2), the flame one teardrop leaning back (a foot, a wedge as wide as the top rising to the back, a narrower tip wedge leaning back 22 degrees), the tail a sweep of three blocks out to the right ending in a big glowing tip beside the body (26 parts); a two-wedge pointed tip tried in dev26 and dropped (a flag from the side); steed: neck steeper and shorter (`headF` 0.2), the mane two thin plates flush on the back of the neck, the tail drooping back and down, ears thicker (36 parts) |

| Species | Round 4 | Round 5 |
|---|---|---|
| will_o_wisp | FAIL high: stepped glowing tiers on a box body read as a soft-serve swirl or a cone hat on a cube, a pale shelf under the flame; medium: tail hidden under the body (sits, not floats); low: blush tabs at the lower corners | FAIL medium: slopes only left and right make a gable roof, a milk carton or little house with a teal mohawk in the card view, a flat-sided box from the side; medium: tail hidden behind the body, the two under-wedge corners read as stubby feet; low: flame edges hard, glow weak against the pale body |
| mist_steed | FAIL medium (borderline, card view fine): from the side a tall white column behind the head reads as a chimney and the diagonal green band as a glow stick or folded wing; neck mostly hidden behind the head; low: plain for a Legendary | FAIL high: the four mane cubes stand in a vertical column off the slanted neck with a gap, so the mane floats (chimney or folded wing); medium: mane hidden behind the head in the card view, white on silver-blue low contrast, plain grey foal at phone size, head a little dog-like; low: green tail tip floats near head height |

| Species | Round 6 | Round 7 |
|---|---|---|
| will_o_wisp | FAIL medium: three stacked flame tiers narrowing on the sloped top read as soft-serve or a pine tree on a cube, the whole a bottle from the front; medium: in the card view only the tail's glowing tip shows, the deep-teal block under the body a stubby foot or base; low: the tail steps a staircase from the front | FAIL medium: the flame covers the whole top with a flat front, a leaning cyan cap or cone hat on a cube, a bottle in the front ice read; medium: the top and bottom slopes too small, the body reads as a plain cube ("ice cube with a crown"); low: from the side the tail runs down under the body like a stem (in the card view and at phone size it reads well) |
| mist_steed | FAIL medium: the two mane slabs angled up off the neck read as a folded wing from the side and a white lump behind the head in the card view; medium: the neck long, thin and diagonal (a giraffe), hidden in the card view; low: an ear like an antenna, the upright tail a flag | FAIL medium: the mane in two pieces with a gap (a block behind the ears cut off by the head, a slab down the neck) reads as floating mist cubes; medium: a thin steep neck into the head's bottom-back corner reads as a giraffe or llama; low: ears like ram horns, the forelock a headband, the pale chest an apron |

Closest look-alikes: the wisp glowcap_slime (all four rounds; a body with a glowing cap on top,
distinct by colour, never bubble_jelly); the steed halo_unicorn (distinct by colour, no horn or halo).

Committed geometry (after round 7, the owner's cap): the wisp as judged in round 7; the steed as
judged in round 4. Every wisp round from 5 to 7 has two medium defects and one low; round 7 is the
only one whose tail shows in the card view and at phone size (rounds 5 and 6: hidden or a stub) and
it keeps round 6's body sloped top and bottom (round 5: a gable roof and stub feet), so its two
mediums are proportions (flame size, slope size) rather than missing pieces. The steed's round 4 had
one borderline medium; rounds 5 (a high), 6 and 7 (two mediums each) are worse, so its round-6/7
changes (the quad `headF` option, the deeper coat, the glowing mist, the flat mane, the drooping
tail) were not kept. The export of each is identical to its judged round part for part
(`bst-05-06/final-r7`), and the sproutling and the capling are identical to r5.

### Open (accepted after round 7 by owner decision; reviewers' fixes for a later art round)

- Will-o'-Wisp (round 7 build): make the flame's foot about 50-60 % of the top's width and depth,
  set back from the face, with bare body slope showing all round it, rising to a wedge tip leaning
  back (round 6's stacked narrowing tiers read as soft-serve, so the narrowing needs a form other than
  flat steps); make the top and bottom slopes about twice as big (25-30 % of the body width) so the
  body reads as a soft drop, not a cube; start the tail's curl from the side-back of the body rather
  than straight down from the middle of the underside. Keep: the tail out to the camera's side with a
  big glowing tip (reads in the card view and at phone size), the taller face with the mouth clear of
  the eyes.
- Mist Steed (round 4 build, 36 of 40 parts): its round-4 defects stand (a tall white column behind
  the head reads as a chimney from the side, the diagonal green band as a glow stick or folded wing,
  the neck mostly hidden). Reviewers' fixes from rounds 6 and 7: one continuous mane slab lying flush
  along the back edge of the neck from just behind the ears to the withers, about 1.3x the neck's
  width, with no separate block at the poll; a neck about 1.5x thicker, 30-35 degrees from vertical,
  joined to the middle of the back of the head so the head overlaps its top (a thin neck into the
  head's corner read as a giraffe); straight, upright, tapered ears; the forelock a short tuft over
  the brow with the thin aurora strip. Not faulted in rounds 6 and 7 and worth keeping: glowing white
  mist (Neon `#EAF4FF`), the deeper coat `#8FA7CB`, a tail drooping back and down. The round-6 and
  round-7 steed code was not committed; copies of the judged sources are in
  `C:/Noctivane/Sandbox/thaw-a-pet/bst-05-06/round6/src` and `round7/src` (`FxSpirit.luau`, and
  `Plans.luau` with the quad `headF` option).

## Checks (final geometry)

- `lune run tools/sim/run_specs.luau PetBuilder.spec PetAnim.spec PetAnimAudit.spec SeamLayout.spec`:
  passed 50, failed 0 (also 50/0 on r3; the branch baseline before the batch was 50/0).
- `lune run tools/sim/run_specs.luau --dom Cnt02.spec IceSilhouette.spec ExhibitSize.spec`: passed 16,
  failed 2, skipped 2; the two failures are the known Cnt02 baseline failures under `--dom` (CNT-02-AC1
  build, CNT-02 trade preview), unrelated to pet geometry.
- `node tools/rbx-check.mjs`: PASS (format ok, lint/types 0 errors 0 warnings, compile 456 files, rojo
  build ok).
- Pet audit export (r5, 13 species, 78 models): 0 failures, 0 of 13 species with unmirrored parts.
  Bounds at scale 1: sproutling h 3.54 l 1.61 w 2.19; will_o_wisp h 3.51 l 1.49 w 1.55; capling h 3.04
  l 2.35 w 2.55; snapbloom h 5.19 l 2.01 w 3.07; mist_steed h 6.11 l 5.12 w 1.57 (r5; the follow-up
  round's bounds are below).
- Gallery: `node tools/pet-audit/run.mjs --out C:/Noctivane/Sandbox/thaw-a-pet/pet-gallery-work
  --steps export,gallery`: 152/152 images to `C:/Noctivane/Sandbox/thaw-a-pet/pet-gallery`.
- Follow-up art rounds (final mix: wisp round 5, steed round 4; with the Orrery Beetle of batch E):
  `node tools/rbx-check.mjs --fix` PASS (lint/types 0 errors 0 warnings, compile 456 files, Rojo
  build ok); `run_specs PetBuilder.spec PetAnim.spec PetAnimAudit.spec SeamLayout.spec` 50 passed,
  0 failed (also 50/0 on round 4); `run_specs --dom Cnt02.spec IceSilhouette.spec ExhibitSize.spec`
  16 passed, 2 failed (the known Cnt02 `--dom` baseline), 2 skipped. Pet-audit export
  (`bst-05-06/final`): 0 unmirrored parts, no hidden, floating, coincident or below-ground parts.
  Bounds at scale 1: will_o_wisp h 3.44 l 1.78 w 1.60 (21 parts); mist_steed h 6.10 l 5.29 w 1.57
  (36 parts). The shared gallery (`pet-gallery`) was not regenerated from this branch.
- Follow-up rounds 6 and 7 (final mix: wisp round 7, steed round 4; the Orrery Beetle round 7): `node
  tools/rbx-check.mjs` PASS (format ok, lint/types 0 errors 0 warnings, compile 456 files, Rojo build
  ok); `run_specs PetBuilder.spec PetAnim.spec PetAnimAudit.spec SeamLayout.spec` 50 passed, 0 failed
  (also 50/0 on an interim round-6 state); `run_specs --dom Cnt02.spec IceSilhouette.spec
  ExhibitSize.spec` 16 passed, 2 failed (the known Cnt02 `--dom` baseline), 2 skipped (the same on the
  round-6 state). Pet-audit export (`bst-05-06/final-r7`, 5 species): 0 unmirrored parts (the
  wisp's three tail-curl parts are one-sided `tail_side`), no hidden, floating, coincident or
  below-ground parts; each pet identical part for part to its judged round, the sproutling and the
  capling identical to `bst-05-06/final`. Bounds at scale 1: will_o_wisp h 3.65 l 1.56 w 2.29 (26
  parts); mist_steed h 6.10 l 5.29 w 1.57 (36 parts).
- Not run: Studio (offline batch), phone device checks (deferred, owner decision 2026-12-08).

Follow-up rounds: `C:/Noctivane/Sandbox/thaw-a-pet/bst-05-06/round7/grid_views.png` (the wisp as
committed, column 1), `bst-05-06/round4/grid_views.png` (the steed as committed, column 2), with the
`family_spirit_*` / `family_steed_*` lineups and `lineup_phone.png` in each folder; the final mix's
renders and audit in `bst-05-06/final-r7`.

Best images (r5): `C:/Noctivane/Sandbox/thaw-a-pet/bst-05/r5/lineup_q34f.png` (card lineup),
`r5/grid_views.png` (all views), `r5/lineup_phone.png` (phone scale and ice silhouettes),
`r5/family_*_lineup_q34f.png`. Gallery: `C:/Noctivane/Sandbox/thaw-a-pet/pet-gallery`.

## 2026-12-12 | BST-05 at e84e99b4

[Astra review at card and 64 px sizes](../qa/dec12-184/gallery/BST-05.png) | [Front, side, back and top](../qa/dec12-184/gallery/views-05.png) | [Audit notes](../qa/dec12-184/README.md)

- **Sproutling — pass.** Distinct seed with two splayed leaves, root toes and a smile. One leaf turns edge-on in the card.
- **Will-o'-Wisp — pass.** Connected stepped tail ends at the base, with a swept flame above and no feet. The icon compresses to a wedge.
- **Capling — pass.** Wide spotted cap, clear eyes under the brim and brown feet survive both sizes.
- **Snapbloom — watch.** Green stem, leaf arms and toothless pink opening read well. Top petals have angular tips.
- **Mist Steed — watch.** Clear foal profile. White mist blends with the pale background and I cannot identify the green streak. Tail is strongest in profile.
