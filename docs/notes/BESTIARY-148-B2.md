# Bestiary 148 batch B2: golems and the armoured Scar beasts (BST-04)

Branch `feat/bst-04-golems` from `integration-10` (aaeb330). Offline, no Studio. Spec: `BESTIARY-148.md` §2 (briefs),
§3 (the `golem` plan, the Hallow look), §8 batch B2. Numbers are the Bestiary's after rev 159 (the Mimic Crate
shelved). Decisions marked *owner away* were taken while the owner was away (decided while the owner was away, revisit).

## Design

**`golem` plan** (`PetParts/PlansGolem.luau`, animation family heavy: legged, armed, tailed). An upright golem: two
stumpy post legs on square feet, an optional waist block (`waist`, step share `ws`) under a stepped torso (`bw`, `bh`,
`bd`, bevel `tb`), shoulder blocks sunk into the torso's top corners (`sh`, height `shH`, a stepped stone with
`shStep`), an arm bar hanging clear of the torso to a big square fist (`fist`, paint `fistPaint`, held `fistLift` off
the ground) or, with `hand = "open"`, a palm facing forwards over two short fingers; a small stepped head on the torso's
top (`hs`, `hw`, `hh`). Eye size is `es` (`p.eye` is the bat plan's one-eye flag and failed the eye test). The fists
always clear the feet and stay out from under the torso's lower step, so nothing crosses when the legs and arms swing.
The plan records its frames in `ctx.flags.golem` (type `PlansGolem.Golem`: torso, waist, shoulder, arm ends, fist,
hip, foot, head; left side, the right is the mirror) for the fx.

**Fx** (`PetParts/FxGolem.luau`, loaded by `PetParts/Fx` like the other batch tables; every piece mirrored with
`Kit.pair` or on the centre line).

| # | Species | Recipe | Parts | Size L x H x W | Design line |
|---|---|---|---|---|---|
| 130 | cobble_golem | `golem`, `bw 1.25, bh 0.82, ll 0.6, waist 0.38, fist 1.2, sh 0.95, shH 1.3, shStep 0.2, tb 0.2, es 1.3`, fx `cobble_seams` | 31 | 1.35 x 2.89 x 3.55 | Squat pebble golem: a stepped grey torso on a darker stone waist, stepped dark shoulder stones, short arms to big square fists on the ground, stumpy legs; thin ember neon seams round the neck, the waist and both wrists; cream eye frames and a small smile |
| 131 | ironclad_golem | `golem`, `bw 1.05, bh 1.15, bd 0.95, tb 0.06, ll 1.6, lw 1.15, aw 1.1, fist 1.28, fistPaint "s", fistLift 0.55, hs 1.05, hw 1.15, es 1.05`, fx `ironclad_face`, `ironclad_furnace`, `ironclad_rivets`, `ironclad_chimneys`, `ironclad_backplate` | 39 | 1.58 x 3.49 x 3.75 | Tall dark iron golem: a light face plate with eyes in cream frames and a dark smile on it; a furnace on the belly (dark firebox, glowing fire, grate bars, a hood); two chest rivets; big light-grey fists held off the ground; a short thick chimney with a cap on each shoulder, a smoke cube resting on its mouth; a lighter plate on its back |
| 143 | shardling | `quad`, `bl 1.08, bh 0.82, hs 0.84, ll 0.45`, no ears, snout, belly or tail, fx `shardling_core`, `shardling_crystals`, `shardling_ears` | 23 | 3.24 x 2.78 x 1.64 | Little quartz critter: a clear stepped quartz body (0.6, its inner box 0.82 transparent) round a big glowing amber heart cube, head and legs a lightly see-through quartz (0.25), dark eyes in cream frames, two crystal-wedge ears, three gold Hallow blades stepping down its back (the first glowing) |
| 147 | radiant_sentinel | `golem`, `bw 1.12, bh 1.25, bd 0.95, waist 0.3, ws 0, ll 1.7, lw 1.1, aw 1.05, sh 1.3, hand "open", fist 1.2, fistLift 0.8, hs 1.1, hh 1.15, es 1.3`, fx `sentinel_helm`, `sentinel_core`, `sentinel_crystals` | 37 | 1.42 x 4.97 x 3.70 | Tall pale-stone guardian: a stepped helm (a gold band round the top of the head, a narrower stone step, a gold crest wedge), warm eyes in cream frames and a small smile, a big gold-framed glowing heart on the chest, broad shoulder plates each growing a short wide glowing Hallow crystal, open hands (palm over two fingers) hanging at its thighs |
| 149 | shieldhorn | `quad`, `bw 1.55, bh 0.9, bl 1.25, hs 1.2, legD 0.8, ll 0.42`, no ears, snout, belly or tail, fx `shieldhorn_beak` (the face), `shieldhorn_frill`, `shieldhorn_horns`, `shieldhorn_plates` | 32 | 5.38 x 4.75 x 3.38 | Little horned-frill beast (round 4 build): brown hide body on thick posts, a big head with eyes in cream frames, a short plain hide snout with a short ivory nose horn near its tip, two long ivory brow horns from the top of the head over the eyes pointing forwards and a little up; a tall shield frill standing almost upright behind and above the head, its outline stepped round (each colour three slabs edge to edge, so from the side one flat slab): a pale stone face set into a gold rim one step bigger, three ivory knobs on its top, a glowing gem above the head; a pale stone neck guard sloping from the frill's back onto the back with a glowing crystal wedge on it, a second crystal on the rump, a short stone tail |

Brief deviations, each on purpose:

- **Ironclad: the smoke puff rests on the chimney's cap**, not detached (nothing floats). The fists are in the face
  plate's light grey and held 0.55 off the ground (round 1: plain dark arm pillars to the ground had no readable fists
  and matched the Cobble Golem).
- **Sentinel: no gold arm veins.** Round 2 found them hairline strips lost at phone size, and the Sanctum part budget
  (below) needed the parts; the gold is the helm band, the crest and the heart's frame. The heart glows `#FFD76A`, not
  `#FFF1B8` (that pale neon rendered white). The eye frames are cream, not gold (gold frames joined the gold band into a
  visor). *Owner away.*
- **Shardling: the heart is amber `#FFAA2E`**, not `#FFD86A` (seen through the quartz it read as a pale cream panel);
  head and legs are lightly see-through too, so the critter is one material; the ears are crystal wedges (not in the
  brief; without them the big white head read as a plain cube). *Owner away.*
- **Shieldhorn: hide `#A0825C`**, not `#B89A6E` (round 2: tan hide and a cream muzzle read as a lion or bear beside the
  Guardian Lion Pup `#E0B070`); the frill stands almost upright and rises above the head (round 1: a board leaning back
  from the head read as an open chest lid from behind; round 2: a plate centred on the head read as a mane); a pale
  stone neck guard and two single-wedge spine crystals instead of the brief's armour plates and plated tail (the
  Sanctum part budget). No beak since round 4 (not in the brief; round 3's ivory beak wedge read as a tooth or a fang,
  and a flush ivory tip on the snout read as a cream muzzle in the round 4 dev renders). *Owner away.*
- **Part counts** above the brief's "about": Cobble 31 (about 22: stepped shoulder stones and the seams), Ironclad 39
  (about 32), Shardling 23 (about 18). Sentinel 37 (about 34) and Shieldhorn 32 (about 36) are near it.

**Sanctum part budget (`IceSilhouette.spec`, GAME_SPEC §13).** A zone's 36 blocks of its own species may average at
most 1,250 parts. With the round 2 builds (Sentinel 40, Shieldhorn 37, Shardling 25) the Sanctum averaged 1,260 and the
test failed; round 3 cut 10 parts across the three (37, 32, 23): **1,246 of 1,250**, so the Sanctum has about 2 parts of
headroom in total (its 26 species may sum to 798 parts; they sum to 796). Any later Sanctum species or part added must
cut elsewhere or revise §13. Forge: 1,202.

**Outside the owned files (one line):** `tests/PetBuilder.spec.luau` RANGES gains `golem = { h 2.2-6.0, l 1.2-4.0,
w 2.2-5.0 }` (upright golems are wide at the fists and shallow), beside `object`.

## Visual audit

Renders: `node tools/pet-audit/run.mjs --out C:/Noctivane/Sandbox/thaw-a-pet/bst-04/<round> --ids` the five plus their
look-alikes: forge_golem_pup (the young golem), the Scar's guardian_lion_pup, templeback, sphinx_cat, dawnmane_qilin,
glintfox, and drillhorn and anvil_bull (horned quads elsewhere). Each round folder holds the sheets (`sheets/008-012_*.png`:
eight views, card view, variants, phone 64 px x3 and actual, silhouette, measured notes), `grid_views.png` (the five;
rows front, 3/4 front, right, left, back, 3/4 back, top), `lineup_q34f/front/side.png` (the five),
`lineup_phone.png` (64 px x3 and black silhouettes = the ice read), and the family lineups
`family_golems_lineup_{q34f,front,side,phone}.png` (pup + three golems) and `family_scar_lineup_*.png` (shardling,
shieldhorn and seven relatives). Lineups are composed by a scratch script (not committed). Each round was judged blind by
one fresh opus/high reviewer given only the images and the briefs.

| Round | Folder | Change before it |
|---|---|---|
| 1 | `bst-04/r1` | first build after dev renders `dev1`-`dev4` (feet apart from the fists, 40-part cap, Shardling length in the quad range, Ironclad's smile on its face plate, pebble patches removed, stepped Cobble shoulders) |
| 2 | `bst-04/r2` | Cobble: cream eye frames, squatter and wider, bigger fists. Ironclad: big light fists held off the ground, short thick chimneys set back with one smoke cube, a back plate. Sentinel: helm band at the top, cream-framed eyes and a smile, open hands as a palm over two fingers, warmer heart, taller head. Shardling: clearer body, a bigger amber heart, quartz head and legs, back crystals moved back. Shieldhorn: frill thick, almost upright, ivory knobs, a neck guard wedge, narrower plates |
| 3 | `bst-04/r3` | Sanctum budget (-10 parts). Cobble: narrower eye frames, smile up off the neck seam. Ironclad: narrower eye frames. Sentinel: one-wedge crest, no arm veins, shorter wider crystals, hands at the thighs. Shardling: crystal-wedge ears, gold back crystals, heart further back. Shieldhorn: rebuilt face (hide snout, ivory beak, nose horn), long forward brow horns from the head's top corners, cream eye frames, darker hide, a bigger head, a taller frill above the head, two crystal wedges, a stone tail |
| 4 | `bst-04/r4` | Shieldhorn only (branch `feat/bst-04-shieldhorn-r4`, from integration-10 9ec41a5): the beak removed (the hide snout ends plain, the nose horn moved to near its tip); the frill rebuilt as a stepped outline of three edge-to-edge slabs per colour (a wide middle, a narrower one above and below; the stone's lower one left out, it sits behind the head) with the stone face 0.05 proud of the gold rim and its back inside it, so each colour is one flat slab from the side; brow horns from the head's top over the eyes pointing mostly forwards (up 0.4, forwards 0.91, out 0.06; were up 0.45, forwards 0.8, out 0.28 from the outer corners) with their flat back down. Dev renders `bst-04/r4fast/vA`-`vD`: one plain rectangle per colour read as a framed picture; horns spread outwards crossed the frill again from the front; a flush ivory snout tip read as a cream muzzle |

**Verdicts per round** (independent reviewer; a FAIL needs one high or two medium defects):

| Species | Round 1 | Round 2 | Round 3 | Round 4 | Of record |
|---|---|---|---|---|---|
| cobble_golem | PASS | PASS (borderline) | PASS | - | **PASS** (r3 build) |
| ironclad_golem | FAIL: no square fists; chimneys and stacked smoke read as raised arms | PASS | FAIL: cream eye frames gone (the r3 narrowing hid them behind the lifted eyes); face plate strip reads as a muzzle | - | **PASS** (r2 build, restored exactly: the r2 and final pet-audit dumps are identical in every variant) |
| radiant_sentinel | FAIL (high): dark mask joining the eyes with a W band under them | PASS | PASS | - | **PASS** (r3 build) |
| shardling | FAIL (high): gold core hidden in every view; opaque head on a vanishing body | PASS | PASS | - | **PASS** (r3 build) |
| shieldhorn | FAIL: frill a lid from behind; too close to the Guardian Lion Pup | FAIL: reads as a lion or bear at card size; horns do not read | FAIL: the ivory beak reads as buck teeth or a fang; the crossed frill slabs show as staggered slats from the side; brow horns cross the frill as an X from the front | NOT JUDGED BLIND: the round's reviewer could not start (the session's 5-agent limit was full); implementer self-check only, below | **open, awaiting the blind review** (r4 build) |

Open low notes of the passing four (round 3, or round 2 for the Ironclad): Cobble flat front to back (1.35 deep), its
torso slab hides the head's lower edge in the card view, a dark gap under the torso's front edge, closest silhouette the
Ironclad (IoU 0.76); Ironclad smoke cubes read as caps, the far eye frame hangs past the head edge in the card view, no
neck step; Sentinel shoulder crystals read as horns at phone size, cream frames faint on pale stone, heart glow modest;
Shardling internal core boxes show through the glass as muddy stacked boxes (check in Studio: Roblox glass differs), the
core reads peach more than amber at card size, the first back crystal stands between the ears from the front.

Shieldhorn's fixes written after round 3: a small ivory beak block flush on the end of the snout (no wedge hanging under
it); the frill as one slab with a flush rim (no crossed-slab steps seen from the side); brow horns angled further
forwards so they come from the head, not across the frill. Round 4 made the second and third as written and replaced the
first: a flush ivory snout tip read as a cream muzzle (the round 2 lion/bear read), so the snout ends plain.

Round 4 self-check (implementer, not blind; sheet `bst-04/r4/sheets/012_shieldhorn.png`): side views show the frill as
one gold slab with a thin stone front, no slats; front view a stepped gold-rimmed stone frill, the gem and three knobs
above the head, no horn crossing it; card view reads as a little triceratops (frill, two long forward brow horns, nose
horn); back a gold stepped shield over the neck guard. Risk for the blind review: from straight in front the brow horns
are end-on, so they show as two small grey stubs over the eye frames (brows or ears?); no mouth (as in rounds 1-3).
Closest silhouettes drillhorn 0.645, templeback 0.639, shardling 0.622 (r3: forge_golem_pup 0.656).

Round 4 Shieldhorn images: sheet `C:/Noctivane/Sandbox/thaw-a-pet/bst-04/r4/sheets/012_shieldhorn.png`; Scar family
lineups `C:/Noctivane/Sandbox/thaw-a-pet/bst-04/r4/family_scar_lineup_{q34f,front,side,phone}.png`. The r3 images below
show the r3 Shieldhorn.

Best images (final builds): five-species grid `C:/Noctivane/Sandbox/thaw-a-pet/bst-04/final/grid_views.png`; card
lineup `C:/Noctivane/Sandbox/thaw-a-pet/bst-04/final/lineup_q34f.png`; phone and ice read
`C:/Noctivane/Sandbox/thaw-a-pet/bst-04/final/lineup_phone.png`; families
`C:/Noctivane/Sandbox/thaw-a-pet/bst-04/final/family_golems_lineup_q34f.png` and
`C:/Noctivane/Sandbox/thaw-a-pet/bst-04/final/family_scar_lineup_q34f.png`; sheets
`C:/Noctivane/Sandbox/thaw-a-pet/bst-04/final/sheets/008-012_*.png`.

## Checks (final geometry)

- `node tools/rbx-check.mjs`: PASS (format, lint/types 0/0, compile 467 files, Rojo build).
- `lune run tools/sim/run_specs.luau PetBuilder.spec PetAnim.spec PetAnimAudit.spec SeamLayout.spec`: 50 passed, 0 failed
  (40 parts, Block/Wedge only, z-fight, connected, eyes on a forward face and uncovered, size ranges with the new `golem`
  row, symmetry at 1 and 2.6 in every variant, rig groups and limb crossing per family, the animation audit, every
  zone's seam layout). Fixed on the way: `p.eye` (the bat plan's one-eye flag) renamed `es`; the nose horn coplanar with
  the muzzle.
- `lune run tools/sim/run_specs.luau --dom Cnt02.spec IceSilhouette.spec ExhibitSize.spec`: 16 passed, 2 failed,
  2 skipped; the 2 are the known Cnt02 `--dom` baseline. IceSilhouette failed on the round 2 builds (Sanctum 1,260 of
  1,250) and passes since round 3.
- Pet-audit (final): all five export with no floating, hidden-by-geometry, below-ground, unpaired or coincident parts and
  0 unmirrored species. Pass-throughs left are a stepped mass's own two boxes (Cobble's shoulder stone, the frill's
  crossed slabs and rim) and a gem's glow in its rim; the Shardling's heart is "hidden" only in the opaque id pass (it
  sits inside the glass by design, like the slimes' hearts). Eyes 4.1-5.4 px at phone 64. Gallery regenerated
  (`--out C:/Noctivane/Sandbox/thaw-a-pet/pet-gallery-work --steps export,gallery`: 151/151 images in
  `C:/Noctivane/Sandbox/thaw-a-pet/pet-gallery`, 0 export failures, 0 asymmetric species).

Round 4 checks (branch `feat/bst-04-shieldhorn-r4`, Shieldhorn plus the Pearl Leviathan face, see
`EMBER-EXHIBIT-JAW.md`): `node tools/rbx-check.mjs` PASS (format, lint/types 0/0, compile 471 files, Rojo build; the
worktree needed the git-ignored `ServerPackages` copied in); `lune run tools/sim/run_specs.luau PetBuilder.spec
PetAnim.spec PetAnimAudit.spec SeamLayout.spec` 50 passed, 0 failed; `--dom IceSilhouette.spec ExhibitSize.spec` 7
passed, 0 failed (Sanctum 1,246.2 of 1,250 unchanged, Shieldhorn 32 parts; Coral 963.5). Pet-audit `bst-04/r4`: 13
species, 0 export failures, 0 unmirrored species; Shieldhorn 0 floating, hidden, below-ground, unpaired or coincident
parts, pass-throughs only HeadCore/Head (a stepped mass) and the gem's glow; eyes 4.9 px at phone 64.

Open (Studio batch): the Shieldhorn's blind review (round 4 build); the low notes; the renders approximate Roblox (glass layering of the
Shardling, the neon hearts and seams in real light).

## 2026-12-12 | BST-04 at e84e99b4

[Astra review at card and 64 px sizes](../qa/dec12-184/gallery/BST-04.png) | [Front, side, back and top](../qa/dec12-184/gallery/views-04.png) | [Audit notes](../qa/dec12-184/README.md)

- **Cobble Golem — pass.** Broad stance, low fists, small head and lit seams echo the Pup's ember joints.
- **Ironclad Golem — pass.** Shoulder stacks, furnace bars and heavy fists make the upright iron body recognizable.
- **Radiant Sentinel — pass.** Tall helm, shoulders and diamond core give the pale guardian its own outline.
- **Shieldhorn — pass.** Low armored animal with stepped rim, gem, two brow horns and one nose horn. The nose horn nearly vanishes on the phone.
- **Shardling — watch.** Dark eyes, golden spines and core read, but the transparent legs blend into the floor at phone size.
