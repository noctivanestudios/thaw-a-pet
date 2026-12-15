# Bestiary 148 batch E: the critters (BST-06)

Branch `feat/bst-06-critters` from `integration-10` (02e3aa2). Offline, no Studio. Spec: `BESTIARY-148.md` §2 (briefs),
§3, §8 batch E. Files: Pets block "-- rev 148 batch E" (plan, c, p, fx only), `PetParts/FxCritter.luau` (every identity
piece; fx ids `queen_`, `scarab_`, `angler_`, `pika_`, `orrery_`, `watchcat_`), `Plans.insect` (new options, off by
default).

## Design

`Plans.insect` options (every existing insect builds exactly as before: the pet-audit export of amber_beetle,
bellows_beetle, firefly_beetle, night_moth and starlight_moth is byte-identical before and after):

- `bee`: a plush bee body (stepped body, two stripes, a cream thorax ruff, a round head, six legs, glass fore and hind
  wings on the `WingL`/`WingR` rig groups). The insect anchors moved into a shared `insectAnchors` helper.
- `headLift`: raises a beetle's head (studs).
- `ball`: the side of the block a beetle pushes. The block stands on the ground in front of it, the head lifts clear over
  its back edge, a low prothorax (a second `Thorax`, so a body part) leans into it and the forelegs reach down to its
  back face. The block rides the body in the rig: the prothorax overlaps it 0.15 deep, the forelegs only touch it
  (PetAnimAudit AUD-1 failed while a foreleg carried it). The plan records `ctx.flags.ballAt` / `ballSize` for the fx.

| # | Species | Plan, p | fx | Parts | Design line |
|---|---|---|---|---|---|
| 123 | honey_queen (Epic) | insect, `bee` | `queen_crown` | 37 | Plush gold bee with two dark stripes, a cream ruff and cream glass wings; a gold crown (band, purple velvet cap, three gold points, glowing amber gem) 1.3x the head factor, between two short dark antennae with knob tips |
| 125 | glowball_scarab | insect, `hs` 1, `headLift` 0.58, `ball` 1.0 | `scarab_glowball`, `scarab_horn` | 27 | Bronze beetle with a green shell, a gold seam and gold specks, a short gold horn and gold-rimmed eyes, its head raised over a glowing amber neon cube as tall as its shell; the chest leans into the cube and the forelegs push on its back face |
| 127 | glowlure_angler | fish, `bw` 1.3, `bh` 1.05, `bl` 0.8 | `angler_lure` | 19 | Round deep-blue fish with a pale belly and big pale-rimmed eyes, no dorsal fin; a bent stalk from the top of its head arching forwards, with a big warm neon lure cube hanging above and in front of the face |
| 139 | drift_pika | sitter, `hs` 1.18, low wide body, small feet, no ears/tail, short snout | `pika_ears`, `pika_grass` | 28 | Round snow-white pika with flat grey-blue ears leaning out (pale inner patch), a pink nose and a posy of dry grass in its mouth: a straw tie, three short blades each side, lilac flowers and seed heads |
| 140 | orrery_beetle | insect, `hs` 0.95 | `orrery_rings` | 34 | Navy beetle with cream-rimmed eyes and pale glowing star specks; a brass orrery on its shell (follow-up round 7): a level, flat square ring of four brass plates (0.46 wide, 0.15 thick; the front and back plates the full width, the side plates between them, so nothing overlaps at the corners) at least 0.08 over the shell, out past its sides and back and ending at its front, on two short feet near the back; an orange sun cube 1.0 above the ring on a brass stand; a blue planet low on the ring's front, to the left, and a white one high at the back, to the right, on an arm from the stand (the planets and the arm one-sided on purpose, `orbit`) |
| 146 | lantern_watchcat | sitter, `hs` 0.92, pointy ears, long tail, no snout, long arms | `watchcat_face`, `watchcat_lantern` | 35 | Pale stone cat sitting upright, no muzzle (stone nose, small low smile), gold-leaf wedge tips on the pointed ears; a stone lantern carried on its back: a back board and pack, a shelf, the glowing fire box, an eave and gable roof and a gold finial, the top of the light and the roof over its head |

Brief deviations (all for readability at card and phone size, from the review rounds):

- Glowlure Angler: lure #FFC23A, not #FFE07A (a pale lure was lost at phone size); no dorsal fin (the plan's spiky
  dorsal read as a crest or cat ears; the stalk is its only dorsal spine).
- Glowball Scarab: block #FF9A20, not #FFC24A, so Roblox neon stays amber; it touches the forelegs as the brief asks,
  but the chest carries it (see `ball` above).
- Drift Pika: the dry-grass tuft is a posy with two lilac flowers (a long straight bunch read as a moustache or a stick).
- Orrery Beetle: a small orrery (sun on a stand over one level square ring, the planets off the centre line, one low on
  the ring and one high on an arm), not two ring bars arching over the back (upright arches stood edge on as posts in
  the front, side and card views). The planets break the left-right mirror on purpose (new `PetSymmetry` reason
  `orbit`; on the centre line they stacked under the sun as a totem).
- Lantern Watchcat: the lantern sits on a back board and pack, not on a post (a post read as a street lamp).

## Visual audit

Renders: `node tools/pet-audit/run.mjs --out C:/Noctivane/Sandbox/thaw-a-pet/bst-06/<round> --ids` the six plus
the relatives amber_beetle, bellows_beetle, firefly_beetle, night_moth, starlight_moth, stripefin, pale_cavefish,
snow_hare, temple_mouse and guardian_lion_pup. A scratch script (not committed) composed `grid_views.png` (rows front,
card, right, left, back, 3/4 back, top), `lineup_insects.png`, `lineup_fish.png`, `lineup_sitters.png` (rows card,
front, right) and `lineup_phone.png` (64 px actual, x3, black silhouettes = the ice read).

Judge: a fresh short-lived opus/high visual-review subagent per round, given the briefs and the image paths (not the
implementer's opinion).

| Round | Folder | Change before it |
|---|---|---|
| 0 | `bst-06/round0` | BST-00 placeholders (baseline) |
| dev | `bst-06/dev1` to `dev10` | build iterations, not judged |
| 1 | `bst-06/round1` | first build |
| 2 | `bst-06/round2` | scarab block bigger and further out, no shine square, gold shell specks; angler without dorsal, bigger saturated lure, thicker longer stalk; pika posy; orrery planets spread and bigger; watchcat lantern on a back board and pack, small low smile; queen crown 1.3x |
| 3 | `bst-06/round3` | scarab block clear of the face, carried by the chest, forelegs on its back face; pika flat ears on one tilt axis; orrery as a sun on a stand with two tilted orbit rings on an axle |
| post | `bst-06/round3-post` | orrery after its round 3 FAIL: one ring level and one tilted, bigger planets, specks off the shell's edges. **Not judged** (three-round cap) |
| 4 | `bst-05-06/round4` | follow-up (branch `fix/bst-05-06-r4`, with the wisp and steed of batch D): one octagonal ring of thin bars dipped 10 degrees (front down) round the sun, the sun (0.56) in the ring a little above its plane, planets level on the ring's front and back (0.5, 0.48), on an arm through the stand |
| 5 | `bst-05-06/round5` | follow-up: the ring level, of eight flat brass plates (0.22 wide, 0.08 thick) at 0.4 over the shell out to its edges; the sun (0.58) raised 0.88 over the ring; planets 0.54 and 0.5 on the ring |
| 6 | `bst-05-06/round6` | follow-up: the ring a flat square of four plates (0.46 wide, 0.1 thick, the side plates between the front and back ones, no overlap at the corners) 0.1 over the shell and parallel to it, out 0.16 past its edges, on two feet; the sun 1.0 over the ring; the blue planet low on the ring's front left, the white one high at the back right on an arm (one-sided `orbit`; 34 parts) |
| 7 | `bst-05-06/round7` | follow-up: the ring level in the pet's frame (no longer parallel to the nose-down shell), at least 0.08 over the shell's highest corner, its front edge at the shell's front, plates 0.15 thick, the feet near the back where the gap is least (34 parts) |

Verdicts (PASS = cute, nothing broken, reads as its brief; FAIL = a medium or high defect):

| Species | Round 1 | Round 2 | Round 3 (final judged) | Closest look-alike |
|---|---|---|---|---|
| honey_queen | PASS; low: crown a speck at phone size | PASS; low: crown small, cream ruff frames the face | PASS; low: crown about 3 px at phone size. Reads grander than the commons (widest wings, crown, smile) | amber_beetle (palette) |
| glowball_scarab | FAIL medium: block under the eyes read as a beak | FAIL medium: block against the face read as carried in the mouth | PASS; low: block head-sized, gold rims a little like goggles | firefly_beetle (green and glow) |
| glowlure_angler | FAIL medium: lure and stalk lost at phone size | PASS; low: tail hidden in the card view, thin belly | PASS; low: stalk loop makes the ice silhouette a handled bag, eye bridge like a mask | stripefin (box fish) |
| drift_pika | FAIL medium: grass bar read as a moustache or stick | FAIL medium: stepped ears read as tumbled ice cubes | PASS; low: posy like a moustache from straight in front, plain side outline | snow_hare, temple_mouse |
| orrery_beetle | FAIL medium: planets bunched, arches read as a stand; rings' joint could flicker | FAIL medium: upright arches read as a crane claw | FAIL medium: two opposite tilted rings read as a crossed-stick cage | amber_beetle |

Follow-up rounds (fresh opus/high reviewer each round, same rules):

| Species | Round 4 | Round 5 | Closest look-alike |
|---|---|---|---|
| orrery_beetle | FAIL high: from the card angle the dipped ring of thin bars reads as two bent brass arms gripping the sun (a crane claw); the blue planet under and in front of the sun reads as a stacked totem, the white one hides behind the sun; the ring a seesaw from the side; only the top view reads; low: thin splayed legs a little like a spider | FAIL high: the octagon's plates, overlapping at the corners, still read as bent brass arms or a crane claw gripping the sun from the card angle; the ring reads clearly only from above; low: star specks hard to see in the card view | amber_beetle (round 4), glowball_scarab (round 5); distinct by colour |
| lantern_watchcat | FAIL medium: lantern on a post read as a street lamp | PASS; low: lantern half hidden, post-like from the side | PASS; low: lantern behind the head in the front and card views | temple_mouse (stone sitter) |

| Species | Round 6 | Round 7 (committed) | Closest look-alike |
|---|---|---|---|
| orrery_beetle | FAIL medium: the ring, parallel to the nose-down shell, shows edge on from the side as a long thin plank on a post tilted about 7 degrees (a seesaw), its front edge out over the head; low: the square frame a little like a tray or picture frame from the card angle and above; the sun and planets spread and readable, no claw or cage | PASS; low: edge on from the side and front the ring is a thin line, so the orrery looks a little like a small table or signpost there (it reads as a flat ring in the card views q34f and q34b); low: the white planet has low contrast on a pale background. Nothing broken; planets apart in every view; reads at phone size and in the ice silhouette | amber_beetle (same body and leg plan); distinct by the orrery |

Best images: `C:/Noctivane/Sandbox/thaw-a-pet/bst-06/round3/grid_views.png` (all six, all views; the card row) and
the family lineups `round3/lineup_insects.png`, `round3/lineup_fish.png`, `round3/lineup_sitters.png`,
`round3/lineup_phone.png`. Orrery as committed (round 7): `bst-05-06/round7/renders/orrery_beetle/q34f.png`,
`bst-05-06/round7/grid_views.png` (third column) and `bst-05-06/round7/family_beetle_lineup_q34f.png`. Gallery (card view, 768 px): `C:/Noctivane/Sandbox/thaw-a-pet/pet-gallery/` (`4 Epic/123 Honey
Queen.png`, `3 Rare/125`, `140`, `146`, `2 Uncommon/127`, `139`).

## Checks (final geometry)

- `node tools/rbx-check.mjs`: PASS (format, lint/types 0/0, compile 456 files, Rojo build).
- `lune run tools/sim/run_specs.luau PetBuilder.spec PetAnim.spec PetAnimAudit.spec SeamLayout.spec`: 50 passed, 0
  failed (40 parts, Block/Wedge only, z-fight, connected, eyes uncovered on a forward face, size signatures, plan
  distinctness, symmetry at 1 and 2.6 in every variant, wings, rig groups and mirrored limbs).
- `lune run tools/sim/run_specs.luau --dom Cnt02.spec IceSilhouette.spec ExhibitSize.spec`: 16 passed, 2 failed, 2
  skipped; the 2 are the known Cnt02 `--dom` baseline (CNT-02-AC1 build and the trade preview in the stand-in DOM).
- Pet-audit export: 0 unmirrored parts in every round; no floating groups, nothing hidden in all views, no coincident
  same-facing surfaces on five of the six. The Lantern Watchcat keeps Body~Arm and Hand~Arm (0.028 and 0.003 st2) from
  the sitter plan's `arms = "long"` (golden_monkey has the same Arm~Body, 0.030 st2; plan-level, not batch E's files).
- The ten relatives export identically in round 0 and round 3.
- Gallery regenerated (152 species, 0 export failures).
- Follow-up art rounds 4 and 5 (branch `fix/bst-05-06-r4`, orrery as round 5): `node tools/rbx-check.mjs --fix` PASS
  (lint/types 0/0, compile 456 files, Rojo build); `run_specs PetBuilder.spec PetAnim.spec PetAnimAudit.spec
  SeamLayout.spec` 50 passed, 0 failed; `run_specs --dom Cnt02.spec IceSilhouette.spec ExhibitSize.spec` 16 passed,
  2 failed (known Cnt02 baseline), 2 skipped. Export (`bst-05-06/final`): orrery_beetle 36 parts, h 2.89 l 3.10 w 2.81,
  0 unmirrored, no hidden, floating, coincident or below-ground parts.
- Follow-up rounds 6 and 7 (orrery as round 7, with the wisp round 7 and the steed round 4 of batch D): `node
  tools/rbx-check.mjs` PASS (lint/types 0/0, compile 456 files, Rojo build); `run_specs PetBuilder.spec PetAnim.spec
  PetAnimAudit.spec SeamLayout.spec` 50 passed, 0 failed; `run_specs --dom Cnt02.spec IceSilhouette.spec
  ExhibitSize.spec` 16 passed, 2 failed (known Cnt02 baseline), 2 skipped. Export (`bst-05-06/final-r7`): orrery_beetle
  34 parts, h 2.92 l 3.18 w 2.81, 0 unmirrored (the planets and the arm one-sided, `orbit`), no hidden, floating,
  coincident or below-ground parts; identical part for part to the judged round 7.

## Open

- Orrery Beetle: PASS in follow-up round 7 (committed). Low notes: edge on from the side and front the ring is a thin
  line (a small table or signpost there); the white planet is low in contrast on a pale background.
- Low notes for the Studio batch: the queen's crown at phone size; scarab block slightly small; angler silhouette
  handle and eye bridge; pika posy from straight in front; watchcat lantern mostly behind the head from the front.
- Studio: the renders approximate Roblox; check neon hues (amber, not lemon), the queen's glass wing sorting and the
  ice silhouettes in the real ice.
- Plan status: `game-plan start BST-06` refused (ICE-06 in progress), so BST-06 stays todo.

## 2026-12-12 | BST-06 at e84e99b4

[Astra review at card and 64 px sizes](../qa/dec12-184/gallery/accepted/framed/BST-06.png) | [Front, side, back and top](../qa/dec12-184/gallery/accepted/framed/views-06.png) | [Audit notes](../qa/dec12-184/README.md)

- **Honey Queen — watch.** Wings and stripes read clearly. Tiny crown points are visible on the card and merge with the gold face on the phone.
- **Glowball Scarab — pass.** A bright block ball dominates the bronze and green body. Profile shows front legs meeting the ball.
- **Glowlure Angler — pass.** The arched stalk connects to a bright lure clear of both eyes, including on the 64 px card.
- **Drift Pika — pass.** Short ears, pink nose and carried grass read. The grass resembles a little bundle at 64 px.
- **Orrery Beetle — pass.** Brass frame and three planets form a distinctive outline. The white planet loses contrast first.
- **Lantern Watchcat — pass.** The amber lantern and dark roof are distinct above the ears at 64 px. The shelf reads as a bracket behind the seated cat.
