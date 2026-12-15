# Bestiary 148 batch C: visual review record (BST-03)

The turned woodland: Giltbun, Glintfox, Prismquill, Gildhorn Stag, Lumenbark Bear (Radiant Scar), each next
to its Birch original (Mossbun, Fernfox, Barkquill, Silverbirch Stag, Elderbark Bear). Design and the Hallow
kit: `BESTIARY-148.md`, "BST-03 as built".

Method: `node tools/pet-audit/run.mjs --out C:/Noctivane/Sandbox/thaw-a-pet/bst-03/<round> --ids` the ten
species (every view, variants, phone 64 px, ice silhouette, geometry metrics), and lineups composed by a
scratch script (originals on the top row, infected below: card view q34f, front, side, phone 64 px with
the flat silhouette). Each round was judged by a fresh visual-review subagent (opus, high) that was given
the briefs and the images, not the code. At most three rounds (the batch rule); all three are used, and the
coordinator approved rounds 4 and 5; round 5 was the last allowed round.

## Result after round 5 (final, 2026-12-08)

All six pass the independent blind review of `bst-03/r5-1` (opus, high; brief `build/review-r5.md` in the round-5
worktree, gitignored). Lumenbark Bear and Prismquill pass borderline. No round is left; the open defects below
are the brief for any further pass, which needs an owner or coordinator decision.

| Species | Rarity | Verdict | Open defects (severity: fix suggested by the reviewer) |
|---|---|---|---|
| giltbun | Common | **PASS** | low: the single crown crystal is a pale cone that could read as a small unicorn-horn nub (a short gold wedge tilted back, or none) |
| glintfox | Uncommon | **PASS** | medium (rarity): the smallest and least golden of the five in the card view, the tail crystal behind the body (a bigger or brighter ruff, a small chest or ear-tip crystal, or a wider tail crystal showing beside the body); low: side-on, a white cheek wedge points forwards like a fang (point it back and down, gold not white) |
| prismquill | Rare | **PASS** (borderline) | medium: front and card view, the spines form a symmetric crest with a tall middle spike over the head, a crown or mohawk (move the spine mass back over the coat, drop the tall middle crest spike); medium: side-on, the flank wedges lie flat and read as fangs or plates (stand them up like the back spines, or remove them); low: from the top the spine teeth still read as a stripe, now a gold necktie (break it into separate tips); low: the big cream head and snout lean to a sheep or dog side-on (a shorter snout) |
| gildhorn_stag | Epic | **PASS** | low: from the front the white glowing tines stick out flat at ear height, a hint of wings (tilt the outer tines up 20-30 degrees) |
| lumenbark_bear | Mythic | **PASS** (borderline) | medium: back, side and 3/4 back, the trunk still runs nearly full height from the middle of the back, roots not seen, a stake or staff on the back (start it at the shoulder blades with one or two root blocks); medium: from the front the canopy of four diamonds and white tips is a symmetric cross, a fleur-de-lis or sceptre (the card view reads as a small golden tree; uneven cluster sizes and heights, still mirrored); medium (rarity): the body is still plain honey, the chest gem small and low near the paws in the front view and barely seen in the card view (a bigger gem higher on the chest, gold leaf on the shoulders or a gold belly trim); low: the nub ears read as hollow square loops in the card view (the plan's ear with its inner plate) |
| gilded_slime | Common | **PASS** | low: from the front the crystal cluster is still a symmetric fan with a tall middle spike, a tiara or unicorn horn (3-4 crystals of clearly different heights leaning out at different angles); low: some flecks sit near the jelly's side edges, and from the front one reads as a forehead gem between the eyes (keep the flecks deeper and out of the face zone) |

Previous defects (round 4 -> 5): bear trunk hidden / crown floating FIXED; bear plank trunk PARTLY (narrow, still
nearly full height); bear tall thin body PARTLY (wider base, bigger paws, still a tall column); prismquill coat cap
FIXED; prismquill plank thorns PARTLY; prismquill thorns beside the head PARTLY (smaller, a new crest reads as a
crown); prismquill spine stripe NOT FIXED (gold now); glintfox tail third point FIXED; glintfox ruff sticks PARTLY;
giltbun tiara FIXED; stag antler surfaces FIXED visually; gilded slime fan and edge flecks PARTLY.

Rarity read (reviewer, grandest first): lumenbark_bear, gildhorn_stag, prismquill, giltbun, glintfox. Mythic first
and Epic second hold (the bear mostly by its tree); prismquill is at least as rich as giltbun; glintfox (Uncommon)
still reads a little poorer than giltbun (Common). Slimes: the six are distinct at card, front and phone size; the
gilded slime's cluster is not confused with the crowned slime's ring. Nothing floating, broken, asymmetric or
creepy in any view.

Best images (round 5): lineup `C:/Noctivane/Sandbox/thaw-a-pet/bst-03/r5-1/lineup_q34f.png`, rarity order
`.../r5-1/lineup_rarity.png`, the bear `.../r5-1/sheets/016_lumenbark_bear.png`, the prismquill
`.../r5-1/sheets/014_prismquill.png`.

## Result after round 3 (2026-12-08)

| Species | Rarity | Verdict | Open defects (severity: fix) |
|---|---|---|---|
| giltbun | Common | **PASS** | low: the three crown crystals are even and read as a crown icon from the front (vary heights and lean); low: the nose reads a little like a beak in q34f (Plans/Features, not batch C); low: ear vein touches the ear blade (0.008 share coincident, inset the vein) |
| glintfox | Uncommon | **FAIL** | high: the ice silhouette is still nearly the Fernfox's (outline overlap 0.91): the crystal half must be 1.5-2x wider than the fur, the crossed blades splayed about 35 degrees into a fan, the thorns longer; medium: from the front the tail's centre-line blade rises between the ears as a box with a white triangle (horn or sign: tilt the tail back or to one side, one pale-gold tone); medium: the brow gem reads as a bar from the front and a coin from the side (a small raised diamond lower on the brow); low: the thorns read as paper strips |
| prismquill | Rare | **FAIL** | medium-high: the coat (#664A30) is barely darker than the face (#8A6440), so the terraces merge with the body and the hedgehog read goes (near-black umber like the Barkquill's, rounding over the shoulders behind the ears); medium-high: from the top and at card size the thorns read as a straw fringe (7-9 wider thorns in three clearly different sizes, fanned with different yaw, not parallel rows); medium: the terraces read as stacked boxes (bevelled overhanging steps narrowing to the tail); low: eye contrast 3.2:1 |
| gildhorn_stag | Epic | **PASS** | medium: the three flank spots in a row read as stickers or tally marks (an uneven cluster of three sizes, raised, or one thin vein); medium: in q34f beams with alternating tines read as lightning bolts (tines forking at a shallower angle); medium: from the side the beam is an even-width plank (a blade is flat: its taper shows only from the front); low: blade halves and tines touch (0.046 / 0.008 share coincident, an edge-adjacency artefact of the metric's 0.01 sampling, no overlapping faces) |
| lumenbark_bear | Mythic | **FAIL** | high: the sapling does not read at card size: the crown glow washes the seven leaf cubes into a white cloud (glow on 3-4 leaves, pale gold on the rest) and the trunk is hidden behind the head; high: from the side the trunk is a flat angular bracket far behind the back (a handle or scythe): keep it close to the spine (within about 0.5 stud), a gentle curve back, up and forwards; medium: the shoulder thorns stick out low in q34f like a tusk in the paw (raise the pads against the head's brim, thorns up and out at about 45 degrees); medium: tall framed ears and a cream coat read as a bunny or dog, close to the Giltbun (rounder, shorter bear ears, warmer honey, broader muzzle) |

Family: every pair reads as related and the cream, gold and crystal palette is coherent, but grandeur does not
rise with rarity yet: on screen stag (Epic) > giltbun (Common) > bear (Mythic) > prismquill (Rare) and
glintfox (Uncommon). Three of five fail after the three allowed rounds; another round needs an owner or
coordinator decision. The fix list above is the brief for it.

Best images (round 3):

- Lineup: `C:/Noctivane/Sandbox/thaw-a-pet/bst-03/r3/lineup_q34f.png`
- Close-up, best resolved: `C:/Noctivane/Sandbox/thaw-a-pet/bst-03/r3/renders/gildhorn_stag/q34f.png`
- Close-up, main open defect: `C:/Noctivane/Sandbox/thaw-a-pet/bst-03/r3/renders/lumenbark_bear/left.png`
- Per species, every view: `C:/Noctivane/Sandbox/thaw-a-pet/bst-03/r3/sheets/006_giltbun.png` ...
  `010_lumenbark_bear.png` (originals `001`-`005`); lineups `lineup_front.png`, `lineup_side.png`,
  `lineup_phone.png`.

## Round 4 (2026-12-08, branch `fix/bst-03-infected-r4`, coordinator-approved, at most two more rounds)

Brief: the round-3 fix list for the three failing species, Giltbun and Gildhorn Stag kept passing (unchanged
code), the rarity read (Mythic bear grandest, Epic stag second, Uncommon/Rare at least as rich as the Common
Giltbun), and the Gilded Slime switched to Hallow's crystal (only its crystal pieces). Renders
`C:/Noctivane/Sandbox/thaw-a-pet/bst-03/r4-1` (the ten species and the six slimes; dev iterations `r4-dev1` ...
`r4-dev7` are scratch).

What changed (round 3 -> 4):

- Glintfox: `ears = "huge"` (a fennec's big ears instead of the Fernfox's pointy ones); a crystal ruff on each
  cheek (`crystal_ruff`, a fan of three thorns, pale, gold and glowing, sweeping out and back); the tail a short fur root held out behind with a
  fan of three blades in its upright plane, about twice the fur's width, held low so the head hides it from
  the front (the horn between the ears is gone); the forehead gem removed. Silhouette overlap with the Fernfox
  0.91 -> 0.63.
- Prismquill: a cream head (`paleHead`, `hs` 1.05 -> 0.92) and a warm honey body against one dark umber dome of
  coat (no terraces) as tall as and much wider than the head; nine thorns become three clear rows: a front crest
  of three forward-facing blades, then middle and back rows of a fat spine tooth (the middle one glowing)
  between two flank blades. Overlap with the Barkquill 0.82 -> 0.73.
- Lumenbark Bear: warm honey `#DDB57A` with a cream muzzle, belly and paws; low `nub` ears; a heavier body
  (`bw` 1.3, `bh` 1.05) and big feet (`feet` 1.3); the sapling rooted in a bark mound sunk into the upper back
  (two roots), the trunk standing straight up close behind the head (no bend behind the back) and thicker;
  the crown five leaf crystals in two saturated golds, not neon, with three glowing tips; shoulder thorns
  removed. Overlap with the Giltbun 0.68 -> 0.62.
- Gilded Slime: Hallow's blade in the middle and a glowing shard each side instead of the square prism crystals.

Geometry (`bst-03/r4-1`): parts giltbun 37, glintfox 37, prismquill 35, gildhorn_stag 37, lumenbark_bear 36,
gilded_slime 26 (of 40); nothing floating; nothing hidden (the slimes' SlimeHeart behind the glass is the
family baseline); coincident surfaces only giltbun's EarVein~EarCrystal (0.002) and the stag's antler halves
(unchanged since round 3); export 0 failures, 0 of 16 species with unmirrored parts.

**Verdict (independent blind review of `bst-03/r4-1`, held after the round; findings as passed on by the
coordinator):**

| Species | Verdict | Open defects (severity: fix) |
|---|---|---|
| giltbun | PASS | low: the three crystals between the ears read as a tiara (one small crystal or none) |
| glintfox | PASS | medium: in the card view and the silhouette the tail crystal rises to ear height like a third point (lower the tail about 15 degrees or shorten the brush); low: the cheek ruff wedges read as whiskers or sticks side-on (splay back, shorter); rarity: make it clearly at least as rich as the Common Giltbun (slightly bigger, or more gold at legs or chest) |
| prismquill | PASS (borderline) | medium: side view, two thorns lie flat or diagonal like planks (stand them up 45-60 degrees, shorter); medium: front view, the big yellow thorns beside the head read as ears or wings (move them behind the head line); medium: the dark coat is only a thin cap and the mid-brown body below reads as a sheep or a dog with spikes (coat over back and sides down to the legs); low: a cream spine stripe from the top (remove) |
| gildhorn_stag | PASS | low: four coincident antler surfaces (offset about 0.02 stud) |
| lumenbark_bear | **FAIL** | high: the front and card views hide the trunk, so the gold leaf cluster floats above the head like a crown or a sun badge (show a short trunk above the head); medium-high: back and side, the trunk is a flat full-height slab like a plank or a backpack (a narrow, slightly tapered trunk from the upper back with one or two root blocks); medium: the body is tall and thin with small paws, silhouette 0.71 against the Mossbun and 0.62 against the Giltbun (wider body, lower head, bigger paws); as the Mythic it must be clearly the grandest of the five by body richness, not crown size, ahead of the Epic stag |
| gilded_slime | PASS | low: the three-spike fan reads as a crown or a unicorn horn (vary heights and tilts); low: the flecks look like tabs on the edges (set them inside the jelly); its golden variant is close to its normal colour (dE 8.8; the variant tint is global, not per species, so left as is) |

## Round 5 (2026-12-08, branch `fix/bst-03-infected-r5`, the last allowed round)

Brief: the round-4 verdict above; every passing species kept passing. Renders `C:/Noctivane/Sandbox/thaw-a-pet/bst-03/r5-1`
(the ten species and the six slimes, lineups by `build/lineup.py`; dev iterations `r5-dev1` ... `r5-dev8` are
scratch).

What changed (round 4 -> 5):

- Lumenbark Bear: a wider, lower body (`bw` 1.3 -> 1.8, `bh` 1.05 -> 0.88, so the head sits lower) and bigger feet
  (`feet` 1.3 -> 1.7). The sitter plan seats the arm's root inside the body only for some proportions (the
  PetAnimAudit pierce limit, 0.02 of the height): `bw` 1.45-1.7 with `bh` 0.86-0.96 poked the arm out by 0.020-0.026,
  `bw` 1.8 with `bh` 0.88 or 0.92 and `bw` 1.65 with `bh` 0.98 pass AUD-1 and AUD-2. The bark mound is gone: a narrow trunk, deeper than wide and a little thinner at the top,
  rises from the upper back between two short roots, leans on the back of the head and goes on 0.6 stud past
  its top to a fork, so the trunk shows between the ears from the front; a leader and two branches each end in
  a gold leaf crystal with a small glowing tip on top (tips pointing up, not out), the side leaves a little
  forward so the crown has depth from the side. Body richness: big honey forepaws on the tummy with gold claws
  and a glowing gem on the chest. Parts 36 -> 38 of 40.
- Prismquill: the coat reaches from inside the back of the head down the flanks to the legs, on a dark brown
  body (`#A47A4E` -> `#6E4C30`); three gold teeth stand up about 63 degrees along the spine (no cream or glowing
  tooth, so no stripe from above); the flank blades that faced the front became three thorns a side over the whole
  flank, narrow, standing up and leaning only a little out, their triangles seen from the side and above and
  edge-on from the front (the middle pair glows); the side crest blades lean out less. Parts 35 -> 34.
- Glintfox: the whole tail tipped 15 degrees down and the brush shortened (top blade 1.08 -> 0.92, long blade
  2.0 -> 1.8); the cheek ruff shorter, wider at the root, swept further back and gold instead of cream; tall
  gold socks instead of thin cuffs; recipe scale 0.95 -> 1.0.
- Giltbun: one small squat crystal on the crown instead of three. Parts 37 -> 35.
- Gildhorn Stag: the antler blade's outer half a step thicker (`Hallow.blade` option `stagger`), so the halves'
  front and back faces no longer lie level.
- Gilded Slime: a crystal cluster instead of a fan (a tall blade leaning back, a pair of deep-gold shards behind
  it leaning out and back, a pair of small glowing chips low in front leaning well out); the flecks are small
  glowing crystal cubes floating inside the jelly, clear of the heart, instead of patches on the shell.

Geometry (`bst-03/r5-1`): parts giltbun 35, glintfox 37, prismquill 34, gildhorn_stag 37, lumenbark_bear 38,
gilded_slime 28 (of 40); nothing floating; export 0 failures, 0 of 16 species with unmirrored parts. Coincident
surfaces: giltbun's EarVein~EarCrystal 0.002 (unchanged) and the stag's Antler~Antler2 0.049 st2 (0.098 in round 4).
The stag's remainder is a metric artefact: near the apex of the long thin blade the inner half's axis face, which
the outer half covers, and the outer half's slope meet at under 8 degrees within the metric's 0.01 stud; the
level front and back faces are gone. Hidden: the gilded slime's heart and flecks behind the see-through jelly
(the metric treats glass as opaque; the family baseline). Silhouette overlap with the original: glintfox 0.63,
prismquill 0.76 (0.73 in round 4: the flank thorns no longer stick out sideways), lumenbark_bear 0.69 against the
Elderbark, 0.65 against the Mossbun (0.71 in round 4) and 0.58 against the Giltbun (0.62). The bear is 3.65 x 5.91
x 3.24 studs (5.57 tall in round 4: the visible trunk adds height, the lower body takes some back).

Checks (final code): `lune run tools/sim/run_specs.luau PetBuilder.spec PetAnim.spec PetAnimAudit.spec
SeamLayout.spec` 50 passed, 0 failed (an earlier run at `bw` 1.65 / `bh` 0.86 failed AUD-1 and AUD-2 on the bear's
arm root, fixed by the proportions above); `--dom Cnt02.spec IceSilhouette.spec ExhibitSize.spec` 16 passed, 2
failed (the two known Cnt02 failures: the AC1 build badge and the trade preview's nil arithmetic), 2 skipped;
`node tools/rbx-check.mjs` PASS.

**Verdict:** all six PASS (bear and prismquill borderline); see "Result after round 5" at the top.

## Rounds

| Round | Renders | giltbun | glintfox | prismquill | gildhorn_stag | lumenbark_bear | Main finding |
|---|---|---|---|---|---|---|---|
| 1 | `bst-03/r1` | PASS | FAIL | FAIL | PASS | FAIL | fox tail reads as a recolour, forehead gem as a third eye, leg veins as scratches; prismquill a flat cream slab with sticks; bear sapling a pencil or staff, shoulder crystals at the hip, a pocket-like patch |
| 2 | `bst-03/r2` | FAIL | PASS | FAIL | PASS | FAIL | every Hallow.crystal (an even-width prism with a narrower tip, two-tone) reads as a sharpened pencil; prismquill a tan box of pencils; bear trunk a rod in a socket, crown a puff |
| 3 | `bst-03/r3` | PASS | FAIL | FAIL | PASS | FAIL | tapering blades and thorns fixed the pencil read; see the table above |
| 4 | `bst-03/r4-1` | PASS | PASS | PASS | PASS | FAIL | bear crown floats over the head (hidden trunk), plank trunk, thin body; prismquill borderline (plank thorns, coat cap) |
| 5 | `bst-03/r5-1` | PASS | PASS | PASS (borderline) | PASS | PASS (borderline) | bear trunk shows above the head; open: staff-like trunk side-on, fleur-de-lis canopy, prismquill crown crest, glintfox poorer than giltbun |

What changed between rounds:

- Round 1 to 2: giltbun ear tips as two blades, a crown crystal, a bigger upright tail crystal; glintfox tail
  as a crystal brush with two pairs of shards, gold cuffs at the paws instead of leg veins, the gem moved onto
  the head's top; prismquill ten crystals in three rows on a turned-bark coat; stag antlers longer and wider,
  a glowing chest diamond, three flank spots a side, eyes x1.15; bear sapling with a bend and a crown of six
  leaf cubes, two crystals per shoulder on a bark patch.
- Round 2 to 3: Hallow gained `blade` and `shard` (tapering crystals) and every batch C crystal uses them;
  giltbun ear tips a V of two blades, a three-crystal crown cluster, the ear vein bends toward the blade;
  glintfox brush two crossed blades from mid-tail plus two thorns out of the fur; prismquill three terraces
  of darker coat with 15 thorns leaning back; stag beams as blades with thorn tines, the chest gem flush in a
  cream frame, three fawn spots a side; bear trunk thicker in two bends from a bark mound, seven leaves over
  the head, shoulder pads at the top of the flank with two thorns each.

## Geometry (round 3, `bst-03/r3/metrics.json`)

| Species | Parts | Floating | Hidden | Coincident (share) | Eye at phone 64 px |
|---|---|---|---|---|---|
| giltbun | 37 | 0 | 0 | EarVein~EarCrystal 0.008 (x2) | 4.8-5.2 px |
| glintfox | 33 | 0 | 0 | none | 3.7 px |
| prismquill | 35 | 0 | 0 | none | 4.4-5.5 px |
| gildhorn_stag | 37 | 0 | 0 | Antler halves 0.046 (x2), Antler~Tine 0.006-0.008 | 3.0-3.7 px |
| lumenbark_bear | 39 | 0 | 0 | none | 5.3-6.0 px |

Export: 0 failures, 0 species with unmirrored parts (all five at scale 1, every variant).

## 2026-12-12 | BST-03 at e84e99b4

[Astra review at card and 64 px sizes](../qa/dec12-184/gallery/accepted/framed/BST-03.png) | [Front, side, back and top](../qa/dec12-184/gallery/accepted/framed/views-03.png) | [Audit notes](../qa/dec12-184/README.md)

- **Giltbun — pass.** Twin forked ears, cream coat and upright pose recall Mossbun with a different outline. A tail crystal is clear in profile.
- **Glintfox — pass.** The crystal fan clears the fur and is distinct from Fernfox’s sprig at phone size. All three points separate best in profile.
- **Prismquill — watch.** Fanned flank quills distinguish it from Barkquill and break up the crown shape. The long nose still suggests a small dog from some angles. Retained after the shorter muzzle introduced a 10 Hz animation jump.
- **Gildhorn Stag — pass.** Broad blade antlers and pendant distinguish the pale stag from Silverbirch. The fine tips are faint at phone size.
- **Lumenbark Bear — pass.** A raised branching crystal canopy clearly separates it from Elderbark. The body and rounded muzzle read as a seated bear. Shoulder detail is weak at 64 px.
