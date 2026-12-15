# Bestiary 148 batch A: the six slimes (BST-01)

Branch `feat/bst-01-slimes` from `integration-10` (39ba346). Offline, no Studio. Spec: `BESTIARY-148.md` §2 (briefs),
§3 (slime family), §8 batch A.

## Design

One body for the family: `Plans.blob` with `p.slime` (a new branch beside the Magma Slime's `p.dome`; the plain blob and
the Magma Slime are unchanged). A glass stepped gumdrop in the body colour (`c[1]`, Kit finish `glass`) round a darker
heart cube (`c[2]`; `p.core = "glow"` makes it neon), a narrower glass dome on top and a thin glass puddle round the foot
(the Magma Slime's puddle cue). Eyes (1.2x) and a small smile on the body's front face. `bw` widens it, `bh` makes it
taller, so each slime also differs in outline. The plan records the dome as `ctx.flags.slimeTop` / `slimeTopSize`, and
each topper in `PetParts/FxSlime.luau` stands on it (fx ids start with `slime_`, so no other batch can collide).

| # | Species | Body (bw, bh) | Topper (fx) | Parts | Design line |
|---|---|---|---|---|---|
| 126 | tidepool_slime | 1.0, 1.0 | `slime_tide_shell` | 26 | Turquoise jelly with a pink scallop standing on a stepped hinge (five ribs fanning out, the middle pair lighter and proud) and an orange starfish standing against the shell's front, facing forwards |
| 128 | sap_slime | 0.9, 1.22 (tall) | `slime_sap_sprig` | 32 | Amber jelly with a pine cone stuck upright in its top (dark tiers with thin light scale rows turned 45 degrees between them), a cluster of three pine needles each side of its foot and a translucent amber sap drip, tapering to a rounded point, down each flank |
| 134 | glowcap_slime | 0.9, 0.9 (small) | `slime_glowcap` | 23 | Violet jelly with a little mushroom growing from its head: a thick cream stem and a glowing teal cap stepped like a dome (thin wide rim, body, crown) with pale spots on top, on its sides and at the back |
| 137 | crowned_slime | 1.2, 1.1 (wide) | `slime_crown` | 34 | Royal-blue jelly with a gold crown (a square band, five even diamond points along the front and three along the back, a glowing ruby under the middle point, teal gems under the corner points and on the sides) and a gold trim round the lower edge of its widest tier |
| 138 | frost_slime | 1.18, 0.86 (low, wide: the slider) | `slime_snow_cap` | 24 | Icy-blue jelly under a heap of snow (three soft steps inside the dome's outline) with a cluster of blue ice shards each side |
| 142 | gilded_slime | 1.0, 1.04 | `slime_gilded` | 29 | Warm-gold jelly with a glowing amber-gold heart, three Hallow crystals on top (square base, wedge tip, glowing gold tips) and pale glowing flecks on its flanks and back |

Eye size (r2): `Features.eyes` sizes eyes by the face's smaller side, so a low or small slime got smaller eyes than its
family; the slime plan keeps at least the eye size of a `bh` 1 slime (`A.eyeScale = 1.2 * max(1, 1.5 / min(W, H))`), which
raises the Frost and Glowcap eyes to the family size.

Gilded crystals follow the Hallow look spec (§3: a square base block plus a wedge tip, pale gold, neon tip, mirrored or on
the centre line) but are built locally (`hallowCrystal` in FxSlime), because batch C owns `PetParts/Hallow.luau`: the
centre crystal's tip is a gable of two wedges (pointed from the front, mirrored), each side crystal one wedge with its
slope facing out. If batch C's piece differs, switch the Gilded Slime to it after both merge.
Done in BST-03 round 4 (branch `fix/bst-03-infected-r4`): `hallowCrystal` is gone; the Gilded Slime grows Hallow's pieces,
a pale-gold `Hallow.blade` in the middle and a glowing `Hallow.shard` each side leaning out (the square prisms read as
mushrooms); nothing else on the six slimes changed. Review record: `BESTIARY-148-C.md`, round 4.

Brief deviations: the Crowned Slime has no gold drips (the crown carries the Mythic look; drips would echo the Gilded
Slime's gold); the Gilded Slime shows gold flecks, not vein bars (judge round 1: thin vein bars on the flanks read as
sticks leaning on it); the Frost Slime has four shards in two clusters, not two wedges (two single shards read as ears).

## Visual audit

Renders: `node tools/pet-audit/run.mjs --out C:/Noctivane/Sandbox/thaw-a-pet/bst-01/<round> --ids` the six plus
`magma_slime,puff_blowfish` (eight views, card view, variants, phone 64 px and silhouette per sheet). Family lineups and an
all-views grid were composed from the renders by scratch scripts (not committed): `lineup_q34f.png`, `lineup_front.png`,
`lineup_left.png`, `lineup_back.png`, `lineup_phone.png` (64 px actual, x3, black silhouettes = the ice read) and
`grid_views.png` (rows front, card, right, left, back, 3/4 back, top; columns the six and the Magma Slime).

Judge: the brief asked for a short-lived opus/high visual-review subagent. Both attempts were refused ("Concurrent
subagent limit reached": the wave's five agents hold every slot, owner rule max 5 agents), so the implementing agent
(opus) judged the grids itself. That is not an independent read: the Studio batch should repeat it (gallery shots).

| Round | Folder | Change before it |
|---|---|---|
| 0 | `bst-01/round0` | BST-00 placeholders (baseline) |
| pre | `bst-01/round1`, `round2` | first build; then toppers 1.3x, wider spread of body proportions, glowcap cap in two steps, frost snow mound |
| judge 1 | `bst-01/judge1` | glowcap brim spots removed (read as a second face), gilded veins replaced by flecks, sap drips moved to the flanks |
| judge 2 | `bst-01/judge2` | sap needles lie low (round 1: a pineapple's crown), sap drips flat on the face, frost snow cap and mound stepped, frost shards in clusters, tidepool ribs thicker |

Verdicts (PASS = cute, nothing broken, reads as its brief; severity of what is left):

| Species | Judge 1 | Judge 2 (final) | Closest look-alike |
|---|---|---|---|
| tidepool_slime | PASS all views; low: from the side the shell is a thin pink plate | PASS all views | glowcap (one topper on the centre line) |
| sap_slime | FAIL medium: needles fanning up round the cone read as a pineapple; low: flank drips read as handles from the front | PASS; low: the flank drips show as small tabs at the sides in the front view | gilded (pointed top) |
| glowcap_slime | PASS (round 2's brim spots read as a second face, fixed before judge 1); low: the cap is boxy | PASS; low: cap boxy | tidepool |
| crowned_slime | PASS all views; crown, pearl, ruby and teal gems read at card size | PASS | magma_slime (wide), told apart by the crown's points |
| frost_slime | FAIL medium: one shard a side read as ears (front, phone silhouette); low: the snow cap read as a flat lid | PASS; low: at 64 px the shard clusters still make two tufts | crowned (wide, low) |
| gilded_slime | PASS; the glowing heart and flecks read; low: crystals pale against the cream shell at phone size | PASS; low: same | sap (tall pointed top) |

Phone scale (64 px, `judge2/lineup_phone.png`): every slime has its own outline in the silhouette row (fan tuft,
cone peak, mushroom disc, crenellated crown, low body with two tufts, three spikes), so they are told apart by shape, not
only colour. No floating, crossing or sunk parts in any view; eyes clear and friendly on every species; nothing reads as
teeth or cracks.

Best images: family lineup `C:/Noctivane/Sandbox/thaw-a-pet/bst-01/judge2/lineup_q34f.png`; close-up
`C:/Noctivane/Sandbox/thaw-a-pet/pet-gallery/6 Mythic/137 Crowned Slime.png` (card view, 768 px). All views:
`C:/Noctivane/Sandbox/thaw-a-pet/bst-01/judge2/grid_views.png`; sheets `bst-01/judge2/sheets/003-008_*.png`.

## Checks (final geometry)

- `node tools/rbx-check.mjs`: PASS (format, lint/types 0/0, compile 449 files, Rojo build).
- `lune run tools/sim/run_specs.luau PetBuilder.spec PetAnim.spec PetAnimAudit.spec SeamLayout.spec`: 50 passed, 0
  failed (40 parts, Block/Wedge only, z-fight, connected, eyes uncovered on a forward face, size signatures, plan
  distinctness, symmetry at 1 and 2.6 in every variant, rig groups, slime squash volume within 15 %).
- `lune run tools/sim/run_specs.luau --dom Cnt02.spec IceSilhouette.spec ExhibitSize.spec`: 16 passed, 2 failed, 2
  skipped; the 2 are the known Cnt02 `--dom` baseline (the sparkle emitter and the trade preview in the stand-in DOM).
- Pet-audit export: 0 of 8 species with unmirrored parts in every round.

Open (low, for the Studio batch): the renders approximate Roblox; glass sorting, the neon heart through glass and the
inner step faces must be checked in Studio; the sap drips' tabs and the frost tufts at 64 px; an independent opus read.

## Round r2 (independent review fix round, branch `fix/bst-01-slimes-r2`)

An independent opus reviewer judged the batch "needs a short fix round" (crowned_slime medium, the rest low). Fixes
(Pets block A recipes, `PetParts/FxSlime.luau`, the `p.slime` branch of `Plans.blob`; the Magma Slime and the plain blob
are unchanged):

- **crowned_slime:** the crown rebuilt as a clean band: five even diamond points along the front, touching at the rim
  and ending at the band's corners, three along the back behind the front's middle and corners (hidden from the front,
  five again from behind); the pearl (a stray cream cube on top) and the corner pyramids are gone; ruby under the middle
  point, teal gems under the corner points and on each side. Mythic look: a gold trim round the lower edge of the widest
  tier (a trim in the recessed base step was hidden in the card view, review round 1).
- **sap_slime:** the drips are translucent amber glass (a run, a drop and a smaller tip, so the drop tapers to a rounded
  point); the cone is dark tiers with thin light scale rows turned 45 degrees between them, widest a third of the way up
  (four broad light and dark bands read as a little head with a visor; paler rows as a beehive at 64 px, review round 1);
  the sprig is a cluster of three wider needles each side of the cone's foot, lying low.
- **tidepool_slime:** the ribs spread wider (0, 35, 68 degrees), start a little out from the hinge, and a stepped hinge
  covers where neighbours still overlap; the starfish stands in the shell's plane against the hinge's front, one arm up.
- **glowcap_slime:** the cap is three steps (thin wide rim, body, crown); spots on top, one on each side and one at the
  back, never a pair on the front.
- **frost_slime:** the family's eye size (plan: `eyeScale` floor, see the table note) and a taller body (`bh` 0.78 to
  0.86) lift the eyes to the family's height; the snow is a heap of three soft steps inside the dome's outline instead
  of a cap overhanging it.
- **gilded_slime:** warm-gold shell (#EFCB5A), an amber-gold glowing heart (#FFAE2A) that shows behind the face, pale
  glowing flecks (#FFF2C2) that stay visible on the gold. The crystals stay as they are until batch C's Hallow crystal
  merges.

Renders: `C:/Noctivane/Sandbox/thaw-a-pet/bst-01/r2-1` (first build, not reviewed), `r2-2` (review round 1), `r2-3`
(review round 2, final): `grid_views.png`, `lineup_q34f.png`, `lineup_front.png`, `lineup_phone.png`, `renders/<id>/`.
Judge: a short-lived opus/high visual-review subagent, given the defect list, two rounds.

| Species | Review round 1 (`r2-2`) | Review round 2 (`r2-3`, final) |
|---|---|---|
| tidepool_slime | PASS: ribs fixed (meet only at the hub, covered by the starfish), starfish visible from the front | PASS |
| sap_slime | PASS: drips fixed, cone reads as a pine cone, needle clusters fixed; low: light rows a little like a beehive at 64 px | PASS: brown scaled cone at 64 px |
| glowcap_slime | PASS: stepped dome, side spots, no second face | PASS |
| crowned_slime | NEEDS FIX (low): crown fixed (five even points, symmetric gems, no stray cube); trim hidden in the card view, almost invisible at 64 px | PASS: trim reads all round in the card view and as a gold line at 64 px, clear of the smile; low: from 3/4 above it can read slightly as a gold-rimmed tray |
| frost_slime | PASS: eyes match the family; snow no longer a plate; low: the bottom tier reached a little over the dome | PASS: heap inside the outline, slight stepped look acceptable |
| gilded_slime | PASS: warm gold reads at 64 px, heart glows behind the face; low: from the front the heart reads a little as a lighter snout patch | PASS |

Out of scope, noted by the reviewer: the Gilded Slime's crystals (cream stalks with yellow tips) can read as small
mushrooms close to the Glowcap's; they switch to batch C's Hallow crystal after both merge.

Best images: `C:/Noctivane/Sandbox/thaw-a-pet/bst-01/r2-3/renders/crowned_slime/q34f.png`; family
`C:/Noctivane/Sandbox/thaw-a-pet/bst-01/r2-3/grid_views.png` (q34f row) and `r2-3/lineup_q34f.png`.

Checks (r2 final geometry):

- `node tools/rbx-check.mjs`: PASS (format, lint/types 0/0, compile 451 files, Rojo build).
- `lune run tools/sim/run_specs.luau PetBuilder.spec PetAnim.spec PetAnimAudit.spec SeamLayout.spec`: 50 passed, 0
  failed.
- `lune run tools/sim/run_specs.luau --dom Cnt02.spec IceSilhouette.spec ExhibitSize.spec`: 16 passed, 2 failed, 2
  skipped; the 2 are the known Cnt02 `--dom` baseline.
- Pet-audit export (`r2-3`): 0 of 7 species with unmirrored parts; no floating groups; no coincident same-facing surfaces
  except two tiny twin overlaps on the Tidepool (ribs inside the hinge, starfish arms; same paint). Parts: tidepool 26,
  sap 32, glowcap 23, crowned 34, frost 24, gilded 29 (cap 40).
- Gallery regenerated (`C:/Noctivane/Sandbox/thaw-a-pet/pet-gallery`, 152/152).

## 2026-12-12 | BST-01 at e84e99b4

[Astra review at card and 64 px sizes](../qa/dec12-184/gallery/BST-01.png) | [Front, side, back and top](../qa/dec12-184/gallery/views-01.png) | [Audit notes](../qa/dec12-184/README.md)

- **Tidepool — watch.** Shell fan and orange star read on the card. They merge into a coral tuft on the phone and approach Gilded in silhouette.
- **Sap — pass.** Stacked cone and pine sprig stand apart. Thin needles shrink to a green line at 64 px.
- **Glowcap — pass.** Clear mushroom over the violet body, with a visible neck even in silhouette.
- **Crowned — pass.** Broad stance, low serrated crown and gold base are clear at both sizes.
- **Frost — pass.** Twin ice projections flank a white cap. The front silhouette shows the gap best.
- **Gilded — watch.** Central spire, flanking spikes and cheek diamonds read in color. The tiny icon relies heavily on the central point.
