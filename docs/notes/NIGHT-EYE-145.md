# NIGHT-EYE notes (spec revision 145: Glimmeye, the Grotto's night-only Epic flying eye)

Owner, 2026-12-08 (`design/owner-input/2026-12-08-grotto-night-eye.md`, on main): "У нас є пет літаюче
око? А якийсь міфічний чи божествений як літаюче око ктулху з терарії? Давай буде епічний пет око, який
буде спавнитись вночі у groto." (do we have a flying eye pet? something mythic or divine like Terraria's
flying Eye of Cthulhu? let's make an epic eye pet that spawns at night in the Grotto). Rarity: **Epic**.
Night eye agent, branch `feat/grotto-night-eye` from `integration-10`, offline (no Studio). Spec: GAME_SPEC
header "Revision 145"; decisions: `design/DECISIONS.md` "spec revision 145".

## Design

- **Original.** The Terraria boss is a genre reference only. Nothing of it is used: no veiny or bloodshot
  eyeball, no trailing optic nerve, no teeth, no blood, no red.
- **Species.** `glimmeye`, "Glimmeye", Epic, Mushroom Grotto, bat plan with recipe `eye = true`, colours
  violet `#7B62C9` / lilac `#C9B8F5` / teal `#56E8D0`. Flyer archetype and animation family (bat plan), size
  class medium, Bestiary number 121 (the next free number; numbers are never reordered). Feature line "One
  big glowing eye on little moth wings", hint "Peeks out of the grotto after dark", dex line "Naps all day
  wrapped in its wings, then flutters out at dusk and blinks at anything that glows."
- **Model** (`src/shared/PetParts/Plans.luau` `flyingEye`, 37 of 40 parts, blocks only):
  - a soft stepped violet cube body (2.2 x 2.3 x 1.5, bevel 0.18), no legs: it hovers;
  - one big eye on the front, on the centre line: a round stepped white (a middle plate and two shorter
    plates a side), a glowing teal iris square named `Eye` (the night-eyes rule lights it), a big dark
    pupil, two highlights (`one_light`);
  - a deep violet three-step brow arch hugging the white with a gap of body colour under it, a small dark
    smile under the eye, two pink blush squares;
  - a small two-tier pink mushroom with white spots on top (the Grotto's theme);
  - two lilac butterfly-moth wings, an upper and a lower lobe a side, deeper violet outer steps, a glowing
    teal spot on each upper lobe, hinged on the back face and swept back. Only their root edge sits in the
    body, so the flyer beat turns them about 38 degrees (Pine Bat about 32) without crossing it.
- **Spawn.** Night only (`Pets.CONDITIONS`, the R33 rule; Embers waive it). By day a roll on it is replaced
  by another Grotto Epic the block class may hold (`SpeciesConditions.apply`), so day odds are unchanged; at
  night the Epic roll is shared by four Grotto Epics (each a quarter rarer where the class holds all four).
- **Meta.** Income is the Epic tier's (45/s, rev 136); talent Precision (Epic: 1 unit, +4 % corridor);
  variants and stars as for every species. Grotto completion (Sun Gate ray, "biomes" titles, Album Keeper)
  now needs all 16 Grotto species; Bestiary milestones are unchanged (5/10/15 a zone, 30/60/90/120 in all).

## Offline renders and verdicts (`tools/pet-audit`, Blender approximations of the builder output)

All images under `C:/Noctivane/Sandbox/thaw-a-pet/night-eye/`.

| Round | Look | Judge | Verdict |
|---|---|---|---|
| 1 `r1/sheets/001_glimmeye.png` | boxy eye, ribbons under it, pointed moth wings | agent, from the sheet | FAIL: read as a TV; ribbons read as legs with feet, wings as horns or ears; brow barely visible |
| 2 `r2/sheets/001_glimmeye.png`, `r2full/lineup/Z6_grotto.png`, `r2anim/sheets/sheet-glimmeye.png` | round eye, butterfly wings, no ribbons | opus reviewer (high) | CONDITIONAL PASS: not creepy, nothing like the boss, symmetric, no floating parts; but "a purple box with a porthole": flat brow touching the white, no mouth, wings hidden at the card view and barely beating (16 degrees, rooted inside the body), flat cap |
| 3 `r3/sheets/010_glimmeye.png`, `r3/lineup/Z6_grotto.png`, `r3anim/sheets/sheet-glimmeye.png`, `r3/renders/glimmeye/sil/` | brow arch with a gap, smile and blush, two-tier mushroom, wings on the back face | opus reviewer (high) | **PASS, shippable as is**: "cute, not creepy; clearly better than round 2"; reads as a flying eye with wings from the front; wings beat clearly; no floating, edge-stuck or z-fighting parts; mirror offsets 0 |

Round 3 per view: front, back, left, right, top, underside, 3/4 back, ice silhouettes, all four variants,
the zone lineup and the animation sheet PASS; the 3/4 card view and phone 64 px PASS with notes (below).
Best renders: `r3/sheets/010_glimmeye.png` (all views) and `r3/renders/glimmeye/q34f.png` (the card view).

Measured (r3 `metrics.json`, anim audit): L 2.49, H 2.94, W 3.77 studs (bat plan range ok); 37 parts; 1
eye, 8.0 px at phone distance (contrast 1.41:1 to the white); floating groups 0; coincident surfaces 0;
mirror offsets 0; every animation state ok (`r3anim/table-now.md`; round 2 had 7 "pop" cells).

## Checks (offline, 2026-12-08)

- `node tools/rbx-check.mjs`: PASS (format, lint/types 0, compile 427 files, rojo build).
- Lune: `PetBuilder.spec` 25/25 and `PetAnim.spec` 15/15 (no DOM harness); every other spec with `--dom`
  against a copy of `integration-10` (7cbd7c8): the same results (939 passed, 28 failed, 140 skipped; the
  failures are the baseline's: services not emulated offline, Cnt02 x2, Heaters x2, PetAnim under the DOM
  harness). Specs changed for the new counts: Catalog, Album, PetAnim, PetAnimAudit, PetMeta, Conditions,
  Cnt02, Arc01, IceSilhouette, Ovh03, PetBuilder.
- `node tools/sim/economy_sim.mjs --check`: PASSED; `node --test tools/sim/economy_model.test.mjs`: 40/40.
- `lune run tools/sim/catch_sim.luau --runs 30 --check`: FAILED, with tables identical to the baseline's
  (the "cut" bot's loop and orbit limits in zones 7 and 8); pre-existing, not from this change (the
  Flyer's pacing is unchanged).
- `node tools/game-plan.mjs validate` ok, `guard` ok (spec revision 142 -> 145).

## Open (round cap reached; polish a player could notice, none broken)

- The eye is 8.0 px at phone distance (round 2: 9.6 px): the brow, smile and blush took face room. A larger
  eye needs a taller face (redesign of the layout), not a scale tweak.
- In the 3/4 card view the far wing's deeper violet outer step shows beside the mushroom as a thin dark
  sliver (reads as a small horn); the near wing reads as a wing.
- The body's sides are plain violet; a lighter stepped band would soften the box at card size.
- Celebrate side frames 2 and 5 show the underside step dark at that tilt (render lighting, not a part).

## Studio checklist (not verified here: offline only)

1. Night in Mushroom Grotto: Glimmeye blocks appear (use whatever QA time and spawn tools exist, else wait
   for night); by day none of its blocks spawn; an Ember block of it spawns at any time.
2. A block keeps its Glimmeye after dawn (rolled prizes are fixed).
3. Ice preview: the dark silhouette in the block reads (wings, mushroom) and fits the block.
4. Catch chase: it runs as a Flyer (hover height, bob, wing beat), its iris glows at night, the pupil does
   not.
5. Reveal card and Pets panel card (3/4 view): the eye, brow, smile and wings read; Epic rim and sound.
6. Follower: size against the player and Grotto mates, wing beat while walking and running, no clipping.
7. Exhibit: fits its slot, idles, Precision talent listed for Epic.
8. Bestiary: number 121 at the end of the list, "N / 121 found"; Grotto zone count 16; Field Notes and
   Sun Gate ray for the Grotto need all 16.
9. Variants (frost, golden, crystal, starfall) and stars look right.
