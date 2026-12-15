# Ember pit, exhibit at real size, serpent jaw (spec rev 130)

Owner input: `design/owner-input/2026-12-06-ember-marker-exhibit-size.md`. The owner asked "where do I
see this Ember?" and "real or unreal pet size on the pen?", then answered "yes, go" to the proposal. Of the
Pearl Leviathan he said "its lower jaw is too narrow".

Built offline on branch `worktree-agent-a6fc0a67077f26c4b`, with no Studio session. Decisions and numbers:
`design/DECISIONS.md` "spec revision 130". The Studio checks for the coordinator's batch are below.

## What changed

1. **Ember pit.** A 12-part ember pit stands at the entrance of every zone where entering would use one of
   the player's Embers. It is drawn on that player's client only (`EmberMarkController`). Spots are in
   `Config/EmberMarks`.
   - The Bestiary header shows Ember chips instead of the old Ember text line.
2. **Exhibit size.** Pets on show are drawn at 0.6 of their world size (`Config/ExhibitSize`). A pet is
   capped only by its slot's room (`ExhibitLogic.slotRoom`).
   - The pen icicles stop 8.25 studs up.
3. **Serpent jaw** (commit 76b8dd2). Each raised serpent head now has a lower jaw 0.92 of the head's
   width.
   - The Pearl Leviathan holds its pearl in its mouth.

## Offline evidence

| Check | Result |
|---|---|
| `node tools/rbx-check.mjs` | PASS. One old warning: AlbumLogic's unused `Rarities`, also on main |
| `EmberMark.spec` | 6/0 |
| `ExhibitSize.spec` (5,040 species × sizes × slots, 1,404 capped) | 3/0 |
| `PetBuilder.spec` (without `--dom`) | 25/0 |
| `Cnt02.spec` | 12/0/1 |
| `Album.spec` (`--dom`) | 13/0/4 |
| `BestiaryResearch.spec` (`--dom`) | 9/0 |
| `World.spec` (`--dom`): 27 tests, 2 new | 27/0 |

The two new World.spec tests are:

- every pet room against all 16 built pens;
- every Ember spot against the built world.

`Exhibit.spec` and `Pets01.spec` need HttpService, so they do not load offline. A temporary stub runner
was used to run them, and their changed tests passed. Run them in Studio.

Jaw renders, before and after: `C:/Noctivane/Sandbox/thaw-a-pet/pet-audit/2026-12-06-jaw-before/sheets/`
and `.../2026-12-06-jaw-after1/sheets/`.

## Studio checklist (one batch, a recoverable version saved first)

Setup, server side in Play, with `local QA = game.ServerStorage.QA` and `uid` = Player1's UserId:

- `QA:Invoke("unlockAll", uid)`
- Empty the player's pen slots 1-14 with `QA:Invoke("exhibit", uid, "remove", nil, slot)`.

The cameras below use the player's own pen. On the client:

```lua
local cf = HubLayout.base(Players.LocalPlayer:GetAttribute("BaseIndex")).cframe
```

`cf` is the pen's frame: -Z points at the plaza, X is across, Y is up from the ground. Set the camera with
`camera.CameraType = Enum.CameraType.Scriptable`. Restore it with `Custom`.

### A. Exhibit at real size

Place the pets:

- `moss_bun` (tiny, Common) at sizes 0.8, 1.4 and 2.6 on slots 1, 2 and 3 (front row).
- `antler_moose` (huge) at the same sizes on slots 4, 5 and 6.
- `moss_bun` at 1.4 on slot 9 and `antler_moose` at 2.6 on slot 12 (back row).

Use `QA:Invoke("exhibit", uid, "place", QA:Invoke("grantPet", uid, sp, sz), slot)`. Buy slots first with
`exhibit buySlot` if the pen has fewer than 12.

Fixed cameras:

| # | Camera (pen frame) | Look at |
|---|---|---|
| A1 plaza | `cf * CFrame.new(0, 7, -34)` | `cf * Vector3.new(0, 4, 4)` |
| A2 player eye, front row | `cf * CFrame.new(-6, 5, -14)` | `cf * Vector3.new(-6, 3, 2)` |
| A3 elevated, both rows | `cf * CFrame.new(0, 22, -20)` | `cf * Vector3.new(0, 3, 5)` |
| A4 side, under the awning | `cf * CFrame.new(-24, 8, 7)` | `cf * Vector3.new(0, 6, 8)` |

Pass when all of these hold:

- Within a species, a bigger size stands visibly bigger.
- The moose stands much bigger than the bun at every size.
- Each huge pet stays in its slot's room: no part over the neighbouring pedestal's half, into the high
  step, the back wall, the awning or its icicles.
- The tag and income line sit above each pet, readable from A1 and A2.
- No pet is buried in its pedestal.
- An overhang past the 3.2-stud pedestal top is expected.

Check the size-0.8 bun from A1. If it is too small to read, report it to the owner as the base-scale
question (DECISIONS, "Open for the owner"). Do not change it in QA.

The icicles (A4) are shorter than before, 3 to 5 per awning. The Warm Front drip still comes from them
when the weather runs.

### B. Ember pit

Give the Embers on the server with `QA:Invoke("set", uid, field, value)`:

- `emberZones` = `{ birch = 1 }`
- then also `embers` = 1

Keep at least one species undiscovered in Birch and Amber (a fresh QA profile has them).

Fixed cameras. Use Birch, and Pine for a pit standing on a thaw patch.

`spot` is `EmberMarkLogic.spot(zone)`. `arrival` is `HubLayout.zoneArrival(zone)`. Facing -Z is into the
zone.

| # | Camera | Look at |
|---|---|---|
| B1 player eye on arrival | `arrival.Position + Vector3.new(0, 2.5, 0)` | `spot.Position + Vector3.new(0, 0.6, 0)` |
| B2 walking in from the gate | `Vector3.new(spot.X * 0.3, 5, Biomes.entryZ(zone) + 6)` | the same |
| B3 elevated | `spot.Position + Vector3.new(6, 9, 8)` | `spot.Position` |
| B4 close-up | `spot.Position + Vector3.new(2.2, 1.4, 2.2)` | `spot.Position + Vector3.new(0, 0.5, 0)` |

Pass when all of these hold:

- With only the Birch Ember, one pit shows, at Birch. With the free Ember too, Amber (and every unlocked
  zone with species left) shows one as well.
- From B3 and B4, the pit is grounded: no stone floats and none is sunk past a lean, on the Pine thaw patch
  too.
- From B4, it reads as a small ember pit: stones, glowing coals, a gentle flame, a warm light on the ground
  and a few sparks.
- It sits beside the path, not on it.
- Player 2 sees no pit.
- Walking through it does not block the player.
- With Low effects on (Settings), the pit stays, steady, with no sparks.
- Catch the Birch Ember block's pet. The Birch pit goes once the Embers are spent, and Amber's goes when
  the free Ember is spent too.
- Bestiary on the 667x375 phone and at HD 1080: under the bar, the Birch chip (its zone number "1" on the
  Birch accent, the ember icon, "1") and the free chip (icon, "1"), 8 px apart. No other Ember text. The
  list starts below the header.

### C. Serpent jaw

Do this in Edit or Play. Grant `pearl_leviathan` at size 1.4 and place it on slot 4.

Fixed cameras, with `p = cf * CFrame.new(HubLayout.PEDESTAL_OFFSETS[4])`:

| # | Camera | Look at |
|---|---|---|
| C1 front close-up | `p * CFrame.new(0, 2.5, -7)` | `p * Vector3.new(0, 2, 0)` |
| C2 side close-up | `p * CFrame.new(-7, 2.5, 0)` | `p * Vector3.new(0, 2, 0)` |

Pass when all of these hold:

- The lower jaw is as wide as the head, with no gap and no part showing through.
- The eyes are uncovered.
- The pearl sits in the mouth at the jaw seam.
- It is cute, not broken.
- Repeat C1 and C2 for `amberheart_wyrm`, `aurora_leviathan` and `star_koi_dragon`.

## Open questions for the owner

See DECISIONS, "spec revision 130". In short:

- The base scale is 0.6. Tiny pets are smaller on the pen than before, and every huge pet is capped.
- The pen icicles are shorter.
- A free Ember shows a pit at every eligible zone.
- Future pen decor in Style slots S5 and S6 must stay behind the high step (z 11.2).

## Pearl Leviathan face (2026-12-09, owner screenshot; branch `feat/bst-04-shieldhorn-r4`)

The owner sent an in-game screenshot (three-quarter front view, following) and asked "what's wrong with its face".
What it showed: a big teal box head; in front of the mouth a pale box (the pearl at the head-jaw seam) that read as a
swollen snout or nose; under it the rev 130 jaw, a light-teal slab 0.92 of the head's width, reading as a lip or collar
sticking out; only one head fin visible (the plan's thin fins at the top corners hid the far one in a three-quarter
view).

Built offline (no Studio), Pearl Leviathan only (`pearl_orb` is used by no other species; the other three raised
serpents keep the rev 130 jaw and fins):

- **Snout and open mouth** (`PetParts/Fx` `pearl_orb`, shape stage; the serpent plan skips its jaw when an fx sets
  `ctx.flags.ownMouth`). A short teal snout under the eyes (0.74 x 0.24 x 0.34 of the head), its back sunk 0.08 into
  the face; the eyes stay above it (`A.snoutTop`) and are bigger (`eyeScale` 1.22). Under the snout's front the pearl;
  under the pearl a pale lower jaw (0.7 of the head's width, a little narrower than the snout, ending 0.08 behind its
  front and reaching back under the head); behind the pearl a dark open mouth from inside the head down into the jaw,
  a little wider than the pearl. Everything joins by overlap (no gaps, no shared planes; pet-audit: 0 floating, 0
  coincident surfaces).
- **The pearl** 0.44 of the head's width (rev 130: at least 0.42), a stepped cube with deep steps (bevel 0.25, an
  eight-sided outline from every side) in a pearly white with a faint lavender sheen `#EEE4F4` (shiny), with one white
  highlight. A cube stood on its corner was tried and read as a die.
- **Head fins**: a thin wedge on each side of the head at eye height, sweeping out and back with a little rise (straight
  edge at the back), so both show in a three-quarter view; the recipe drops `finned` (the plan's fins). Fins rising
  from the top corners read as ears in a dev render.
- **Parts** 27 -> 29 (+ snout, + mouth; the plan's two fins became the fx's two). Coral zone 959.3 -> 963.5 of 1,250.

Departure from rev 130 for this species (owner to confirm): its lower jaw is the snout's jaw, 0.7 of the head's width,
not 0.92 under the whole head (that head-wide slab is what read as a lip). The C1/C2 Studio check above reads "the lower
jaw is as wide as the snout" and "the pearl sits in the open mouth under the snout" for the Pearl Leviathan.

Renders: before `C:/Noctivane/Sandbox/thaw-a-pet/bst-04/leviathan/before/sheets/001_pearl_leviathan.png` (face crop
`.../leviathan/before_face.png`); after `C:/Noctivane/Sandbox/thaw-a-pet/bst-04/r4/sheets/003_pearl_leviathan.png` and the
serpent lineups `.../bst-04/r4/family_serpent_lineup_{q34f,front,side,phone}.png`; dev steps `.../leviathan/fast/L1-L5.png`.

## Pearl Leviathan face, round 2 (2026-12-09, after a blind review; branch `fix/leviathan-face-r2`)

The round 1 face failed its blind review with three medium defects and one low:

1. The pale lower jaw reached further forward than the snout in the three-quarter and side views (a drawer-like lip,
   an underbite).
2. The lavender pearl between two black mouth gaps read as a big tooth, a tongue, a sugar cube or a grin at phone
   scale.
3. The head fins (small pale wedges near the top corners) read as ears or shards.
4. Low: the eyes were small (4.1 px at phone scale).

Built offline (no Studio), `PetParts/Fx` `pearl_orb` only:

- **Held like a ball.** The teal snout under the eyes (0.42 x 0.2 x 0.3 of the head) rests on the pearl's top. The
  pearl bulges past the snout on both sides and well in front of it. A teal lower jaw (0.46 of the head's width)
  cradles the pearl from below and behind: its front is well behind the snout's, and its back stops clear of the
  neck, so the rig carries jaw and pearl with the head. Sunk into the neck, they stayed on the body and the pearl tore
  0.13 off the nodding head in `celebrate` (PetAnimAudit AUD-2). The dark mouth is gone, so nothing frames the pearl
  as a tooth.
- **The pearl** is 0.6 of the head's width (round 1: 0.44), in pearly white `#F3EDF8` (shiny). It is a voxel ball of
  three boxes: a cube, a bar stepping out of its sides, and one out of its top and bottom. From the front its rows run
  half, four fifths and full width, like a pixel circle. A white glint stands out of the front's upper corner, on the
  same side as the eyes' highlights.
- **Fans at the cheeks.** On each cheek, below the eyes and behind the face, two flat rays fan out sideways and back
  from one root. The long mint ray rises a little over a shorter teal one that dips (a stepped fan). They are
  mirrored.
- **Eyes** `eyeScale` 1.22 -> 1.4 (4.5-4.7 px at phone scale; the other raised serpents measure 2.8-3.9 px). The snout
  was lowered to keep them clear of it.
- **Parts** 29 -> 31 (the cap for this fix): + one pearl box, + one fin ray a side, - the dark mouth. Coral zone 963.5
  -> 967.8 of 1,250.

Dev renders that were rejected (`C:/Noctivane/Sandbox/thaw-a-pet/bst-04/leviathan-r2/i1`-`i10`):

| Try | Read as |
|---|---|
| Pearl flush under the snout | a white bib or chin |
| Deep three-bar steps | a cross or a flower |
| Plainly bevelled cube | a sugar cube or a marshmallow |
| Centred white front step | a button |
| Glint on the top edge | invisible from the front |
| Single paddles at eye height | sideways ears |
| Jaw sunk into the neck | fine in renders; the pearl tore off the head in `celebrate` |

For the Pearl Leviathan, the C1/C2 Studio check reads:

- The pearl is held in front of the mouth, past the snout and wider than it.
- The teal lower jaw sits behind the snout's front.
- No dark mouth or pale jaw shows.
- Both cheek fans spread sideways.

Offline checks on the final build:

| Check | Result |
|---|---|
| `node tools/rbx-check.mjs` | PASS (format, lint/types 0, compile 471 files, rojo) |
| PetBuilder, PetAnim, PetAnimAudit, SeamLayout specs | 50/0 |
| `--dom` IceSilhouette, ExhibitSize | 7/0 |
| pet-audit export and render (serpent family) | 0 failures, 0 floating, 0 coincident, 0 hidden, 0 unmirrored |
| Gallery | regenerated, 151/151 |

Renders for the blind review, all under `C:/Noctivane/Sandbox/thaw-a-pet/bst-04/leviathan-r2/final/`:

- `sheets/002_pearl_leviathan.png`
- the serpent lineups `family_serpent_lineup_{q34f,front,side,phone}.png`
- face crops `face_strip.png` and `before_after_face.png` (round 1 above round 2)

## Pearl Leviathan face, round 3: no pearl (2026-12-09, owner decision; branch `fix/leviathan-face-r3`)

The round 2 face failed its blind review:

- HIGH: the pearl read as a sugar cube or a die in the card view, a bib or a button from the front, and a muzzle or
  beard blob at phone scale.
- MEDIUM: the teal block under the pearl read as a jutting slab jaw that looked detached from the side.
- MEDIUM: the head fins stood straight out at eye level and read as ears or wings.
- Low-medium: from the side the neck and head were tilted, stair-stepped blocks with a pale block showing through.
  Six parts passed through each other, the pearl's blocks through each other and the head.
- Low: the back fins and the tail tip are off the centre line, and the body zigzags from the top.
- Low: the crystal variant's see-through pearl read as an open box.

The coordinator first moved the pearl off the mouth to the forehead, in a gold setting (dev renders `i1`-`i7` below).
The owner then saw the in-game face (the rev 130 build: a pale lavender pearl under the snout and a pale jaw slab) and
decided: "remove that pearl altogether". There is no pearl anywhere now: not in the mouth, not on the forehead, not
in the tail.

Built offline (no Studio), Pearl Leviathan only:

- **No pearl.** The species' extra `pearl_orb` is gone. Its face extra is `cheek_fans` (`PetParts/Fx`, head and face).
  The species keeps its id, name and lore lines ("A sea serpent guarding a giant pearl"; the Bestiary entry "polishes
  its pearl every night"). They are lore and never say it holds a pearl in its mouth.
- **Closed face.** The face is the head block with its eyes (`eyeScale` 1.4, 5.2 px at phone scale) and the game's
  small blocky smile (`Features.smile`: a dark bar with an upturned nub at each end, 0.24 wide, low on the face). The
  snout and the lower jaw are one head shape. Nothing stands out below or in front of the face: `cheek_fans` sets
  `noJaw`, so the serpent plan builds no jaw slab.
- **Head fins fan back and up.** On each cheek, behind the eyes, three mint rays fan back and up from staggered roots,
  mirrored. The top ray rises most and the bottom one runs level. No ray crosses another, and the tips stay below the
  top of the head. From the side they read as fins; from the front they are slim gills beside the face.
- **Clean neck and head** (recipe parameters, serpent plan; the other raised serpents are unchanged):
  - `headPitch = 0`: the head is no longer tilted 6° nose down, so its blocks line up with the neck's.
  - `belly = "none"`: no pale stripe on the neck. From the front it read as a bib under the closed face; from the
    side, as a pale block between the head and the neck.
  - `headCap = true`: the head is a slab with a cap stepped in on top and a flat underside. In a stepped mass the
    core passes through the slab.
- **Back fins and tail tip**: unchanged on purpose. The spines stand on every second segment of the winding body, and
  the tail tip carries on from the last segment. Both follow the body's S curve, like the rest of the raised-serpent
  family (`winding_body` one-sided parts: the symmetry check counts 0 unmirrored). The sheet's "mirror offsets 2" pairs
  spines on different segments (BackFin3 with BackFin), not a left and a right copy of one spine.
- **Parts** 31 -> 29. Gone: the snout, the jaw, the pearl's 4 parts, round 2's 4 fan rays and the neck's belly stripe.
  New: 6 fan rays and 3 smile strokes. The head's core became its cap. Coral zone 967.8 -> 963.6 of 1,250.
- `A.mouthHold` (rev 130, where a held object sat in the jaw) had no reader left, so it is removed.

Dev renders (`C:/Noctivane/Sandbox/thaw-a-pet/bst-04/leviathan-r3/i1`-`i10`):

| Try | Result |
|---|---|
| i1: forehead pearl, three flat layers | a macaron or a chef's hat; the belly stripe read as a bib |
| i2-i3: crossing-free plus band | a white box or marshmallow in the card view; an egg in an egg cup on a tall gold cup |
| i4-i6: band plus top and bottom caps, iridescent tints | a rounder stepped ball, still a chamfered cube in the card view |
| i7: caps turned 45° | jagged, like crumpled paper or a flower |
| i8: no pearl, no mouth | clean, but blank |
| i9: smile at -0.46 of the half height | joined to the eyes like glasses in the card view |
| i10 (final): smaller smile, low on the face | a small closed smile |

The forehead tries (i1-i7) came before the owner's decision. They are kept only as a record of what was rejected.

Self-check of the final renders (front, card, side, top, phone): no teeth, grin, lip or slab, ears, nose, bib,
button, sugar cube or die.

For the Pearl Leviathan, the C1/C2 Studio check reads:

- There is no pearl, jaw slab or snout box.
- The face is the teal head with the eyes and a small smile.
- Three mint rays fan back and up on each cheek.

Offline checks on the final build:

| Check | Result |
|---|---|
| `node tools/rbx-check.mjs` | PASS (format, lint/types 0, compile 471 files, rojo) |
| PetBuilder, PetAnim, PetAnimAudit, SeamLayout specs | 50/0 |
| `--dom` IceSilhouette, ExhibitSize | 7/0 |
| pet-audit export and render (serpent family) | 0 failures, 0 floating, 0 pass-through, 0 coincident, 0 hidden, 0 unmirrored |
| Gallery | regenerated, 151/151 |

Renders for the blind review, all under `C:/Noctivane/Sandbox/thaw-a-pet/bst-04/leviathan-r3/final/`:

- `sheets/002_pearl_leviathan.png`
- the serpent lineups `family_serpent_lineup_{q34f,front,side,top,phone}.png`
- `face_strip.png`: face crops in the card, front and side views, the top view and the phone view
- `before_after_face.png`, with three rows: the rev 130 face that is in the game now, round 2, and round 3
